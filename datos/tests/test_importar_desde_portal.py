"""Importación desde el portal (RF-13 carga manual, RF-10 rechazos, RF-12 bitácora, RNF-03 conteos).

El script datos/importar_desde_portal.py prepara el Excel y lo pasa por el mismo ETL. Las pruebas
unitarias no usan la base; las de integración usan la base local de pruebas con Supabase Storage
simulado en memoria. Los archivos se arman con herramientas/generar_importacion_prueba.py: solo
datos sintéticos (SKU ENS-001…).
"""
import json
import re
import shutil
import sys
from datetime import date, datetime, timedelta
from pathlib import Path

import psycopg
import pytest
from openpyxl import Workbook

import importar_desde_portal as imp
from merma_etl.db import aplicar_esquema, eliminar_esquema
from merma_etl.extraccion import leer_archivo
from merma_etl.pipeline import ejecutar_etl
from merma_etl.validacion import Contexto, validar

from .conftest import HOY

RAIZ = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(RAIZ / "herramientas"))
import generar_importacion_prueba as gen  # noqa: E402

ID = "20261217-110312-ab12"
AREAS = ["Lácteos", "Pescados y mariscos"]


def _guardar(libro: Workbook, carpeta: Path, nombre="archivo.xlsx") -> Path:
    ruta = carpeta / nombre
    libro.save(ruta)
    return ruta


def _libro(hojas: dict[str, list[list]]) -> Workbook:
    libro = Workbook()
    libro.remove(libro.active)
    for nombre, filas in hojas.items():
        hoja = libro.create_sheet(nombre)
        for fila in filas:
            hoja.append(fila)
    return libro


class StorageFalso:
    def __init__(self, archivo: bytes | None = None, estado: dict | None = None):
        self.objetos = {}
        if archivo is not None:
            self.objetos[imp.ruta_archivo(ID)] = archivo
        self.objetos[imp.ruta_estado(ID)] = json.dumps(
            estado or {"id": ID, "estado": "en_cola", "etapa": "recibido", "usuario": "jefa",
                       "archivo": "carga.xlsx", "creado_en": "2026-12-17T11:03:12-03:00"}).encode()
        self.etapas = []

    def leer(self, ruta):
        return self.objetos.get(ruta)

    def subir(self, ruta, contenido, tipo):
        self.objetos[ruta] = contenido
        if ruta.endswith("estado.json"):
            e = json.loads(contenido)
            self.etapas.append((e["estado"], e["etapa"]))

    def borrar(self, rutas):
        for r in rutas:
            self.objetos.pop(r, None)

    @property
    def estado(self):
        return json.loads(self.objetos[imp.ruta_estado(ID)])


# ---------------------------------------------------------------- lectura de hojas

def test_reconoce_hojas_sin_importar_mayusculas_ni_tildes(tmp_path):
    ruta = _guardar(_libro({
        "INSTRUCCIONES": [["Ejemplo"], ["SKU", "Descripción"], ["EJ-1", "no se importa"]],
        "productos ": [["SKU", "Descripción", "Categoría"], ["A-1", "Uno", "Lácteos"]],
        "STOCK": [["Fecha", "SKU", "Stock"], ["01-12-2026", "A-1", 5]],
        "Véntas": [["Fecha", "SKU", "Unidades"], ["01-12-2026", "A-1", 2]],
        "Notas": [["algo"]],
        "Stock ": [["Fecha", "SKU", "Stock"]],      # Excel no admite dos nombres que solo difieren en mayúsculas
    }), tmp_path)
    libro = imp.leer_libro(ruta)
    assert set(libro.hojas) == {"productos", "stock", "ventas"}
    assert libro.hojas["stock"].nombre == "STOCK"
    assert libro.avisos == ["Se ignoró la hoja «Notas»: solo se leen Productos, Stock y Ventas.",
                            "Se ignoró la hoja «Stock »: ya se leyó otra hoja Stock."]


def test_archivo_sin_datos_o_ilegible(tmp_path):
    vacio = imp.leer_libro(_guardar(gen.plantilla(), tmp_path))     # la plantilla en blanco no trae datos
    assert set(vacio.hojas) == {"productos", "stock", "ventas"} and vacio.con_datos == {}
    (tmp_path / "roto.xlsx").write_bytes(b"PK\x03\x04 no es un excel")
    with pytest.raises(imp.Rechazo, match="no se pudo leer como Excel"):
        imp.leer_libro(tmp_path / "roto.xlsx")


def test_texto_de_las_celdas():
    assert imp.texto_celda(None) == ""
    assert imp.texto_celda(datetime(2026, 12, 9, 0, 0)) == "09-12-2026"
    assert imp.texto_celda(date(2026, 12, 9)) == "09-12-2026"
    assert imp.texto_celda(20999999.0) == "20999999"
    assert imp.texto_celda(12.5) == "12.5" and imp.texto_celda(-5) == "-5"
    assert imp.texto_celda(" lc-001 ") == " lc-001 "                 # el ETL estandariza, no la preparación


@pytest.mark.requisito("RF-10")
def test_la_fila_de_un_rechazo_es_la_fila_del_excel(tmp_path):  # RF-10
    """leer_archivo numera _fila desde 2 (1 = encabezado) y descarta las filas vacías después de
    numerar; los CSV conservan las vacías intermedias, así que la numeración es la del Excel."""
    ruta = _guardar(_libro({"Stock": [
        ["Fecha", "SKU", "Lote", "Stock", "Fecha vencimiento"],     # fila 1
        ["09-12-2026", "A-1", "L1", 10, "20-12-2026"],               # fila 2
        [None, None, None, None, None],                              # fila 3, vacía
        [],                                                          # fila 4, vacía
        ["09-12-2026", "A-1", "L2", -5, "20-12-2026"],               # fila 5: stock negativo
        ["09-12-2026", "B-2", "L1", 3, "20-12-2026"],                # fila 6: SKU inexistente
        ["09-12-2026", "A-1", "L3", 4, None],                        # fila 7: sin vencimiento
        [None, None, None, None, None],                              # vacías al final: se quitan
    ]}), tmp_path)
    libro = imp.leer_libro(ruta)
    [csv] = imp.escribir_csv(libro, tmp_path, ID)
    assert csv.name == f"stock_{ID}.csv"
    crudo = leer_archivo(csv, "stock")
    assert list(crudo["_fila"]) == [2, 5, 6, 7]
    r = validar(crudo, "stock", Contexto(hoy=date(2026, 12, 10), skus={"A-1"}))
    assert list(r.validos["_fila"]) == [2]
    assert [(f, m) for f, m in zip(r.rechazos["fila"], r.rechazos["motivo"])] == [
        (5, "stock negativo"), (6, "SKU no existe en el maestro de productos: B-2"),
        (7, "fecha_vencimiento vacía con stock mayor a 0")]


def test_los_encabezados_quedan_tal_como_vienen(tmp_path):
    ruta = _guardar(_libro({"Productos": [["Código", "Descripción", "Categoría", "Unidad"],
                                          ["A-1", "Uno", "Pescados y mariscos", "kg"]]}), tmp_path)
    [csv] = imp.escribir_csv(imp.leer_libro(ruta), tmp_path, ID)
    assert csv.read_text(encoding="utf-8").splitlines()[0] == "Código;Descripción;Categoría;Unidad"
    r = validar(leer_archivo(csv, "productos"), "productos", Contexto(hoy=HOY, categorias={"pescados"}))
    assert (r.validos.iloc[0]["sku"], r.validos.iloc[0]["categoria"], r.validos.iloc[0]["unidad_medida"]) == \
        ("A-1", "pescados", "KG")


# ---------------------------------------------------------------- revisión del archivo

@pytest.mark.parametrize("hojas, mensaje", [
    ({"Stock": [["SKU", "Lote", "Stock"], ["A-1", "L1", 3]]},
     "La hoja Stock no tiene la columna 'Fecha'. Usa la plantilla oficial."),
    ({"Ventas": [["Día", "Producto", "Unidades"], ["01-12-2026", "A-1", 3]]},
     "La hoja Ventas no tiene las columnas 'Fecha' y 'SKU'. Usa la plantilla oficial."),
    ({"Productos": [["SKU", "Nombre"], ["A-1", "Uno"]]},
     "La hoja Productos no tiene las columnas 'Descripción' y 'Categoría'. Usa la plantilla oficial."),
])
def test_columnas_obligatorias(tmp_path, hojas, mensaje):
    with pytest.raises(imp.Rechazo) as exc:
        imp.revisar_estructura(imp.leer_libro(_guardar(_libro(hojas), tmp_path)))
    assert str(exc.value) == mensaje


def test_una_hoja_vacia_no_exige_columnas(tmp_path):
    libro = imp.leer_libro(_guardar(_libro({"Stock": [["Lo que sea"]],
                                            "Ventas": [["Fecha", "SKU", "Unidades"], ["01-12-2026", "A-1", 1]]}),
                                    tmp_path))
    imp.revisar_estructura(libro)


@pytest.mark.requisito("RF-13")
def test_regla_de_fechas(tmp_path):  # RF-13
    ultimo = date(2026, 12, 9)

    def libro(stock, ventas):
        return imp.leer_libro(_guardar(_libro({
            "Stock": [["Fecha", "SKU", "Stock"]] + [[f, "A-1", 1] for f in stock],
            "Ventas": [["Fecha", "SKU", "Unidades"]] + [[f, "A-1", 1] for f in ventas]}), tmp_path))

    assert imp.revisar_fechas(libro([date(2026, 12, 9)], ["08-12-2026"]), ultimo) == []
    # Posterior al último cierre, en cualquiera de las dos hojas: rechazo total
    for stock, ventas in (([date(2026, 12, 10)], []), ([date(2026, 12, 9)], ["10-12-2026"])):
        with pytest.raises(imp.Rechazo) as exc:
            imp.revisar_fechas(libro(stock, ventas), ultimo)
        assert str(exc.value) == "La fecha más reciente permitida es 09-12-2026 (último cierre cargado)."
    # Stock más reciente anterior al último cierre: se carga con aviso
    assert imp.revisar_fechas(libro([date(2026, 12, 5)], ["09-12-2026"]), ultimo) == \
        ["Los productos con stock anterior al 09-12-2026 no entran en el cálculo de hoy."]
    # Las fechas ilegibles no cuentan (las rechaza el ETL fila por fila)
    assert imp.revisar_fechas(libro(["32-13-2026", date(2026, 12, 9)], ["mañana"]), ultimo) == []
    with pytest.raises(imp.Rechazo, match="no tiene un cierre cargado"):
        imp.revisar_fechas(libro([date(2026, 12, 9)], []), None)


# ---------------------------------------------------------------- armado del resultado

def _datos(estado="exitoso", archivos=(), rechazos=(), alertas=()):
    return {"ejecucion": {"estado": estado, "fecha_calculo": date(2026, 12, 10), "mensaje": None},
            "archivos": [dict(zip(("tipo", "filas_leidas", "filas_validas", "filas_rechazadas", "filas_insertadas"), a))
                         for a in archivos],
            "rechazos": [dict(zip(("tipo", "fila", "motivo"), r)) for r in rechazos],
            "alertas": list(alertas)}


@pytest.mark.requisito("RNF-03")
def test_armado_del_resultado():  # RNF-03
    r = imp.armar_resultado(_datos("con_rechazos",
                                   archivos=[("productos", 6, 4, 2, 1), ("stock", 30, 28, 2, 20), ("ventas", 28, 28, 0, 28)],
                                   rechazos=[("productos", 6, "unidad"), ("stock", 30, "stock negativo")],
                                   alertas=[{"sku": "ENS-001", "descripcion": "P", "area": "Lácteos",
                                             "indice_riesgo": 0.6, "unidades_riesgo": 58}]),
                            ["productos", "stock", "ventas"])
    assert r["estado"] == "terminado_con_rechazos"
    assert r["hojas"]["stock"] == {"recibidas": 30, "cargadas": 28, "rechazadas": 2, "nuevas": 20}
    assert r["avisos"] == ["Productos: 3 productos sin cambios.",
                           "Stock: 8 filas ya existían para esa fecha y no se modificaron (el inventario y las "
                           "ventas de un día no se sobrescriben)."]
    assert r["rechazos"] == [{"hoja": "Productos", "fila": 6, "motivo": "unidad"},
                             {"hoja": "Stock", "fila": 30, "motivo": "stock negativo"}]
    assert r["rechazos_total"] == 2
    assert r["alertas"] == [{"sku": "ENS-001", "descripcion": "P", "area": "Lácteos", "indice_riesgo": 0.6,
                             "unidades_riesgo": 58.0}]
    assert "60 filas cargadas y 4 rechazadas" in r["mensaje"] and "10-12-2026" in r["mensaje"]
    assert "Se generó 1 alerta nueva de riesgo alto." in r["mensaje"]


def test_estados_finales_del_resultado():
    ok = imp.armar_resultado(_datos(archivos=[("ventas", 3, 3, 0, 3)]), ["ventas"])
    assert ok["estado"] == "terminado" and ok["avisos"] == [] and "No se generaron alertas" in ok["mensaje"]
    repetido = imp.armar_resultado(_datos(), ["stock", "ventas"])           # el ETL omitió ambos archivos
    assert repetido["estado"] == "ya_procesado" and repetido["hojas"] == {}
    parcial = imp.armar_resultado(_datos(archivos=[("ventas", 3, 3, 0, 3)]), ["stock", "ventas"])
    assert parcial["estado"] == "terminado"
    assert parcial["avisos"] == ["La hoja Stock ya se había importado antes con el mismo contenido y se omitió."]
    errores = imp.armar_resultado(_datos("con_errores", archivos=[("ventas", 3, 3, 0, 3)],
                                         rechazos=[("stock", None, "stock_x.csv: faltan columnas")]), ["stock", "ventas"])
    assert errores["estado"] == "terminado_con_rechazos"
    assert errores["rechazos"] == [{"hoja": "Stock", "fila": None, "motivo": "stock_x.csv: faltan columnas"}]
    muchos = imp.armar_resultado(_datos("con_rechazos", archivos=[("ventas", 900, 0, 900, 0)],
                                        rechazos=[("ventas", i, "x") for i in range(900)]), ["ventas"])
    assert len(muchos["rechazos"]) == imp.LIMITE_RECHAZOS and muchos["rechazos_total"] == 900


# ---------------------------------------------------------------- archivos de prueba y flujo

def test_archivos_de_prueba(tmp_path):
    cierre = date(2026, 12, 9)
    assert gen.niveles_esperados(cierre, "ENS", AREAS) == \
        {"ENS-001": {"alto"}, "ENS-002": {"alto"}, "ENS-003": {"bajo"}, "ENS-004": {"bajo"}}
    archivos = gen.generar(cierre, "ENS", AREAS, tmp_path)
    correcto = gen.validar_libro(archivos["correcto"], cierre)
    assert correcto["hojas"] == {t: {"recibidas": n, "validas": n, "rechazadas": 0}
                                 for t, n in (("productos", 4), ("stock", 28), ("ventas", 28))}
    errores = gen.validar_libro(archivos["con_errores"], cierre)
    assert [(h, f) for h, f, _ in errores["rechazos"]] == [("Productos", 6), ("Productos", 7), ("Stock", 30), ("Stock", 31)]
    assert [m for *_, m in errores["rechazos"]] == [
        "unidad_medida: unidad de medida desconocida: 'gr'", "categoría desconocida: jugueteria",
        "stock negativo", "fecha_vencimiento vacía con stock mayor a 0"]
    assert gen.validar_libro(archivos["fecha_posterior"], cierre)["rechazo_total"] == \
        "La fecha más reciente permitida es 09-12-2026 (último cierre cargado)."


def test_flujo_de_importacion():
    f = (RAIZ / ".github" / "workflows" / "importacion.yml").read_text(encoding="utf-8")
    assert re.search(r"^on:\n  workflow_dispatch:\n    inputs:\n      id:", f, re.M)
    assert not re.search(r"^\s*(schedule|- cron):", f, re.M)
    assert "group: etl-diario" in f and "cancel-in-progress: false" in f      # nunca a la vez que el ETL diario
    assert "contents: read" in f and "timeout-minutes: 15" in f
    assert f.count("=~ ^[0-9]{8}-[0-9]{6}-[a-z0-9]{4}$") == 2                # id validado antes de usarlo
    assert "ID_IMPORTACION: ${{ inputs.id }}" in f and "run: python importar_desde_portal.py --id \"$ID_IMPORTACION\"" in f
    # El checkout va primero: los pasos run usan datos/ como carpeta de trabajo, que no existe antes
    assert f.index("uses: actions/checkout@v7") < f.index("        run:")
    assert "if: failure() && steps.checkout.outcome == 'success'" in f and "--marcar-fallido" in f
    assert re.search(r"Borrar la clave de Firebase\n        if: always\(\)\n        working-directory: \$\{\{ github.workspace \}\}", f)
    for secreto in ("DATABASE_URL", "SUPABASE_URL", "SUPABASE_SERVICE_KEY", "FIREBASE_CREDENCIALES_JSON"):
        assert f"secrets.{secreto}" in f
    assert 'python-version: "3.11"' in f and "cache: pip" in f and "upload-artifact" not in f
    assert imp.PATRON_ID.pattern == r"^\d{8}-\d{6}-[a-z0-9]{4}$"


def test_estados_del_contrato():
    contrato = (RAIZ / "docs" / "importacion" / "contrato_portal.md").read_text(encoding="utf-8")
    for estado in ("en_cola", "procesando", *imp.FINALES):
        assert f"`{estado}`" in contrato, estado
    for etapa in ("recibido", "preparando", "revisando_archivo", "procesando", "terminado"):
        assert f"`{etapa}`" in contrato, etapa


# ---------------------------------------------------------------- de punta a punta (base de pruebas)

@pytest.fixture(scope="module")
def bd(url_bd, datos_prueba, tmp_path_factory):
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    carpeta, _ = datos_prueba
    entrada = tmp_path_factory.mktemp("entrada_importacion")
    for f in carpeta.iterdir():
        shutil.copy(f, entrada)
    ejecutar_etl(url_bd, entrada, origen="programada", hoy=HOY, notificar=False)
    ultimo = imp.ultimo_cierre(url_bd)
    archivos = gen.generar(ultimo, "ENS", AREAS, tmp_path_factory.mktemp("excel_importacion"))
    return url_bd, ultimo, archivos


def _uno(url, sql, params=None):
    with psycopg.connect(url) as c:
        return c.execute(sql, params).fetchone()


def _importar(bd, nombre=None, libro=None, tmp_path=None):
    url, _, archivos = bd
    contenido = archivos[nombre].read_bytes() if nombre else _guardar(libro, tmp_path).read_bytes()
    storage = StorageFalso(contenido)
    estado = imp.procesar(ID, url, storage, notificar=False)
    assert imp.ruta_archivo(ID) not in storage.objetos                  # el Excel se borra siempre
    assert estado == storage.estado
    return estado, storage


@pytest.mark.integracion
@pytest.mark.requisito("RF-13", "RF-12", "RNF-03")
def test_importa_el_archivo_correcto(bd):  # RF-13, RF-12, RNF-03
    url, ultimo, _ = bd
    estado, storage = _importar(bd, "correcto")
    assert storage.etapas == [("procesando", "preparando"), ("procesando", "revisando_archivo"),
                              ("procesando", "procesando"), ("terminado", "terminado")]
    assert estado["estado"] == "terminado" and estado["usuario"] == "jefa" and estado["avisos"] == []
    assert (estado["ultimo_cierre"], estado["fecha_calculo"]) == (ultimo.isoformat(), (ultimo + timedelta(days=1)).isoformat())
    assert estado["hojas"] == {"productos": {"recibidas": 4, "cargadas": 4, "rechazadas": 0, "nuevas": 4},
                               "stock": {"recibidas": 28, "cargadas": 28, "rechazadas": 0, "nuevas": 28},
                               "ventas": {"recibidas": 28, "cargadas": 28, "rechazadas": 0, "nuevas": 28}}
    assert estado["rechazos"] == [] and estado["rechazos_total"] == 0
    assert sorted((a["sku"], a["area"]) for a in estado["alertas"]) == [("ENS-001", "Lácteos"),
                                                                        ("ENS-002", "Pescados y mariscos")]
    assert all(a["indice_riesgo"] >= 0.5 and a["descripcion"].startswith("Producto de prueba ENS") for a in estado["alertas"])
    ej = _uno(url, "SELECT origen, estado, fecha_calculo FROM app.etl_ejecucion WHERE ejecucion_id = %s",
              (estado["ejecucion_id"],))
    assert ej == ("manual", "exitoso", ultimo + timedelta(days=1))
    niveles = dict(psycopg.connect(url).execute(
        "SELECT p.sku, r.nivel FROM dw.hechos_riesgo r JOIN dw.dim_producto p USING (producto_key) "
        "JOIN dw.dim_tiempo t USING (fecha_key) WHERE t.fecha = %s AND p.sku LIKE 'ENS-%%'",
        (ultimo + timedelta(days=1),)).fetchall())
    assert niveles == {"ENS-001": "alto", "ENS-002": "alto", "ENS-003": "bajo", "ENS-004": "bajo"}


@pytest.mark.integracion
@pytest.mark.requisito("RF-13")
def test_el_mismo_archivo_otra_vez_es_ya_procesado(bd):  # RF-13
    estado, _ = _importar(bd, "correcto")
    assert estado["estado"] == "ya_procesado" and estado["alertas"] == []
    assert estado["mensaje"] == "Este archivo ya se había importado: no se cargó nada nuevo."


@pytest.mark.integracion
@pytest.mark.requisito("RF-10")
def test_archivo_con_errores(bd):  # RF-10
    estado, _ = _importar(bd, "con_errores")
    assert estado["estado"] == "terminado_con_rechazos"
    assert [(r["hoja"], r["fila"]) for r in estado["rechazos"]] == [("Productos", 6), ("Productos", 7),
                                                                     ("Stock", 30), ("Stock", 31)]
    assert estado["hojas"]["stock"] == {"recibidas": 30, "cargadas": 28, "rechazadas": 2, "nuevas": 0}
    assert estado["hojas"]["productos"] == {"recibidas": 6, "cargadas": 4, "rechazadas": 2, "nuevas": 0}
    assert "Productos: 4 productos sin cambios." in estado["avisos"]
    assert "Stock: 28 filas ya existían para esa fecha y no se modificaron (el inventario y las ventas de un día " \
           "no se sobrescriben)." in estado["avisos"]
    assert estado["alertas"] == []                                     # las del correcto ya existían


@pytest.mark.integracion
@pytest.mark.requisito("RF-13")
def test_fecha_posterior_no_carga_nada(bd):  # RF-13
    url = bd[0]
    antes = _uno(url, "SELECT count(*) FROM app.etl_ejecucion")[0]
    estado, storage = _importar(bd, "fecha_posterior")
    assert estado["estado"] == "rechazado"
    assert estado["mensaje"] == f"La fecha más reciente permitida es {bd[1]:%d-%m-%Y} (último cierre cargado)."
    assert storage.etapas[-1] == ("rechazado", "terminado")
    assert _uno(url, "SELECT count(*) FROM app.etl_ejecucion")[0] == antes   # el ETL ni siquiera se ejecutó


@pytest.mark.integracion
def test_columna_faltante_o_sin_datos_no_carga_nada(bd, tmp_path):
    url = bd[0]
    antes = _uno(url, "SELECT count(*) FROM app.etl_ejecucion")[0]
    estado, _ = _importar(bd, libro=_libro({"Stock": [["SKU", "Lote", "Stock"], ["ENS-001", "L-001", 3]]}),
                          tmp_path=tmp_path)
    assert (estado["estado"], estado["mensaje"]) == ("rechazado", "La hoja Stock no tiene la columna 'Fecha'. "
                                                                  "Usa la plantilla oficial.")
    estado, _ = _importar(bd, libro=gen.plantilla(), tmp_path=tmp_path)
    assert (estado["estado"], estado["mensaje"]) == ("rechazado", "El archivo no trae datos.")
    assert _uno(url, "SELECT count(*) FROM app.etl_ejecucion")[0] == antes


def test_marcar_fallido():
    s = StorageFalso(b"PK", {"id": ID, "estado": "procesando", "etapa": "procesando"})
    imp.marcar_fallido(ID, s)
    assert s.estado["estado"] == "fallido" and imp.ruta_archivo(ID) not in s.objetos
    s = StorageFalso(b"PK", {"id": ID, "estado": "terminado", "etapa": "terminado", "mensaje": "ok"})
    imp.marcar_fallido(ID, s)
    assert (s.estado["estado"], s.estado["mensaje"]) == ("terminado", "ok")   # un estado final no se toca
    assert imp.ruta_archivo(ID) not in s.objetos


def test_sin_archivo_en_storage_queda_rechazada():
    s = StorageFalso(None)
    estado = imp.procesar(ID, "postgresql://no-se-usa", s, notificar=False)
    assert (estado["estado"], estado["mensaje"]) == ("rechazado", "No se encontró el archivo subido. Vuelve a subirlo.")
