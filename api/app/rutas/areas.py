"""Áreas de la tienda: las categorías de productos (RF-37)."""
from __future__ import annotations

import psycopg
from fastapi import APIRouter, Depends

from ..db import obtener_conexion
from ..esquemas import Area
from ..seguridad import usuario_actual

router = APIRouter(prefix="/areas", tags=["Áreas"], dependencies=[Depends(usuario_actual)])


@router.get("", response_model=list[Area], summary="Áreas (categorías activas)")
def listar(conn: psycopg.Connection = Depends(obtener_conexion)):
    return conn.execute("SELECT codigo, nombre FROM app.categoria WHERE activo ORDER BY nombre").fetchall()
