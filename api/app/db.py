"""Pool de conexiones a PostgreSQL (Supabase).

Se usa un pool pequeño porque el plan gratuito de Supabase admite pocas
conexiones simultáneas y la API solo hace consultas cortas.
"""
from __future__ import annotations

from collections.abc import Iterator

import psycopg
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

_pool: ConnectionPool | None = None


def abrir_pool(url: str, maximo: int = 5) -> ConnectionPool:
    global _pool
    if _pool is None:
        _pool = ConnectionPool(url, min_size=1, max_size=maximo, open=True,
                               kwargs={"row_factory": dict_row, "autocommit": False},
                               check=ConnectionPool.check_connection)
    return _pool


def cerrar_pool() -> None:
    global _pool
    if _pool is not None:
        _pool.close()
        _pool = None


def obtener_conexion() -> Iterator[psycopg.Connection]:
    """Dependencia de FastAPI: entrega una conexión del pool por solicitud.
    Hace commit si la solicitud termina bien y rollback si hay un error."""
    if _pool is None:
        raise RuntimeError("El pool de conexiones no está abierto")
    with _pool.connection() as conn:
        yield conn
