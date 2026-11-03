"""Configuración de la API, leída desde variables de entorno (o un archivo .env)."""
from __future__ import annotations

import os
from dataclasses import dataclass, field
from zoneinfo import ZoneInfo

try:
    from dotenv import load_dotenv
    load_dotenv()
except ImportError:
    pass


def _lista(valor: str | None) -> list[str]:
    return [v.strip() for v in (valor or "").split(",") if v.strip()]


@dataclass(frozen=True)
class Configuracion:
    database_url: str = field(default_factory=lambda: os.getenv("DATABASE_URL", ""))
    jwt_secreto: str = field(default_factory=lambda: os.getenv("JWT_SECRETO", ""))
    jwt_algoritmo: str = "HS256"
    # Un token dura una jornada de trabajo; luego hay que volver a iniciar sesión (RNF-01)
    jwt_expira_minutos: int = field(default_factory=lambda: int(os.getenv("JWT_EXPIRA_MINUTOS", "480")))
    zona_horaria: ZoneInfo = field(default_factory=lambda: ZoneInfo(os.getenv("ZONA_HORARIA", "America/Santiago")))
    origenes_cors: list[str] = field(default_factory=lambda: _lista(os.getenv("CORS_ORIGENES")))
    pool_max: int = field(default_factory=lambda: int(os.getenv("POOL_MAX", "5")))

    def validar(self) -> None:
        if not self.database_url:
            raise RuntimeError("Falta DATABASE_URL (ver .env.example)")
        if len(self.jwt_secreto) < 32:
            raise RuntimeError("JWT_SECRETO debe tener al menos 32 caracteres (ver .env.example)")


config = Configuracion()
