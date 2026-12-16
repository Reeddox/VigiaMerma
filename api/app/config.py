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
    # Se quitan espacios, saltos de línea y comillas que se cuelan al pegar el valor en un panel web
    database_url: str = field(default_factory=lambda: os.getenv("DATABASE_URL", "").strip().strip("'\""))
    jwt_secreto: str = field(default_factory=lambda: os.getenv("JWT_SECRETO", "").strip())
    jwt_algoritmo: str = "HS256"
    # Un token dura una jornada de trabajo; luego hay que volver a iniciar sesión (RNF-01)
    jwt_expira_minutos: int = field(default_factory=lambda: int(os.getenv("JWT_EXPIRA_MINUTOS", "480")))
    zona_horaria: ZoneInfo = field(default_factory=lambda: ZoneInfo(os.getenv("ZONA_HORARIA", "America/Santiago")))
    origenes_cors: list[str] = field(default_factory=lambda: _lista(os.getenv("CORS_ORIGENES")))
    pool_max: int = field(default_factory=lambda: int(os.getenv("POOL_MAX", "5")))
    # Ruta de la clave de la cuenta de servicio de Firebase (RF-40). Vacía: no se envían notificaciones
    firebase_credenciales: str = field(
        default_factory=lambda: os.getenv("FIREBASE_CREDENCIALES", "").strip().strip("'\""))
    # Importación de Excel desde el portal web. Son opcionales: si falta alguna, las rutas de
    # /importaciones responden 503 y el resto de la API funciona igual (validar() no las exige).
    supabase_url: str = field(default_factory=lambda: os.getenv("SUPABASE_URL", "").strip().strip("'\"").rstrip("/"))
    supabase_service_key: str = field(
        default_factory=lambda: os.getenv("SUPABASE_SERVICE_KEY", "").strip().strip("'\""))
    github_token_importacion: str = field(
        default_factory=lambda: os.getenv("GITHUB_TOKEN_IMPORTACION", "").strip().strip("'\""))
    github_repo: str = field(default_factory=lambda: os.getenv("GITHUB_REPO", "Reeddox/VigiaMerma").strip())
    github_ref: str = field(default_factory=lambda: os.getenv("GITHUB_REF", "main").strip())

    @property
    def importacion_configurada(self) -> bool:
        return all([self.supabase_url, self.supabase_service_key, self.github_token_importacion,
                    self.github_repo, self.github_ref])

    def validar(self) -> None:
        if not self.database_url:
            raise RuntimeError("Falta DATABASE_URL (ver .env.example)")
        if not self.database_url.startswith(("postgresql://", "postgres://")):
            # No se muestra el valor para no exponer la contraseña en los logs
            raise RuntimeError("DATABASE_URL debe comenzar con postgresql:// (revise que no tenga texto extra al inicio)")
        if len(self.jwt_secreto) < 32:
            raise RuntimeError("JWT_SECRETO debe tener al menos 32 caracteres (ver .env.example)")


config = Configuracion()
