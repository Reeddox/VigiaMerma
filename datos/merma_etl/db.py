"""Conexión a PostgreSQL y aplicación del esquema."""
from __future__ import annotations

from pathlib import Path

import psycopg

from .config import CARPETA_SQL


def conectar(url: str) -> psycopg.Connection:
    return psycopg.connect(url, autocommit=False)


def archivos_esquema(carpeta: Path = CARPETA_SQL) -> list[Path]:
    """Scripts 01_…13_ en orden (la carpeta sql/opcional no se aplica sola)."""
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
    """Borra todos los esquemas del sistema. Solo para pruebas o para reinstalar desde cero."""
    with psycopg.connect(url, autocommit=True) as conn:
        conn.execute("DROP SCHEMA IF EXISTS staging, app, dw, simulacion, monitoreo CASCADE")


def reiniciar_dw(url: str, carpeta: Path = CARPETA_SQL) -> list[str]:
    """Reinstala el data warehouse desde cero conservando la configuración de la aplicación.

    Borra los esquemas dw y staging, las alertas y la bitácora del ETL (todo se
    regenera al volver a cargar los archivos). Las alertas que se borran incluyen las
    enviadas por la jefatura y la atención registrada en ellas: apuntan a productos y
    fechas del DW, que se regeneran con llaves nuevas, y no se pueden recuperar.
    Conserva usuarios, roles, categorías, áreas asignadas (app.usuario_area), umbrales
    y el registro de accesos. Los esquemas simulacion y monitoreo tampoco se tocan: registrar-simulacion
    reemplaza el contenido del primero. Luego vuelve a aplicar todos los scripts.
    """
    with psycopg.connect(url, autocommit=True) as conn:
        conn.execute("DROP SCHEMA IF EXISTS dw, staging CASCADE")
        conn.execute("DROP TABLE IF EXISTS app.alerta")
        existe = conn.execute("SELECT to_regclass('app.etl_ejecucion') IS NOT NULL").fetchone()[0]
        if existe:
            conn.execute("TRUNCATE app.etl_rechazo, app.etl_archivo, app.etl_ejecucion RESTART IDENTITY")
    return aplicar_esquema(url, carpeta)
