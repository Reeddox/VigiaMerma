"""Importación de un Excel subido desde el portal web (lo ejecuta .github/workflows/importacion.yml).

    python importar_desde_portal.py --id 20261217-110312-ab12
    python importar_desde_portal.py --id 20261217-110312-ab12 --marcar-fallido   # paso if: failure()

Prepara el archivo y lo pasa por el mismo ETL de siempre (merma_etl.pipeline.ejecutar_etl), sin
modificarlo. En cada etapa actualiza <id>/estado.json en Supabase Storage:

  preparando        descarga el Excel y lee las hojas Productos, Stock y Ventas
  revisando_archivo columnas obligatorias de cada hoja y regla de fechas (si falla, no se carga NADA)
  procesando        escribe cada hoja como CSV y ejecuta el ETL; recalcula el índice de
                    ultimo_cierre + 1, incluyendo lo importado
  terminado         resultado: conteos por hoja, rechazos con la fila del Excel y alertas creadas

El Excel se borra de Storage siempre al terminar, con éxito o con error. El log muestra solo
conteos: nunca SKU, descripciones ni secretos.

Variables de entorno: DATABASE_URL, SUPABASE_URL, SUPABASE_SERVICE_KEY y, opcional,
FIREBASE_CREDENCIALES (sin ella se carga sin notificaciones push).
"""
from __future__ import annotations

import argparse
import csv
import json
import logging
import os
import re
import sys
import tempfile
import urllib.error
import urllib.request
from dataclasses import dataclass, field
from datetime import date, datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

sys.path.insert(0, str(Path(__file__).resolve().parent))

from merma_etl.normalizacion import ValorInvalido, a_codigo, es_vacio, normalizar_columna, parsear_fecha  # noqa: E402
from merma_etl.validacion import columnas_obligatorias  # noqa: E402

log = logging.getLogger("importacion")

ZONA = ZoneInfo(os.getenv("ZONA_HORARIA", "America/Santiago"))
BUCKET = "importaciones"
PATRON_ID = re.compile(r"^\d{8}-\d{6}-[a-z0-9]{4}$")
FINALES = ("terminado", "terminado_con_rechazos", "rechazado", "ya_procesado", "fallido")

# Hojas reconocidas, por nombre sin mayúsculas ni tildes -> tipo de archivo del ETL
HOJAS = {"productos": "productos", "stock": "stock", "ventas": "ventas"}
NOMBRE_HOJA = {"productos": "Productos", "stock": "Stock", "ventas": "Ventas"}
IGNORADAS = {"instrucciones"}
# Nombre de cada campo obligatorio del ETL como aparece en la plantilla (para los mensajes)
NOMBRE_COLUMNA = {"sku": "SKU", "descripcion": "Descripción", "categoria": "Categoría",
                  "fecha": "Fecha", "stock": "Stock", "unidades": "Unidades"}
LIMITE_RECHAZOS = 500
SUGERENCIA = "Usa la plantilla oficial."


class Rechazo(Exception):
    """El archivo no se puede importar: no se carga nada. El mensaje es para el usuario."""


# ---------------------------------------------------------------- Storage

class Storage:
    """Cliente mínimo de Supabase Storage con la biblioteca estándar (clave de servicio)."""

    def __init__(self, url: str, clave: str, bucket: str = BUCKET):
        self.base = f"{url.rstrip('/')}/storage/v1"
        self.bucket = bucket
        self.cabeceras = {"Authorization": f"Bearer {clave}", "apikey": clave}

    def _pedir(self, metodo: str, ruta: str, datos: bytes | None = None, cabeceras: dict | None = None):
        req = urllib.request.Request(f"{self.base}{ruta}", data=datos, method=metodo,
                                     headers={**self.cabeceras, **(cabeceras or {})})
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return r.status, r.read()
        except urllib.error.HTTPError as exc:
            return exc.code, b""

    def leer(self, ruta: str) -> bytes | None:
        codigo, cuerpo = self._pedir("GET", f"/object/authenticated/{self.bucket}/{ruta}")
        if codigo == 200:
            return cuerpo
        if codigo in (400, 404):
            return None
        raise RuntimeError(f"Storage respondió HTTP {codigo} al leer")

    def subir(self, ruta: str, contenido: bytes, tipo: str) -> None:
        codigo, _ = self._pedir("POST", f"/object/{self.bucket}/{ruta}", contenido,
                                {"Content-Type": tipo, "x-upsert": "true"})
        if codigo not in (200, 201):
            raise RuntimeError(f"Storage respondió HTTP {codigo} al escribir")

    def borrar(self, rutas: list[str]) -> None:
        codigo, _ = self._pedir("DELETE", f"/object/{self.bucket}", json.dumps({"prefixes": rutas}).encode(),
                                {"Content-Type": "application/json"})
        if codigo not in (200, 204):
            raise RuntimeError(f"Storage respondió HTTP {codigo} al borrar")


def ruta_archivo(id_importacion: str) -> str:
    return f"{id_importacion}/archivo.xlsx"


def ruta_estado(id_importacion: str) -> str:
    return f"{id_importacion}/estado.json"


def ahora() -> str:
    return datetime.now(ZONA).isoformat(timespec="seconds")


def guardar_estado(storage, documento: dict, **cambios) -> dict:
    """Aplica los cambios a estado.json (en memoria) y lo vuelve a subir."""
    documento.update(cambios, actualizado_en=ahora())
    storage.subir(ruta_estado(documento["id"]),
                  json.dumps(documento, ensure_ascii=False, default=str).encode("utf-8"), "application/json")
    return documento


# ---------------------------------------------------------------- lectura del Excel

@dataclass
class Hoja:
    tipo: str
    nombre: str                   # nombre de la hoja en el Excel
    encabezados: list[str]
    filas: list[list[str]]        # filas de datos desde la fila 2 del Excel, incluidas las vacías intermedias

    @property
    def con_datos(self) -> bool:
        return any(any(v != "" for v in fila) for fila in self.filas)


@dataclass
class Libro:
    hojas: dict[str, Hoja] = field(default_factory=dict)
    avisos: list[str] = field(default_factory=list)

    @property
    def con_datos(self) -> dict[str, Hoja]:
        return {t: h for t, h in self.hojas.items() if h.con_datos}


def texto_celda(valor) -> str:
    """Valor de una celda como texto que el ETL sabe leer (fechas dd-mm-aaaa, enteros sin .0)."""
    if valor is None:
        return ""
    if isinstance(valor, datetime):
        return valor.strftime("%d-%m-%Y")
    if isinstance(valor, date):
        return valor.strftime("%d-%m-%Y")
    if isinstance(valor, bool):
        return str(valor)
    if isinstance(valor, float):
        return str(int(valor)) if valor.is_integer() else repr(valor)
    return str(valor)


def leer_libro(ruta: Path) -> Libro:
    """Lee las hojas Productos, Stock y Ventas. El encabezado debe estar en la fila 1."""
    from openpyxl import load_workbook
    try:
        libro_xl = load_workbook(ruta, read_only=True, data_only=True)
    except Exception:
        raise Rechazo("El archivo no se pudo leer como Excel (.xlsx). " + SUGERENCIA) from None
    libro = Libro()
    try:
        for hoja_xl in libro_xl.worksheets:
            codigo = a_codigo(hoja_xl.title)
            if codigo in IGNORADAS:
                continue
            tipo = HOJAS.get(codigo)
            if tipo is None:
                libro.avisos.append(f"Se ignoró la hoja «{hoja_xl.title}»: solo se leen Productos, Stock y Ventas.")
                continue
            if tipo in libro.hojas:
                libro.avisos.append(f"Se ignoró la hoja «{hoja_xl.title}»: ya se leyó otra hoja {NOMBRE_HOJA[tipo]}.")
                continue
            filas = [[texto_celda(v) for v in fila] for fila in hoja_xl.iter_rows(values_only=True)]
            encabezados = filas[0] if filas else []
            while encabezados and encabezados[-1].strip() == "":
                encabezados = encabezados[:-1]
            n = len(encabezados)
            datos = [(f + [""] * n)[:n] for f in filas[1:]]
            while datos and all(v == "" for v in datos[-1]):  # filas vacías al final de la hoja
                datos.pop()
            libro.hojas[tipo] = Hoja(tipo, hoja_xl.title, encabezados, datos)
    finally:
        libro_xl.close()
    return libro


# ---------------------------------------------------------------- revisión del archivo

def revisar_estructura(libro: Libro) -> None:
    """Cada hoja con datos debe tener las columnas obligatorias del ETL (mismo criterio que
    leer_archivo: normalizar_columna y columnas_obligatorias). Si falta alguna, no se carga nada."""
    for tipo, hoja in libro.con_datos.items():
        presentes = {normalizar_columna(e) for e in hoja.encabezados if e.strip()}
        faltan = [NOMBRE_COLUMNA.get(c, c) for c in columnas_obligatorias(tipo) if c not in presentes]
        if len(faltan) == 1:
            raise Rechazo(f"La hoja {NOMBRE_HOJA[tipo]} no tiene la columna '{faltan[0]}'. {SUGERENCIA}")
        if faltan:
            lista = ", ".join(f"'{c}'" for c in faltan[:-1]) + f" y '{faltan[-1]}'"
            raise Rechazo(f"La hoja {NOMBRE_HOJA[tipo]} no tiene las columnas {lista}. {SUGERENCIA}")


def _fechas(hoja: Hoja) -> list[date]:
    """Fechas legibles de la columna Fecha. Las ilegibles las rechaza el ETL fila por fila."""
    columnas = [normalizar_columna(e) for e in hoja.encabezados]
    if "fecha" not in columnas:
        return []
    i = columnas.index("fecha")
    fechas = []
    for fila in hoja.filas:
        if es_vacio(fila[i]):
            continue
        try:
            fechas.append(parsear_fecha(fila[i]))
        except ValorInvalido:
            pass
    return fechas


def revisar_fechas(libro: Libro, ultimo: date | None) -> list[str]:
    """Regla de fechas de Stock y Ventas respecto del último cierre cargado.

    - Una fecha posterior al último cierre rechaza el archivo completo.
    - Si el stock más reciente es anterior al último cierre, se carga igual con un aviso.
    Devuelve los avisos."""
    if ultimo is None:
        raise Rechazo("La base todavía no tiene un cierre cargado: no se puede importar.")
    hojas = libro.con_datos
    por_hoja = {t: _fechas(hojas[t]) for t in ("stock", "ventas") if t in hojas}
    todas = [f for fechas in por_hoja.values() for f in fechas]
    if todas and max(todas) > ultimo:
        raise Rechazo(f"La fecha más reciente permitida es {ultimo:%d-%m-%Y} (último cierre cargado).")
    avisos = []
    if por_hoja.get("stock") and max(por_hoja["stock"]) < ultimo:
        avisos.append(f"Los productos con stock anterior al {ultimo:%d-%m-%Y} no entran en el cálculo de hoy.")
    return avisos


# ---------------------------------------------------------------- CSV para el ETL

def escribir_csv(libro: Libro, carpeta: Path, id_importacion: str) -> list[Path]:
    """Una hoja por CSV, con el prefijo que reconoce el ETL (productos_, stock_, ventas_).

    Los encabezados quedan tal como vienen (el ETL los normaliza). Las filas vacías intermedias
    se escriben como ';;;' para conservar la numeración: leer_archivo numera _fila desde 2 (la
    fila 1 es el encabezado) y descarta las vacías después de numerar, así que la fila de un
    rechazo es la misma fila del Excel. Una línea en blanco de verdad la saltaría pandas."""
    rutas = []
    for tipo, hoja in libro.con_datos.items():
        ruta = carpeta / f"{tipo}_{id_importacion}.csv"
        with open(ruta, "w", encoding="utf-8", newline="") as f:
            escritor = csv.writer(f, delimiter=";", lineterminator="\n")
            escritor.writerow(hoja.encabezados)
            escritor.writerows(hoja.filas)
        rutas.append(ruta)
    return rutas


# ---------------------------------------------------------------- resultado

def ultimo_cierre(url: str) -> date | None:
    import psycopg

    from merma_etl.generador_mixto import ultimo_cierre as consultar
    with psycopg.connect(url) as conn:
        return consultar(conn)


def leer_resultado(url: str, ejecucion_id: int) -> dict:
    """Conteos por hoja, rechazos y alertas creadas por la ejecución, desde la bitácora del ETL.

    Alertas creadas: app.alerta no guarda la ejecución que la creó. Se usa el mismo criterio que
    el ETL usa para notificar (carga.alertas_nuevas_por_area): alertas automáticas de la fecha de
    cálculo cuyo creada_en es el now() de la transacción del ETL, que cae entre el inicio y el fin
    de la ejecución en app.etl_ejecucion. Las que solo se actualizaron conservan su creada_en
    original, las de la jefatura tienen otro origen, y el grupo de concurrencia del flujo impide
    que otro ETL corra al mismo tiempo."""
    import psycopg
    from psycopg.rows import dict_row

    with psycopg.connect(url, row_factory=dict_row) as conn:
        ej = conn.execute("SELECT inicio, fin, estado, fecha_calculo, archivos_omitidos, mensaje "
                          "FROM app.etl_ejecucion WHERE ejecucion_id = %s", (ejecucion_id,)).fetchone()
        archivos = conn.execute("SELECT tipo, filas_leidas, filas_validas, filas_rechazadas, filas_insertadas "
                                "FROM app.etl_archivo WHERE ejecucion_id = %s ORDER BY archivo_id",
                                (ejecucion_id,)).fetchall()
        rechazos = conn.execute("SELECT tipo, fila, motivo FROM app.etl_rechazo WHERE ejecucion_id = %s "
                                "ORDER BY rechazo_id", (ejecucion_id,)).fetchall()
        alertas = conn.execute("""
            SELECT p.sku, p.descripcion, c.nombre AS area, a.indice_riesgo, a.unidades_riesgo
            FROM app.alerta a
            JOIN dw.dim_producto p USING (producto_key)
            LEFT JOIN app.categoria c ON c.codigo = p.categoria_codigo
            JOIN dw.dim_tiempo t ON t.fecha_key = a.fecha_key
            WHERE a.origen = 'automatica' AND t.fecha = %(fecha)s
              AND a.creada_en BETWEEN %(inicio)s AND %(fin)s
            ORDER BY a.indice_riesgo DESC, a.unidades_riesgo DESC, p.sku""",
            {"fecha": ej["fecha_calculo"], "inicio": ej["inicio"], "fin": ej["fin"]}).fetchall() \
            if ej and ej["fecha_calculo"] and ej["fin"] else []
    return {"ejecucion": ej, "archivos": archivos, "rechazos": rechazos, "alertas": alertas}


def armar_resultado(datos: dict, hojas_enviadas: list[str]) -> dict:
    """Campos de resultado de estado.json a partir de la bitácora del ETL (función pura)."""
    ej = datos["ejecucion"]
    hojas, avisos = {}, []
    for a in datos["archivos"]:
        h = {"recibidas": a["filas_leidas"], "cargadas": a["filas_validas"],
             "rechazadas": a["filas_rechazadas"], "nuevas": a["filas_insertadas"]}
        hojas[a["tipo"]] = h
        sin_cambio = h["cargadas"] - h["nuevas"]
        if sin_cambio > 0 and a["tipo"] in ("stock", "ventas"):
            avisos.append(f"{NOMBRE_HOJA[a['tipo']]}: {sin_cambio} filas ya existían para esa fecha y no se "
                          "modificaron (el inventario y las ventas de un día no se sobrescriben).")
        elif sin_cambio > 0 and a["tipo"] == "productos":
            avisos.append(f"Productos: {sin_cambio} productos sin cambios.")
    omitidas = [t for t in hojas_enviadas if t not in hojas]
    for t in omitidas:
        avisos.append(f"La hoja {NOMBRE_HOJA[t]} ya se había importado antes con el mismo contenido y se omitió.")

    rechazos = [{"hoja": NOMBRE_HOJA.get(r["tipo"], r["tipo"]), "fila": r["fila"], "motivo": r["motivo"]}
                for r in datos["rechazos"]]
    alertas = [{"sku": a["sku"], "descripcion": a["descripcion"], "area": a["area"],
                "indice_riesgo": float(a["indice_riesgo"]) if a["indice_riesgo"] is not None else None,
                "unidades_riesgo": float(a["unidades_riesgo"]) if a["unidades_riesgo"] is not None else None}
               for a in datos["alertas"]]

    if not hojas and omitidas:
        estado = "ya_procesado"
    elif ej["estado"] in ("con_rechazos", "con_errores"):
        estado = "terminado_con_rechazos"
    elif ej["estado"] == "exitoso":
        estado = "terminado"
    else:
        estado = "fallido"

    cargadas = sum(h["cargadas"] for h in hojas.values())
    nuevas = sum(h["nuevas"] for h in hojas.values())
    rechazadas = sum(h["rechazadas"] for h in hojas.values())
    fecha = f"{ej['fecha_calculo']:%d-%m-%Y}" if ej["fecha_calculo"] else "—"
    textos_alertas = (" No se generaron alertas nuevas." if not alertas
                      else " Se generó 1 alerta nueva de riesgo alto." if len(alertas) == 1
                      else f" Se generaron {len(alertas)} alertas nuevas de riesgo alto.")
    mensaje = {
        "terminado": f"Importación terminada: {cargadas} filas cargadas ({nuevas} nuevas o actualizadas). "
                     f"Se recalculó el índice del {fecha}." + textos_alertas,
        "terminado_con_rechazos": f"Importación terminada con rechazos: {cargadas} filas cargadas y {rechazadas} "
                                  f"rechazadas. Revisa los rechazos, corrígelos en el Excel y vuelve a subir solo "
                                  f"esas filas. Se recalculó el índice del {fecha}." + textos_alertas,
        "ya_procesado": "Este archivo ya se había importado: no se cargó nada nuevo.",
        "fallido": "La carga falló. Revisa el flujo Importación en GitHub Actions.",
    }[estado]
    # Un error de archivo completo (estado con_errores del ETL) ya viene en app.etl_rechazo, con
    # la fila vacía: se informa como un rechazo de esa hoja sin número de fila.
    return {"estado": estado, "mensaje": mensaje, "avisos": avisos, "hojas": hojas,
            "rechazos": rechazos[:LIMITE_RECHAZOS], "rechazos_total": len(rechazos), "alertas": alertas}


# ---------------------------------------------------------------- proceso completo

def procesar(id_importacion: str, url: str, storage, notificar: bool | None = None) -> dict:
    """Ejecuta la importación de punta a punta y devuelve el estado final. Nunca deja el Excel en Storage."""
    from merma_etl.pipeline import ejecutar_etl

    if notificar is None:
        notificar = bool(os.getenv("FIREBASE_CREDENCIALES", "").strip())
    previo = storage.leer(ruta_estado(id_importacion))
    estado = json.loads(previo) if previo else {"id": id_importacion, "creado_en": ahora()}
    estado.setdefault("avisos", [])
    try:
        guardar_estado(storage, estado, estado="procesando", etapa="preparando",
                       mensaje="Preparando el archivo.")
        contenido = storage.leer(ruta_archivo(id_importacion))
        if contenido is None:
            raise Rechazo("No se encontró el archivo subido. Vuelve a subirlo.")
        with tempfile.TemporaryDirectory(prefix="importacion_") as tmp:
            excel = Path(tmp) / "archivo.xlsx"
            excel.write_bytes(contenido)
            libro = leer_libro(excel)
            estado["avisos"] = list(libro.avisos)
            if not libro.con_datos:
                raise Rechazo("El archivo no trae datos.")
            log.info("Hojas con datos: %s", {t: len(h.filas) for t, h in libro.con_datos.items()})

            guardar_estado(storage, estado, etapa="revisando_archivo", mensaje="Revisando columnas y fechas.")
            revisar_estructura(libro)
            ultimo = ultimo_cierre(url)
            estado["avisos"] += revisar_fechas(libro, ultimo)
            fecha_calculo = ultimo + timedelta(days=1)

            guardar_estado(storage, estado, etapa="procesando", ultimo_cierre=ultimo.isoformat(),
                           fecha_calculo=fecha_calculo.isoformat(), mensaje="Cargando los datos y recalculando el índice.")
            carpeta = Path(tmp) / "csv"
            carpeta.mkdir()
            escribir_csv(libro, carpeta, id_importacion)
            r = ejecutar_etl(url, carpeta, origen="manual", fecha_calculo=fecha_calculo, notificar=notificar)
            log.info("Ejecución %s: %s · leídos %s, válidos %s, rechazados %s, insertados %s, omitidos %s, alertas %s",
                     r.ejecucion_id, r.estado, r.registros_leidos, r.registros_validos, r.registros_rechazados,
                     r.registros_insertados, r.archivos_omitidos, r.alertas_generadas)
            final = armar_resultado(leer_resultado(url, r.ejecucion_id), list(libro.con_datos))
        estado["avisos"] += final.pop("avisos")
        guardar_estado(storage, estado, etapa="terminado", ejecucion_id=r.ejecucion_id, **final)
    except Rechazo as exc:
        guardar_estado(storage, estado, estado="rechazado", etapa="terminado", mensaje=str(exc))
        log.info("Importación rechazada antes de cargar")
    except Exception as exc:
        guardar_estado(storage, estado, estado="fallido", etapa="terminado",
                       mensaje=f"La importación falló ({type(exc).__name__}). No se cargó el archivo o se "
                               "cargó solo en parte; revisa el flujo Importación en GitHub Actions.")
        raise
    finally:
        _borrar_excel(storage, id_importacion)
    log.info("Estado final: %s", estado["estado"])
    return estado


def marcar_fallido(id_importacion: str, storage) -> None:
    """Paso if: failure() del flujo: marca fallida la importación si el script no alcanzó a
    hacerlo, y borra el Excel."""
    try:
        previo = storage.leer(ruta_estado(id_importacion))
        estado = json.loads(previo) if previo else {"id": id_importacion, "creado_en": ahora()}
        if estado.get("estado") not in FINALES:
            guardar_estado(storage, estado, estado="fallido", etapa="terminado",
                           mensaje="La importación falló en GitHub Actions antes de terminar. "
                                   "Revisa el registro del flujo Importación y vuelve a subir el archivo.")
    finally:
        _borrar_excel(storage, id_importacion)


def _borrar_excel(storage, id_importacion: str) -> None:
    try:
        storage.borrar([ruta_archivo(id_importacion)])
        log.info("Excel borrado de Storage")
    except Exception:
        log.warning("No se pudo borrar el Excel de Storage: bórrenlo a mano (ver docs/operacion/importacion_portal.md)")


def main(argv: list[str] | None = None) -> int:
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--id", required=True)
    parser.add_argument("--marcar-fallido", action="store_true")
    args = parser.parse_args(argv)
    if not PATRON_ID.match(args.id):
        print("Id de importación con formato inválido", file=sys.stderr)
        return 2
    faltan = [v for v in ("SUPABASE_URL", "SUPABASE_SERVICE_KEY") + (() if args.marcar_fallido else ("DATABASE_URL",))
              if not os.getenv(v, "").strip()]
    if faltan:
        print(f"Faltan variables de entorno: {', '.join(faltan)}", file=sys.stderr)
        return 1
    storage = Storage(os.environ["SUPABASE_URL"].strip(), os.environ["SUPABASE_SERVICE_KEY"].strip())
    if args.marcar_fallido:
        marcar_fallido(args.id, storage)
        return 0
    estado = procesar(args.id, os.environ["DATABASE_URL"].strip(), storage)
    return 0 if estado["estado"] != "fallido" else 1


if __name__ == "__main__":
    sys.exit(main())
