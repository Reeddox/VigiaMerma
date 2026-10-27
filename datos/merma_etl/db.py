"""Conexión a PostgreSQL y aplicación del esquema."""
from __future__ import annotations

from pathlib import Path

import psycopg

from .config import CARPETA_SQL


def conectar(url: str) -> psycopg.Connection:
    return psycopg.connect(url, autocommit=False)


def archivos_esquema(carpeta: Path = CARPETA_SQL) -> list[Path]:
    """Scripts 01_…07_ en orden (la carpeta sql/opcional no se aplica sola)."""
    return sorted(p for p in Path(carpeta).glob("[0-9][0-9]_*.sql"))


def aplicar_esquema(url: str, carpeta: Path = CARPETA_SQL) -> list[str]:
    """Ejecuta los scripts SQL en orden. Son idempotentes: se pueden repetir."""
    aplicados = []
    with psycopg.connect(url, autocommit=True) as conn:
        for ruta in archivos_esquema(carpeta):
            conn.execute(ruta.read_text(encoding="utf-8"))
            aplicados.append(ruta.name)
    return aplicados


def eliminar_esquema(url: str) -> None:
    """Borra los tres esquemas. Solo para pruebas o para reinstalar desde cero."""
    with psycopg.connect(url, autocommit=True) as conn:
        conn.execute("DROP SCHEMA IF EXISTS staging, app, dw CASCADE")
