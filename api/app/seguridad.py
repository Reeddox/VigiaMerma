"""Contraseñas con bcrypt (RNF-02), tokens JWT con expiración (RNF-01), control por rol y por área (RF-38)."""
from __future__ import annotations

from collections.abc import Callable
from datetime import datetime, timedelta, timezone

import bcrypt
import jwt
import psycopg
from fastapi import Depends, HTTPException, status
from fastapi.security import OAuth2PasswordBearer

from .config import config
from .db import obtener_conexion

ROLES = ("operativo", "jefatura", "administrador")

# bcrypt solo considera los primeros 72 bytes; se rechazan contraseñas más largas
MAX_BYTES_CLAVE = 72

esquema_oauth2 = OAuth2PasswordBearer(tokenUrl="/auth/login")

# Hash de una clave cualquiera: se compara contra él cuando el usuario no existe,
# para que la respuesta tarde lo mismo y no revele qué usuarios existen.
_HASH_FICTICIO = bcrypt.hashpw(b"usuario-inexistente", bcrypt.gensalt()).decode()

# Datos públicos de un usuario, con sus áreas como lista de {codigo, nombre} (RF-37).
SQL_USUARIO = """
    SELECT u.usuario_id, u.username, u.nombre, u.email, r.nombre AS rol, u.activo,
           coalesce((SELECT json_agg(json_build_object('codigo', c.codigo, 'nombre', c.nombre)
                                     ORDER BY c.nombre)
                     FROM app.usuario_area ua JOIN app.categoria c USING (categoria_id)
                     WHERE ua.usuario_id = u.usuario_id), '[]'::json) AS areas
    FROM app.usuario u JOIN app.rol r USING (rol_id)"""


def hashear_clave(clave: str) -> str:
    datos = clave.encode("utf-8")
    if len(datos) > MAX_BYTES_CLAVE:
        raise ValueError("la contraseña no puede superar 72 bytes")
    return bcrypt.hashpw(datos, bcrypt.gensalt(rounds=12)).decode()


def verificar_clave(clave: str, hash_guardado: str | None) -> bool:
    datos = clave.encode("utf-8")[:MAX_BYTES_CLAVE]
    try:
        return bcrypt.checkpw(datos, (hash_guardado or _HASH_FICTICIO).encode()) and hash_guardado is not None
    except ValueError:  # hash con formato inválido
        return False


def crear_token(usuario_id: int, username: str, rol: str) -> tuple[str, int]:
    expira_en = config.jwt_expira_minutos * 60
    ahora = datetime.now(timezone.utc)
    carga = {"sub": str(usuario_id), "usuario": username, "rol": rol,
             "iat": ahora, "exp": ahora + timedelta(seconds=expira_en)}
    return jwt.encode(carga, config.jwt_secreto, algorithm=config.jwt_algoritmo), expira_en


_NO_AUTORIZADO = HTTPException(
    status_code=status.HTTP_401_UNAUTHORIZED,
    detail="Sesión no válida o expirada. Inicie sesión nuevamente.",
    headers={"WWW-Authenticate": "Bearer"},
)


def usuario_actual(token: str = Depends(esquema_oauth2),
                   conn: psycopg.Connection = Depends(obtener_conexion)) -> dict:
    """Valida el token y que el usuario siga activo en la base."""
    try:
        carga = jwt.decode(token, config.jwt_secreto, algorithms=[config.jwt_algoritmo],
                           options={"require": ["exp", "sub"]})
        usuario_id = int(carga["sub"])
    except (jwt.PyJWTError, ValueError):
        raise _NO_AUTORIZADO from None
    usuario = conn.execute(SQL_USUARIO + " WHERE u.usuario_id = %s", (usuario_id,)).fetchone()
    if usuario is None or not usuario["activo"]:
        raise _NO_AUTORIZADO
    return usuario


def requiere_rol(*roles: str) -> Callable[..., dict]:
    """Dependencia que deja pasar solo a los roles indicados."""
    def verificar(usuario: dict = Depends(usuario_actual)) -> dict:
        if usuario["rol"] not in roles:
            raise HTTPException(status.HTTP_403_FORBIDDEN, "Su rol no tiene permiso para esta acción")
        return usuario
    return verificar


def areas_visibles(usuario: dict) -> list[str] | None:
    """Códigos de las áreas que puede ver el usuario (RF-38).

    El rol operativo ve solo sus áreas (una lista vacía si no tiene ninguna); la
    jefatura y el administrador ven todo, lo que se indica con None (sin filtro).
    """
    if usuario["rol"] == "operativo":
        return [a["codigo"] for a in usuario["areas"]]
    return None
