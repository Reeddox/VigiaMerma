"""Alertas: automáticas de riesgo alto (RF-36) y enviadas por la jefatura (RF-39).

El rol operativo ve y atiende solo las alertas de sus áreas (RF-38). Cada instrucción de la
jefatura se avisa con una notificación push al tema del área del producto (RF-40).
"""
from __future__ import annotations

import psycopg
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query, status

from .. import notificaciones
from ..db import obtener_conexion
from ..esquemas import Alerta, AlertaCambio, AlertaNueva, EstadoAlerta
from ..seguridad import areas_visibles, requiere_rol, usuario_actual

router = APIRouter(prefix="/alertas", tags=["Alertas"])

_SELECT = """
    SELECT a.alerta_id, t.fecha, p.sku, p.descripcion, p.categoria_nombre AS categoria,
           p.categoria_codigo AS area, p.unidad_medida,
           a.indice_riesgo, a.unidades_riesgo, a.estado, a.origen,
           a.instruccion, a.comentario, a.lote, e.nombre AS enviada_por, a.enviada_en,
           u.nombre AS atendida_por, a.accion, a.unidades_accion, a.comentario_atencion, a.actualizada_en
    FROM app.alerta a
    JOIN dw.dim_producto p USING (producto_key)
    JOIN dw.dim_tiempo t USING (fecha_key)
    LEFT JOIN app.usuario u ON u.usuario_id = a.usuario_id
    LEFT JOIN app.usuario e ON e.usuario_id = a.enviada_por
"""


@router.get("", response_model=list[Alerta], summary="Alertas del último cálculo y las instrucciones abiertas")
def listar(estado: EstadoAlerta | None = Query(None, description="Por defecto, todas"),
           area: str | None = Query(None, description="Código del área, p. ej. lacteos"),
           solo_ultimo_calculo: bool = Query(
               True, description="Solo las del último cálculo, más las que tienen una instrucción de la "
                                 "jefatura sin atender aunque sean de días anteriores. Con false, todas"),
           conn: psycopg.Connection = Depends(obtener_conexion),
           usuario: dict = Depends(usuario_actual)):
    """El rol operativo recibe solo las alertas de sus áreas; la jefatura y el administrador, todas."""
    return conn.execute(_SELECT + """
        WHERE (%(estado)s::text IS NULL OR a.estado = %(estado)s::text)
          AND (%(areas)s::text[] IS NULL OR p.categoria_codigo = ANY(%(areas)s::text[]))
          AND (%(area)s::text IS NULL OR p.categoria_codigo = %(area)s::text)
          AND (NOT %(ultimo)s
               OR a.fecha_key = (SELECT max(fecha_key) FROM dw.hechos_riesgo)
               OR (a.instruccion IS NOT NULL AND a.estado <> 'atendida'))
        ORDER BY a.fecha_key DESC, a.indice_riesgo DESC, a.alerta_id""",
        {"estado": estado, "areas": areas_visibles(usuario), "area": area,
         "ultimo": solo_ultimo_calculo}).fetchall()


@router.post("", response_model=Alerta, summary="Enviar una alerta con una instrucción (jefatura)")
def enviar(datos: AlertaNueva, tareas: BackgroundTasks,
           conn: psycopg.Connection = Depends(obtener_conexion),
           usuario: dict = Depends(requiere_rol("jefatura", "administrador"))):
    """Si el producto ya tiene una alerta sin atender, la instrucción se agrega a esa alerta
    y vuelve a quedar pendiente; si no, se crea una alerta nueva (RF-39).

    Después de responder, avisa al personal del área con una notificación push (RF-40); si el
    envío falla o Firebase no está configurado, la alerta queda creada igual.

    Errores: 404 si el producto no existe o no tiene cálculo de riesgo; 422 si el lote no existe."""
    sku = datos.sku.upper()
    producto = conn.execute("SELECT producto_key FROM dw.dim_producto WHERE sku = %s", (sku,)).fetchone()
    if producto is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe el producto")
    lote = datos.lote.upper() if datos.lote else None
    try:
        alerta_id = conn.execute("SELECT app.enviar_alerta(%s, %s, %s, %s, %s) AS alerta_id",
                                 (producto["producto_key"], datos.instruccion, usuario["usuario_id"],
                                  datos.comentario or None, lote)).fetchone()["alerta_id"]
    except psycopg.errors.InsufficientPrivilege:
        conn.rollback()
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Su rol no tiene permiso para esta acción") from None
    except psycopg.errors.ForeignKeyViolation:
        conn.rollback()
        raise HTTPException(422, f"No existe el lote {lote} para este producto") from None
    except psycopg.errors.NoDataFound:
        conn.rollback()
        raise HTTPException(status.HTTP_404_NOT_FOUND, "El producto no tiene índice de riesgo calculado") from None
    alerta = conn.execute(_SELECT + " WHERE a.alerta_id = %s", (alerta_id,)).fetchone()
    tareas.add_task(notificar_instruccion, alerta)
    return alerta


def notificar_instruccion(alerta: dict) -> None:
    """Notificación de una instrucción, p. ej. «Nueva instrucción: Retirar» / «Yogur control · Lácteos».

    Solo lleva el producto y el área: sin usuarios, comentarios ni cantidades."""
    notificaciones.enviar_a_area(
        alerta["area"],
        f"Nueva instrucción: {alerta['instruccion'].capitalize()}",
        f"{alerta['descripcion']} · {alerta['categoria']}",
        {"tipo": "instruccion", "alerta_id": str(alerta["alerta_id"])},
    )


@router.patch("/{alerta_id}", response_model=Alerta, summary="Marcar una alerta como revisada o atendida")
def cambiar_estado(alerta_id: int, cambio: AlertaCambio,
                   conn: psycopg.Connection = Depends(obtener_conexion),
                   usuario: dict = Depends(usuario_actual)):
    """Para marcarla como atendida hay que indicar la acción realizada, y opcionalmente las
    unidades y un comentario (RF-39). Al marcarla como revisada, esos datos quedan vacíos.
    El rol operativo solo puede cambiar alertas de sus áreas (RF-38)."""
    fila = conn.execute("""
        SELECT p.categoria_codigo FROM app.alerta a JOIN dw.dim_producto p USING (producto_key)
        WHERE a.alerta_id = %s FOR UPDATE OF a""", (alerta_id,)).fetchone()
    if fila is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe la alerta")
    areas = areas_visibles(usuario)
    if areas is not None and fila["categoria_codigo"] not in areas:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "La alerta no es de sus áreas")

    accion = unidades = comentario = None
    if cambio.estado == "atendida":
        if cambio.accion is None:
            raise HTTPException(422, "Indique la acción realizada")
        if cambio.accion == "sin_accion" and cambio.unidades:
            raise HTTPException(422, "Si no se realizó ninguna acción, las unidades deben ser 0")
        accion, unidades, comentario = cambio.accion, cambio.unidades, cambio.comentario or None

    conn.execute("""
        UPDATE app.alerta SET estado = %s, usuario_id = %s, accion = %s, unidades_accion = %s,
                              comentario_atencion = %s, actualizada_en = now()
        WHERE alerta_id = %s""",
        (cambio.estado, usuario["usuario_id"], accion, unidades, comentario, alerta_id))
    return conn.execute(_SELECT + " WHERE a.alerta_id = %s", (alerta_id,)).fetchone()
