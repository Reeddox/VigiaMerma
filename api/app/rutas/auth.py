"""Inicio de sesión (RF-01, RNF-01, RNF-02)."""
from __future__ import annotations

import psycopg
from fastapi import APIRouter, Depends, HTTPException, Request, status
from fastapi.security import OAuth2PasswordRequestForm

from ..db import obtener_conexion
from ..esquemas import Token, Usuario
from ..seguridad import SQL_USUARIO, crear_token, usuario_actual, verificar_clave

router = APIRouter(prefix="/auth", tags=["Autenticación"])


@router.post("/login", response_model=Token, summary="Iniciar sesión")
def login(request: Request, form: OAuth2PasswordRequestForm = Depends(),
          conn: psycopg.Connection = Depends(obtener_conexion)):
    """Recibe `username` y `password` como formulario (application/x-www-form-urlencoded)
    y devuelve un token JWT. Las credenciales incorrectas se rechazan con 401."""
    username = form.username.strip().lower()
    fila = conn.execute("""
        SELECT u.usuario_id, u.username, u.nombre, u.email, u.password_hash, u.activo, r.nombre AS rol
        FROM app.usuario u JOIN app.rol r USING (rol_id) WHERE lower(u.username) = %s""",
        (username,)).fetchone()

    valido = verificar_clave(form.password, fila["password_hash"] if fila else None) and bool(fila and fila["activo"])
    conn.execute(
        "INSERT INTO app.registro_acceso (username, usuario_id, exito, ip, agente) VALUES (%s, %s, %s, %s, %s)",
        (username[:50], fila["usuario_id"] if fila else None, valido,
         request.client.host if request.client else None, request.headers.get("user-agent", "")[:300]))
    if not valido:
        conn.commit()  # el intento fallido queda registrado aunque se responda 401
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Usuario o contraseña incorrectos",
                            headers={"WWW-Authenticate": "Bearer"})

    conn.execute("UPDATE app.usuario SET ultimo_acceso = now() WHERE usuario_id = %s", (fila["usuario_id"],))
    token, expira_en = crear_token(fila["usuario_id"], fila["username"], fila["rol"])
    usuario = conn.execute(SQL_USUARIO + " WHERE u.usuario_id = %s", (fila["usuario_id"],)).fetchone()
    return Token(access_token=token, expira_en=expira_en, usuario=Usuario(**usuario))


@router.get("/yo", response_model=Usuario, summary="Usuario de la sesión actual")
def yo(usuario: dict = Depends(usuario_actual)):
    """Incluye las áreas asignadas al usuario (RF-37)."""
    return usuario
