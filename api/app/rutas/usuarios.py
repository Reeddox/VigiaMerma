"""Usuarios y sus áreas.

Listar usuarios y asignar áreas (RF-37): jefatura y administrador.
Crear y modificar usuarios: solo el administrador.
"""
from __future__ import annotations

import psycopg
from fastapi import APIRouter, Depends, HTTPException, status

from ..db import obtener_conexion
from ..esquemas import AreasCambio, Usuario, UsuarioCambios, UsuarioNuevo
from ..seguridad import SQL_USUARIO, hashear_clave, requiere_rol

router = APIRouter(prefix="/usuarios", tags=["Usuarios"])

_solo_admin = requiere_rol("administrador")
_jefatura_o_admin = requiere_rol("jefatura", "administrador")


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
    return conn.execute(SQL_USUARIO + " WHERE u.usuario_id = %s", (fila["usuario_id"],)).fetchone()


def reemplazar_areas(conn: psycopg.Connection, usuario_id: int, codigos: list[str],
                     asignada_por: int | None) -> dict:
    """Deja al usuario exactamente con las áreas indicadas (RF-37). Usado por la API y la CLI.

    Las áreas que ya tenía conservan quién y cuándo las asignó; las nuevas registran a
    `asignada_por`. Lanza 404 si el usuario no existe y 422 si un código no existe.
    """
    codigos = sorted({c.strip().lower() for c in codigos if c.strip()})
    if conn.execute("SELECT 1 FROM app.usuario WHERE usuario_id = %s", (usuario_id,)).fetchone() is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe el usuario")
    encontrados = {r["codigo"]: r["categoria_id"] for r in conn.execute(
        "SELECT codigo, categoria_id FROM app.categoria WHERE codigo = ANY(%s::text[])", (codigos,))}
    faltantes = [c for c in codigos if c not in encontrados]
    if faltantes:
        raise HTTPException(422,
                            f"No existe el área: {', '.join(faltantes)}")
    ids = list(encontrados.values())
    conn.execute("DELETE FROM app.usuario_area WHERE usuario_id = %s AND NOT (categoria_id = ANY(%s::smallint[]))",
                 (usuario_id, ids))
    conn.execute("""
        INSERT INTO app.usuario_area (usuario_id, categoria_id, asignada_por)
        SELECT %s, unnest(%s::smallint[]), %s
        ON CONFLICT (usuario_id, categoria_id) DO NOTHING""", (usuario_id, ids, asignada_por))
    return conn.execute(SQL_USUARIO + " WHERE u.usuario_id = %s", (usuario_id,)).fetchone()


@router.get("", response_model=list[Usuario], summary="Listar usuarios con sus áreas",
            dependencies=[Depends(_jefatura_o_admin)])
def listar(conn: psycopg.Connection = Depends(obtener_conexion)):
    return conn.execute(SQL_USUARIO + " ORDER BY u.username").fetchall()


@router.post("", response_model=Usuario, status_code=status.HTTP_201_CREATED, summary="Crear usuario",
             dependencies=[Depends(_solo_admin)])
def crear(datos: UsuarioNuevo, conn: psycopg.Connection = Depends(obtener_conexion)):
    return crear_usuario(conn, datos)


@router.patch("/{usuario_id}", response_model=Usuario, summary="Modificar, desactivar o cambiar clave")
def modificar(usuario_id: int, cambios: UsuarioCambios,
              conn: psycopg.Connection = Depends(obtener_conexion),
              admin: dict = Depends(_solo_admin)):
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
    return conn.execute(SQL_USUARIO + " WHERE u.usuario_id = %s", (usuario_id,)).fetchone()


@router.put("/{usuario_id}/areas", response_model=Usuario, summary="Reemplazar las áreas de un usuario")
def asignar_areas(usuario_id: int, cambio: AreasCambio,
                  conn: psycopg.Connection = Depends(obtener_conexion),
                  quien: dict = Depends(_jefatura_o_admin)):
    """Deja al usuario con las áreas indicadas y registra quién las asignó (RF-37).
    Responde 422 si algún código no existe."""
    return reemplazar_areas(conn, usuario_id, cambio.areas, quien["usuario_id"])
