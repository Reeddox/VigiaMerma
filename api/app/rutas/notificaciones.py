"""Avisos generales de la jefatura al personal de sala, por notificación push (RF-40).

Pensado para la página web: la jefatura escribe un aviso y lo envía al tema de un área
o de todas. Los operativos lo reciben en el teléfono si tienen la app instalada.
"""
from __future__ import annotations

import psycopg
from fastapi import APIRouter, Depends, HTTPException, status

from .. import notificaciones
from ..db import obtener_conexion
from ..esquemas import NotificacionEnviada, NotificacionNueva
from ..seguridad import requiere_rol

router = APIRouter(prefix="/notificaciones", tags=["Notificaciones"])

TODAS = "todas"


@router.post("", response_model=NotificacionEnviada,
             summary="Enviar un aviso a un área o a todas (jefatura y administrador)")
def enviar(datos: NotificacionNueva,
           conn: psycopg.Connection = Depends(obtener_conexion),
           _usuario: dict = Depends(requiere_rol("jefatura", "administrador"))):
    """Envía la notificación al tema del área, o al de cada área activa si `area` es `"todas"`
    (las mismas de `GET /areas`).

    Si la API no tiene configurado Firebase, o el envío falla, responde igual con `enviadas = 0`.
    Errores: 404 si el área no existe o está inactiva."""
    area = datos.area.lower()
    if area == TODAS:
        areas = [f["codigo"] for f in conn.execute(
            "SELECT codigo FROM app.categoria WHERE activo ORDER BY codigo").fetchall()]
    else:
        fila = conn.execute("SELECT codigo FROM app.categoria WHERE codigo = %s AND activo", (area,)).fetchone()
        if fila is None:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe el área")
        areas = [fila["codigo"]]
    enviadas = notificaciones.enviar_a_areas(areas, datos.titulo, datos.mensaje, {"tipo": "aviso"})
    return NotificacionEnviada(areas=areas, enviadas=enviadas, configuradas=notificaciones.configuradas())
