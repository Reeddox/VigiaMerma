"""Configuración leída desde variables de entorno (o un archivo .env)."""
from __future__ import annotations

import os
from datetime import date, datetime
from pathlib import Path
from zoneinfo import ZoneInfo

try:
    from dotenv import load_dotenv
    load_dotenv()
except ImportError:  # python-dotenv es opcional
    pass

RAIZ = Path(__file__).resolve().parent.parent
CARPETA_SQL = RAIZ / "sql"
ZONA_HORARIA = ZoneInfo(os.getenv("ZONA_HORARIA", "America/Santiago"))


def url_base_datos() -> str:
    url = (os.getenv("DATABASE_URL") or "").strip().strip("'\"")
    if not url:
        raise SystemExit("Falta la variable de entorno DATABASE_URL (ver .env.example)")
    if not url.startswith(("postgresql://", "postgres://")):
        raise SystemExit("DATABASE_URL debe comenzar con postgresql:// (revise que no tenga texto extra al inicio)")
    return url


def credenciales_firebase() -> str:
    """Ruta de la clave de la cuenta de servicio de Firebase (RF-40). Vacía: no se notifica."""
    return (os.getenv("FIREBASE_CREDENCIALES") or "").strip().strip("'\"")


def carpeta_entrada() -> Path:
    return Path(os.getenv("CARPETA_ENTRADA", RAIZ / "entrada"))


def hoy() -> date:
    return datetime.now(ZONA_HORARIA).date()
