"""Alertas de productos en riesgo alto (RF-36)."""
from __future__ import annotations

import psycopg
from fastapi import APIRouter, Depends, HTTPException, Query, status

from ..db import obtener_conexion
from ..esquemas import Alerta, AlertaCambio, EstadoAlerta
from ..seguridad import usuario_actual

router = APIRouter(prefix="/alertas", tags=["Alertas"])

_SELECT = """
    SELECT a.alerta_id, t.fecha, p.sku, p.descripcion, p.categoria_nombre AS categoria,
           a.indice_riesgo, a.unidades_riesgo, a.estado, u.nombre AS atendida_por, a.actualizada_en
    FROM app.alerta a
    JOIN dw.dim_producto p USING (producto_key)
    JOIN dw.dim_tiempo t USING (fecha_key)
    LEFT JOIN app.usuario u ON u.usuario_id = a.usuario_id
"""


@router.get("", response_model=list[Alerta], summary="Alertas del último cálculo")
def listar(estado: EstadoAlerta | None = Query(None, description="Por defecto, todas"),
           solo_ultimo_calculo: bool = Query(True, description="Solo las alertas de la fecha más reciente"),
           conn: psycopg.Connection = Depends(obtener_conexion),
           _usuario: dict = Depends(usuario_actual)):
    return conn.execute(_SELECT + """
        WHERE (%(estado)s::text IS NULL OR a.estado = %(estado)s::text)
          AND (NOT %(ultimo)s OR a.fecha_key = (SELECT max(fecha_key) FROM app.alerta))
        ORDER BY a.fecha_key DESC, a.indice_riesgo DESC""",
        {"estado": estado, "ultimo": solo_ultimo_calculo}).fetchall()


@router.patch("/{alerta_id}", response_model=Alerta, summary="Marcar una alerta como revisada o atendida")
def cambiar_estado(alerta_id: int, cambio: AlertaCambio,
                   conn: psycopg.Connection = Depends(obtener_conexion),
                   usuario: dict = Depends(usuario_actual)):
    actualizada = conn.execute("""
        UPDATE app.alerta SET estado = %s, usuario_id = %s, actualizada_en = now()
        WHERE alerta_id = %s RETURNING alerta_id""",
        (cambio.estado, usuario["usuario_id"], alerta_id)).fetchone()
    if actualizada is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe la alerta")
    return conn.execute(_SELECT + " WHERE a.alerta_id = %s", (alerta_id,)).fetchone()
