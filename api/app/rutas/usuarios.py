"""Administración de usuarios (solo rol administrador)."""
from __future__ import annotations

import psycopg
from fastapi import APIRouter, Depends, HTTPException, status

from ..db import obtener_conexion
from ..esquemas import Usuario, UsuarioCambios, UsuarioNuevo
from ..seguridad import hashear_clave, requiere_rol

router = APIRouter(prefix="/usuarios", tags=["Usuarios"], dependencies=[Depends(requiere_rol("administrador"))])

_SELECT = """SELECT u.usuario_id, u.username, u.nombre, u.email, r.nombre AS rol, u.activo
             FROM app.usuario u JOIN app.rol r USING (rol_id)"""


def crear_usuario(conn: psycopg.Connection, datos: UsuarioNuevo) -> dict:
    """Usado por la API y por la línea de comandos (python -m app.cli)."""
    try:
        fila = conn.execute("""
            INSERT INTO app.usuario (username, nombre, email, password_hash, rol_id)
            SELECT %s, %s, %s, %s, rol_id FROM app.rol WHERE nombre = %s
            RETURNING usuario_id""",
            (datos.username.lower(), datos.nombre, datos.email, hashear_clave(datos.clave), datos.rol)).fetchone()
    except psycopg.errors.UniqueViolation:
        conn.rollback()
        raise HTTPException(status.HTTP_409_CONFLICT, "Ya existe un usuario con ese nombre o correo") from None
    return conn.execute(_SELECT + " WHERE u.usuario_id = %s", (fila["usuario_id"],)).fetchone()


@router.get("", response_model=list[Usuario], summary="Listar usuarios")
def listar(conn: psycopg.Connection = Depends(obtener_conexion)):
    return conn.execute(_SELECT + " ORDER BY u.username").fetchall()


@router.post("", response_model=Usuario, status_code=status.HTTP_201_CREATED, summary="Crear usuario")
def crear(datos: UsuarioNuevo, conn: psycopg.Connection = Depends(obtener_conexion)):
    return crear_usuario(conn, datos)


@router.patch("/{usuario_id}", response_model=Usuario, summary="Modificar, desactivar o cambiar clave")
def modificar(usuario_id: int, cambios: UsuarioCambios,
              conn: psycopg.Connection = Depends(obtener_conexion),
              admin: dict = Depends(requiere_rol("administrador"))):
    if usuario_id == admin["usuario_id"] and (cambios.activo is False or cambios.rol not in (None, "administrador")):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "No puede desactivarse ni quitarse el rol a sí mismo")
    sets, params = [], []
    if cambios.nombre is not None:
        sets.append("nombre = %s"); params.append(cambios.nombre)
    if cambios.activo is not None:
        sets.append("activo = %s"); params.append(cambios.activo)
    if cambios.rol is not None:
        sets.append("rol_id = (SELECT rol_id FROM app.rol WHERE nombre = %s)"); params.append(cambios.rol)
    if cambios.clave is not None:
        sets.append("password_hash = %s"); params.append(hashear_clave(cambios.clave))
    if sets:
        r = conn.execute(f"UPDATE app.usuario SET {', '.join(sets)} WHERE usuario_id = %s RETURNING usuario_id",
                         (*params, usuario_id)).fetchone()
    else:
        r = conn.execute("SELECT usuario_id FROM app.usuario WHERE usuario_id = %s", (usuario_id,)).fetchone()
    if r is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe el usuario")
    return conn.execute(_SELECT + " WHERE u.usuario_id = %s", (usuario_id,)).fetchone()
