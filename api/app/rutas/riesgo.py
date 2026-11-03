"""Listado priorizado de productos en riesgo (RF-29)."""
from __future__ import annotations

import psycopg
from fastapi import APIRouter, Depends, Query

from ..config import config
from ..db import obtener_conexion
from ..esquemas import ListadoRiesgo, Nivel, ResumenNiveles
from ..seguridad import usuario_actual

router = APIRouter(prefix="/riesgo", tags=["Riesgo"], dependencies=[Depends(usuario_actual)])


@router.get("", response_model=ListadoRiesgo, summary="Listado priorizado del último cálculo")
def listado(nivel: list[Nivel] | None = Query(None, description="Filtrar por nivel (se puede repetir)"),
            categoria: str | None = Query(None, description="Código de categoría, p. ej. lacteos"),
            limite: int = Query(200, ge=1, le=1000),
            conn: psycopg.Connection = Depends(obtener_conexion)):
    """Productos del último cálculo ordenados de mayor a menor índice de riesgo,
    con su nivel y los días hasta el retiro. Incluye el conteo por nivel."""
    cab = conn.execute("""
        SELECT max(fecha_key) AS fk FROM dw.indicadores_riesgo""").fetchone()
    if cab["fk"] is None:
        return ListadoRiesgo(fecha_calculo=None, actualizado_en=None, total=0,
                             resumen=ResumenNiveles(), productos=[])
    fk = cab["fk"]
    meta = conn.execute("""
        SELECT t.fecha, max(i.calculado_en) AS actualizado_en
        FROM dw.indicadores_riesgo i JOIN dw.dim_tiempo t USING (fecha_key)
        WHERE i.fecha_key = %s GROUP BY t.fecha""", (fk,)).fetchone()
    conteo = {r["nivel"]: r["n"] for r in conn.execute(
        "SELECT nivel, count(*) AS n FROM dw.indicadores_riesgo WHERE fecha_key = %s GROUP BY nivel", (fk,))}

    filas = conn.execute("""
        SELECT p.sku, p.descripcion, p.categoria, p.unidad_medida, i.stock, i.fecha_vencimiento,
               i.dhr, i.ur, i.ir, i.nivel
        FROM dw.indicadores_riesgo i
        JOIN dw.v_producto p USING (producto_key)
        WHERE i.fecha_key = %(fk)s
          AND (%(niveles)s::text[] IS NULL OR i.nivel = ANY(%(niveles)s::text[]))
          AND (%(cat)s::text IS NULL OR p.categoria_codigo = %(cat)s::text)
        ORDER BY i.ir DESC, i.dhr ASC NULLS LAST, i.ur DESC
        LIMIT %(lim)s""",
        {"fk": fk, "niveles": nivel, "cat": categoria, "lim": limite}).fetchall()

    return ListadoRiesgo(
        fecha_calculo=meta["fecha"],
        actualizado_en=meta["actualizado_en"].astimezone(config.zona_horaria),
        total=len(filas),
        resumen=ResumenNiveles(**conteo),
        productos=filas,
    )
