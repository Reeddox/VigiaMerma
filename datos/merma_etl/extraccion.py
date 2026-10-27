"""Extracción: lectura de archivos CSV o Excel exportados por la sucursal."""
from __future__ import annotations

import hashlib
from pathlib import Path

import pandas as pd

from .normalizacion import a_codigo, es_vacio, normalizar_columna
from .validacion import ESPECIFICACION, columnas_obligatorias

EXTENSIONES = {".csv", ".xlsx", ".xls"}

# Prefijo del nombre del archivo -> tipo. El orden de ORDEN_CARGA importa:
# primero las referencias (categorías, productos) y luego los hechos.
PREFIJOS = {
    "calendario": "calendario_retiro",
    "productos": "productos",
    "maestro": "productos",
    "stock": "stock",
    "inventario": "stock",
    "ventas": "ventas",
    "merma": "merma",
}
ORDEN_CARGA = ["calendario_retiro", "productos", "stock", "ventas", "merma"]


class ErrorArchivo(Exception):
    """El archivo completo no se puede procesar (formato o columnas)."""


def detectar_tipo(ruta: Path) -> str | None:
    if ruta.suffix.lower() not in EXTENSIONES or ruta.name.startswith(("~$", ".")):
        return None
    nombre = a_codigo(ruta.stem)
    for prefijo, tipo in PREFIJOS.items():
        if nombre.startswith(prefijo):
            return tipo
    return None


def listar_archivos(carpeta: Path) -> list[tuple[Path, str]]:
    """Archivos reconocidos de la carpeta, en orden de carga."""
    encontrados = [(r, detectar_tipo(r)) for r in Path(carpeta).iterdir() if r.is_file()]
    validos = [(r, t) for r, t in encontrados if t]
    return sorted(validos, key=lambda x: (ORDEN_CARGA.index(x[1]), x[0].name))


def hash_archivo(ruta: Path) -> str:
    h = hashlib.sha256()
    with open(ruta, "rb") as f:
        for bloque in iter(lambda: f.read(65536), b""):
            h.update(bloque)
    return h.hexdigest()


def leer_archivo(ruta: Path, tipo: str) -> pd.DataFrame:
    """Devuelve las filas del archivo como texto, con encabezados estandarizados
    y la columna `_fila` (número de fila en el archivo; 1 = encabezado)."""
    ruta = Path(ruta)
    try:
        if ruta.suffix.lower() == ".csv":
            df = _leer_csv(ruta)
        else:
            df = pd.read_excel(ruta, dtype=str, keep_default_na=False)
    except Exception as exc:  # archivo dañado, formato no reconocido, etc.
        raise ErrorArchivo(f"no se pudo leer {ruta.name}: {exc}") from exc

    df.columns = [normalizar_columna(c) for c in df.columns]
    faltan = [c for c in columnas_obligatorias(tipo) if c not in df.columns]
    if faltan:
        raise ErrorArchivo(f"{ruta.name}: faltan columnas obligatorias {faltan}")

    columnas = [c for c in ESPECIFICACION[tipo]["campos"] if c in df.columns]
    df = df[columnas].map(lambda v: "" if es_vacio(v) else str(v))
    df.insert(0, "_fila", range(2, len(df) + 2))
    vacias = (df[columnas] == "").all(axis=1)  # filas en blanco al final de un Excel
    return df[~vacias].reset_index(drop=True)


def _leer_csv(ruta: Path) -> pd.DataFrame:
    for codificacion in ("utf-8-sig", "latin-1"):
        try:
            with open(ruta, encoding=codificacion) as f:
                encabezado = f.readline()
            # Excel en español exporta con ';' (la coma es separador decimal)
            sep = ";" if encabezado.count(";") >= encabezado.count(",") else ","
            return pd.read_csv(ruta, sep=sep, dtype=str, keep_default_na=False, encoding=codificacion)
        except UnicodeDecodeError:
            continue
    raise ErrorArchivo(f"codificación no reconocida en {ruta.name}")
