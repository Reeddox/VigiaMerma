"""Listado priorizado de productos en riesgo (RF-29), filtrado por área para el rol operativo (RF-38)."""
from __future__ import annotations

import psycopg
from fastapi import APIRouter, Depends, Query

from ..config import config
from ..db import obtener_conexion
from ..esquemas import ListadoRiesgo, Nivel, ResumenNiveles
from ..seguridad import areas_visibles, usuario_actual

router = APIRouter(prefix="/riesgo", tags=["Riesgo"], dependencies=[Depends(usuario_actual)])


@router.get("", response_model=ListadoRiesgo, summary="Listado priorizado del último cálculo")
def listado(nivel: list[Nivel] | None = Query(None, description="Filtrar por nivel (se puede repetir)"),
            categoria: str | None = Query(None, description="Código de categoría, p. ej. lacteos"),
            limite: int = Query(200, ge=1, le=1000),
            conn: psycopg.Connection = Depends(obtener_conexion),
            usuario: dict = Depends(usuario_actual)):
    """Productos del último cálculo ordenados de mayor a menor índice de riesgo,
    con su nivel y los días hasta el retiro. Incluye el conteo por nivel.

    El rol operativo recibe solo los productos de sus áreas, y el conteo por nivel
    usa ese mismo filtro; sin áreas asignadas, la lista viene vacía (RF-38).

    Los productos sin historial no tienen índice: no están en la lista, pero el resumen
    trae cuántos son (sin_historial), con el mismo filtro por área."""
    areas = areas_visibles(usuario)
    cab = conn.execute("""
        SELECT max(fecha_key) AS fk FROM dw.hechos_riesgo""").fetchone()
    if cab["fk"] is None:
        return ListadoRiesgo(fecha_calculo=None, actualizado_en=None, total=0,
                             resumen=ResumenNiveles(), productos=[])
    fk = cab["fk"]
    meta = conn.execute("""
        SELECT t.fecha, max(r.fecha_calculo) AS actualizado_en
        FROM dw.hechos_riesgo r JOIN dw.dim_tiempo t USING (fecha_key)
        WHERE r.fecha_key = %s GROUP BY t.fecha""", (fk,)).fetchone()
    conteo = {r["nivel"]: r["n"] for r in conn.execute("""
        SELECT nivel, count(*) AS n FROM dw.v_riesgo
        WHERE fecha_key = %(fk)s AND (%(areas)s::text[] IS NULL OR categoria_codigo = ANY(%(areas)s::text[]))
        GROUP BY nivel""", {"fk": fk, "areas": areas})}
    conteo["sin_historial"] = conn.execute("""
        SELECT count(*) AS n FROM dw.hechos_riesgo r JOIN dw.dim_producto p USING (producto_key)
        WHERE r.fecha_key = %(fk)s AND r.estado_calculo = 'sin_historial'
          AND (%(areas)s::text[] IS NULL OR p.categoria_codigo = ANY(%(areas)s::text[]))""",
        {"fk": fk, "areas": areas}).fetchone()["n"]

    filas = conn.execute("""
        SELECT sku, descripcion, categoria, unidad_medida, stock, lotes, fecha_vencimiento, dhr, ur, ir, nivel,
               estado_calculo, dias_historial
        FROM dw.v_riesgo
        WHERE fecha_key = %(fk)s
          AND (%(niveles)s::text[] IS NULL OR nivel = ANY(%(niveles)s::text[]))
          AND (%(cat)s::text IS NULL OR categoria_codigo = %(cat)s::text)
          AND (%(areas)s::text[] IS NULL OR categoria_codigo = ANY(%(areas)s::text[]))
        ORDER BY ir DESC, dhr ASC NULLS LAST, ur DESC
        LIMIT %(lim)s""",
        {"fk": fk, "niveles": nivel, "cat": categoria, "areas": areas, "lim": limite}).fetchall()

    return ListadoRiesgo(
        fecha_calculo=meta["fecha"],
        actualizado_en=meta["actualizado_en"].astimezone(config.zona_horaria),
        total=len(filas),
        resumen=ResumenNiveles(**conteo),
        productos=filas,
    )
