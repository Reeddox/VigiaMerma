"""Importación de Excel desde el portal (RF-13 carga manual, RNF-01 roles).

Supabase Storage y GitHub se reemplazan por dobles en memoria: las pruebas nunca salen a la red.
"""
import dataclasses
import io
import json
from datetime import timedelta

import psycopg
import pytest

from app import importacion as imp
from app.main import app

from .conftest import FECHA_FIN, URL

XLSX_MINIMO = imp.FIRMA_ZIP + b"\x14\x00" + b"0" * 200   # basta la firma ZIP: la API no abre el Excel


class StorageFalso:
    def __init__(self):
        self.objetos: dict[str, bytes] = {}
        self.falla_subir_archivo = False

    def subir(self, ruta, contenido, tipo):
        if self.falla_subir_archivo and ruta.endswith("archivo.xlsx"):
            raise imp.ErrorServicio("El almacenamiento rechazó el archivo (HTTP 500)")
        self.objetos[ruta] = contenido

    def leer(self, ruta):
        return self.objetos.get(ruta)

    def listar_ids(self):
        return sorted({r.split("/")[0] for r in self.objetos if imp.PATRON_ID.match(r.split("/")[0])}, reverse=True)

    def borrar(self, rutas):
        for r in rutas:
            self.objetos.pop(r, None)

    def estado(self, id_importacion):
        return json.loads(self.objetos[imp.ruta_estado(id_importacion)])

    def poner_estado(self, id_importacion, **campos):
        self.objetos[imp.ruta_estado(id_importacion)] = json.dumps({"id": id_importacion, **campos}).encode()


class GitHubFalso:
    def __init__(self):
        self.activadas: list[str] = []
        self.falla = False

    def activar(self, id_importacion):
        if self.falla:
            raise imp.ErrorServicio("GitHub no activó el flujo de importación (HTTP 401)")
        self.activadas.append(id_importacion)


@pytest.fixture
def servicios(cliente):
    s = imp.Servicios(StorageFalso(), GitHubFalso())
    app.dependency_overrides[imp.obtener_servicios] = lambda: s
    yield s
    app.dependency_overrides.pop(imp.obtener_servicios, None)


def _subir(cliente, cabecera, nombre="carga.xlsx", contenido=XLSX_MINIMO):
    return cliente.post("/importaciones", headers=cabecera,
                        files={"archivo": (nombre, io.BytesIO(contenido), imp.TIPO_XLSX)})


def _hace(minutos):
    return (imp.ahora() - timedelta(minutes=minutos)).isoformat(timespec="seconds")


# ---------------------------------------------------------------- roles y configuración

@pytest.mark.requisito("RNF-01")
def test_solo_jefatura_y_administrador(cliente, servicios, operario, operario_lacteos, jefa, admin):  # RNF-01
    rutas = ["/importaciones/cierre", "/importaciones/plantilla", "/importaciones", "/importaciones/20261217-110312-ab12"]
    for cabecera in (operario, operario_lacteos):
        for ruta in rutas:
            r = cliente.get(ruta, headers=cabecera)
            assert (r.status_code, r.json()["detail"]) == (403, "Su rol no tiene permiso para esta acción"), ruta
        assert _subir(cliente, cabecera).status_code == 403
    assert cliente.get("/importaciones").status_code == 401        # sin token
    for cabecera in (jefa, admin):
        assert cliente.get("/importaciones/cierre", headers=cabecera).status_code == 200
        assert cliente.get("/importaciones", headers=cabecera).status_code == 200
    assert servicios.github.activadas == []


def test_sin_configuracion_responde_503_y_el_resto_funciona(cliente, jefa, monkeypatch):
    monkeypatch.setattr(imp, "config", dataclasses.replace(imp.config, supabase_url="", supabase_service_key="",
                                                           github_token_importacion=""))
    for ruta in ("/importaciones/cierre", "/importaciones/plantilla", "/importaciones",
                 "/importaciones/20261217-110312-ab12"):
        r = cliente.get(ruta, headers=jefa)
        assert (r.status_code, r.json()["detail"]) == (503, "Importación no configurada"), ruta
    r = _subir(cliente, jefa)
    assert (r.status_code, r.json()["detail"]) == (503, "Importación no configurada")
    assert cliente.get("/salud").status_code == 200
    assert cliente.get("/riesgo", headers=jefa).status_code == 200


def test_configuracion_completa():
    c = dataclasses.replace(imp.config, supabase_url="https://x.supabase.co", supabase_service_key="k",
                            github_token_importacion="t", github_repo="Reeddox/VigiaMerma", github_ref="main")
    assert c.importacion_configurada
    assert not dataclasses.replace(c, github_token_importacion="").importacion_configurada


# ---------------------------------------------------------------- cierre y plantilla

@pytest.mark.requisito("RF-13")
def test_cierre_es_el_ultimo_stock_cargado(cliente, servicios, jefa):  # RF-13
    with psycopg.connect(URL) as c:
        ultimo = c.execute("SELECT max(t.fecha) FROM dw.hechos_inventario i JOIN dw.dim_tiempo t USING (fecha_key)").fetchone()[0]
    assert ultimo == FECHA_FIN
    r = cliente.get("/importaciones/cierre", headers=jefa).json()
    assert r == {"ultimo_cierre": FECHA_FIN.isoformat(), "fecha_calculo": (FECHA_FIN + timedelta(days=1)).isoformat()}


def test_plantilla_en_blanco(cliente, servicios, admin):
    from openpyxl import load_workbook
    r = cliente.get("/importaciones/plantilla", headers=admin)
    assert r.status_code == 200 and r.headers["content-type"] == imp.TIPO_XLSX
    assert "plantilla_importacion_vigiamerma.xlsx" in r.headers["content-disposition"]
    libro = load_workbook(io.BytesIO(r.content))
    assert libro.sheetnames == ["Instrucciones", "Productos", "Stock", "Ventas"]
    encabezados = {h: [c.value for c in libro[h][1]] for h in ("Productos", "Stock", "Ventas")}
    assert encabezados == {"Productos": ["SKU", "Descripción", "Categoría", "Unidad", "Costo unitario", "Marca"],
                           "Stock": ["Fecha", "SKU", "Lote", "Stock", "Fecha vencimiento"],
                           "Ventas": ["Fecha", "SKU", "Unidades"]}
    for hoja in ("Productos", "Stock", "Ventas"):   # sin filas de datos: una fila de ejemplo se importaría
        assert all(c.value is None for fila in libro[hoja].iter_rows(min_row=2) for c in fila), hoja
    listas = [v.formula1 for v in libro["Productos"].data_validations.dataValidation]
    assert any("Lácteos" in f and "Pescados y mariscos" in f for f in listas) and '"UN,KG"' in listas


# ---------------------------------------------------------------- subir

@pytest.mark.requisito("RF-13")
def test_subir_acepta_guarda_y_activa_el_flujo(cliente, servicios, jefa):  # RF-13
    r = _subir(cliente, jefa, nombre="Carga diciembre.XLSX")
    assert r.status_code == 202
    cuerpo = r.json()
    assert imp.PATRON_ID.match(cuerpo["id"]) and cuerpo["estado"] == "en_cola"
    assert servicios.storage.objetos[imp.ruta_archivo(cuerpo["id"])] == XLSX_MINIMO
    estado = servicios.storage.estado(cuerpo["id"])
    assert (estado["estado"], estado["etapa"], estado["usuario"], estado["archivo"]) == \
        ("en_cola", "recibido", "jefa", "Carga diciembre.XLSX")
    assert servicios.github.activadas == [cuerpo["id"]]
    assert cliente.get(f"/importaciones/{cuerpo['id']}", headers=jefa).json()["estado"] == "en_cola"


@pytest.mark.parametrize("nombre, contenido, codigo, mensaje", [
    ("carga.xls", XLSX_MINIMO, 400, "Solo se aceptan archivos Excel .xlsx"),
    ("carga.csv", b"Fecha;SKU\n", 400, "Solo se aceptan archivos Excel .xlsx"),
    ("carga.xlsx", b"Fecha;SKU;Stock\n01-12-2026;1;2\n", 400, "El archivo no es un Excel .xlsx válido"),
    ("carga.xlsx", b"", 400, "El archivo no es un Excel .xlsx válido"),
    ("carga.xlsx", imp.FIRMA_ZIP + b"0" * imp.TAMANO_MAXIMO, 413, "El archivo supera el máximo de 5 MB"),
])
def test_valida_el_archivo(cliente, servicios, jefa, nombre, contenido, codigo, mensaje):
    r = _subir(cliente, jefa, nombre=nombre, contenido=contenido)
    assert (r.status_code, r.json()["detail"]) == (codigo, mensaje)
    assert servicios.storage.objetos == {} and servicios.github.activadas == []


def test_un_archivo_de_5_mb_justos_se_acepta(cliente, servicios, admin):
    contenido = imp.FIRMA_ZIP + b"0" * (imp.TAMANO_MAXIMO - len(imp.FIRMA_ZIP))
    assert _subir(cliente, admin, contenido=contenido).status_code == 202


@pytest.mark.parametrize("estado", ["en_cola", "procesando"])
def test_409_si_hay_otra_en_curso(cliente, servicios, jefa, estado):
    servicios.storage.poner_estado("20261217-110312-ab12", estado=estado, etapa="preparando", actualizado_en=_hace(3))
    r = _subir(cliente, jefa)
    assert (r.status_code, r.json()["detail"]) == (409, "Hay una importación en curso; espera a que termine")
    assert servicios.github.activadas == []
    assert servicios.storage.listar_ids() == ["20261217-110312-ab12"]


def test_terminadas_no_bloquean(cliente, servicios, jefa):
    for i, estado in enumerate(imp.FINALES):
        servicios.storage.poner_estado(f"2026121{i}-110312-ab12", estado=estado, actualizado_en=_hace(1))
    assert _subir(cliente, jefa).status_code == 202


def test_mas_de_15_minutos_sin_avance_se_da_por_fallida(cliente, servicios, jefa):
    previo = "20261217-110312-ab12"
    servicios.storage.poner_estado(previo, estado="procesando", etapa="procesando", actualizado_en=_hace(16))
    vista = cliente.get(f"/importaciones/{previo}", headers=jefa).json()
    assert vista["estado"] == "fallido" and "15 minutos" in vista["mensaje"]
    assert servicios.storage.estado(previo)["estado"] == "procesando"     # consultar no escribe

    assert _subir(cliente, jefa).status_code == 202                         # no bloquea
    assert servicios.storage.estado(previo)["estado"] == "fallido"          # y queda registrada como fallida
    # 14 minutos todavía bloquea
    servicios.storage.poner_estado("20261217-110313-cd34", estado="en_cola", actualizado_en=_hace(14))
    assert _subir(cliente, jefa).status_code == 409


def test_bloqueo_consultivo_evita_dos_subidas_simultaneas(cliente, servicios, jefa):
    """Mientras otra solicitud tiene el bloqueo (simulada con otra conexión), la subida responde 409."""
    with psycopg.connect(URL) as otra:
        assert otra.execute("SELECT pg_try_advisory_xact_lock(%s)", (imp.CLAVE_BLOQUEO_IMPORTACION,)).fetchone()[0]
        r = _subir(cliente, jefa)
        assert (r.status_code, r.json()["detail"]) == (409, "Hay una importación en curso; espera a que termine")
    assert _subir(cliente, jefa).status_code == 202                         # liberado al terminar la transacción


def test_falla_de_storage_responde_503(cliente, servicios, jefa):
    servicios.storage.falla_subir_archivo = True
    r = _subir(cliente, jefa)
    assert r.status_code == 503 and r.json()["detail"].startswith("No se pudo iniciar la importación")
    [id_importacion] = servicios.storage.listar_ids()
    estado = servicios.storage.estado(id_importacion)
    assert estado["estado"] == "fallido" and "almacenamiento" in estado["mensaje"]
    assert servicios.github.activadas == []


def test_falla_de_github_marca_fallida_y_borra_el_excel(cliente, servicios, jefa):
    servicios.github.falla = True
    r = _subir(cliente, jefa)
    assert r.status_code == 503 and "GitHub" in r.json()["detail"]
    [id_importacion] = servicios.storage.listar_ids()
    assert servicios.storage.estado(id_importacion)["estado"] == "fallido"
    assert imp.ruta_archivo(id_importacion) not in servicios.storage.objetos
    assert _subir(cliente, jefa).status_code == 503                         # una fallida no bloquea


# ---------------------------------------------------------------- consultar

def test_detalle_e_historial(cliente, servicios, jefa):
    servicios.storage.poner_estado("20261215-090000-aaaa", estado="terminado", etapa="terminado",
                                   actualizado_en=_hace(60), ejecucion_id=7, fecha_calculo="2026-12-15",
                                   hojas={"stock": {"recibidas": 30, "cargadas": 28, "rechazadas": 2, "nuevas": 28},
                                          "ventas": {"recibidas": 28, "cargadas": 28, "rechazadas": 0, "nuevas": 20}},
                                   alertas=[{"sku": "ENS-001"}, {"sku": "ENS-002"}])
    servicios.storage.poner_estado("20261216-090000-bbbb", estado="rechazado", etapa="terminado", actualizado_en=_hace(5))
    servicios.storage.poner_estado("20261214-090000-cccc", estado="ya_procesado", etapa="terminado", actualizado_en=_hace(9))
    filas = cliente.get("/importaciones", headers=jefa).json()
    assert [f["id"] for f in filas] == ["20261216-090000-bbbb", "20261215-090000-aaaa", "20261214-090000-cccc"]
    assert filas[1]["totales"] == {"recibidas": 58, "cargadas": 56, "rechazadas": 2, "nuevas": 48}
    assert filas[1]["alertas"] == 2 and filas[0]["totales"] is None
    assert [f["id"] for f in cliente.get("/importaciones", params={"limite": 1}, headers=jefa).json()] == \
        ["20261216-090000-bbbb"]
    assert cliente.get("/importaciones", params={"limite": 0}, headers=jefa).status_code == 422
    assert cliente.get("/importaciones/20261215-090000-aaaa", headers=jefa).json()["ejecucion_id"] == 7
    for id_invalido in ("20261299-000000-zzzz", "..%2Fsecreto", "20261215-090000-AAAA"):
        assert cliente.get(f"/importaciones/{id_invalido}", headers=jefa).status_code == 404


def test_nuevo_id_y_reglas():
    momento = imp.ahora()
    assert imp.PATRON_ID.match(imp.nuevo_id(momento)) and imp.nuevo_id(momento).startswith(f"{momento:%Y%m%d-%H%M%S}")
    assert not imp.bloquea(None, momento)
    assert not imp.bloquea({"estado": "en_cola"}, momento)                  # sin fecha legible: no bloquea
    assert imp.bloquea({"estado": "en_cola", "actualizado_en": momento.isoformat()}, momento)
    assert imp.CLAVE_BLOQUEO_IMPORTACION == int.from_bytes(b"VMIMPORT", "big") < 2 ** 63
