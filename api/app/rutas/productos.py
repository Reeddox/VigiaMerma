"""Consulta de productos, detalle con indicadores e historial (RF-02 a RF-05, RF-27, RF-34)."""
from __future__ import annotations

from datetime import date, timedelta

import psycopg
from fastapi import APIRouter, Depends, HTTPException, Query, status

from ..db import obtener_conexion
from ..esquemas import DetalleProducto, HistorialProducto, ProductoBusqueda
from ..seguridad import usuario_actual

router = APIRouter(prefix="/productos", tags=["Productos"], dependencies=[Depends(usuario_actual)])

_ULTIMO = "(SELECT max(fecha_key) FROM dw.indicadores_riesgo)"


@router.get("", response_model=list[ProductoBusqueda], summary="Buscar productos por SKU o nombre")
def buscar(q: str | None = Query(None, min_length=1, max_length=60, description="SKU o parte del nombre"),
           categoria: str | None = None,
           limite: int = Query(50, ge=1, le=500),
           conn: psycopg.Connection = Depends(obtener_conexion)):
    patron = f"%{q.strip()}%" if q else None
    return conn.execute(f"""
        SELECT p.sku, p.descripcion, p.categoria, p.marca, p.unidad_medida, i.stock, i.nivel
        FROM dw.v_producto p
        LEFT JOIN dw.indicadores_riesgo i ON i.producto_key = p.producto_key AND i.fecha_key = {_ULTIMO}
        WHERE p.activo
          AND (%(patron)s::text IS NULL OR p.sku ILIKE %(patron)s OR
               dw.sin_tildes(p.descripcion) LIKE dw.sin_tildes(%(patron)s))
          AND (%(cat)s::text IS NULL OR p.categoria_codigo = %(cat)s::text)
        ORDER BY (p.sku = %(exacto)s) DESC, p.descripcion
        LIMIT %(lim)s""",
        {"patron": patron, "exacto": (q or "").strip(), "cat": categoria, "lim": limite}).fetchall()


def _producto_o_404(conn, sku: str) -> dict:
    fila = conn.execute("SELECT * FROM dw.v_producto WHERE sku = %s", (sku.strip().upper(),)).fetchone()
    if fila is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, f"No existe el producto {sku}")
    return fila


@router.get("/{sku}", response_model=DetalleProducto, summary="Detalle del producto y su índice")
def detalle(sku: str, conn: psycopg.Connection = Depends(obtener_conexion)):
    p = _producto_o_404(conn, sku)
    ind = conn.execute(f"""
        SELECT t.fecha AS fecha_calculo, i.stock, i.fecha_vencimiento, i.dias_hasta_vencimiento, i.dhr,
               i.vpd, i.dc, i.ur, i.ir, i.nivel
        FROM dw.indicadores_riesgo i JOIN dw.dim_tiempo t USING (fecha_key)
        WHERE i.producto_key = %s AND i.fecha_key = {_ULTIMO}""", (p["producto_key"],)).fetchone() or {}
    merma = conn.execute("""
        SELECT coalesce(sum(m.cantidad), 0) AS cantidad, coalesce(sum(m.costo_total), 0) AS costo
        FROM dw.hechos_merma m JOIN dw.dim_tiempo t USING (fecha_key)
        WHERE m.producto_key = %s AND t.fecha > %s""",
        (p["producto_key"], (ind.get("fecha_calculo") or date.today()) - timedelta(days=30))).fetchone()

    venc = ind.get("fecha_vencimiento")
    return DetalleProducto(
        **{k: p[k] for k in ("sku", "descripcion", "categoria", "marca", "unidad_medida", "costo_unitario",
                             "dias_anticipacion", "dias_vpd", "umbral_medio", "umbral_alto")},
        fecha_calculo=ind.get("fecha_calculo"), stock=ind.get("stock"), fecha_vencimiento=venc,
        dias_hasta_vencimiento=ind.get("dias_hasta_vencimiento"),
        fecha_retiro=venc - timedelta(days=p["dias_anticipacion"]) if venc else None,
        dhr=ind.get("dhr"), vpd=ind.get("vpd"), dc=ind.get("dc"), ur=ind.get("ur"), ir=ind.get("ir"),
        nivel=ind.get("nivel"),
        merma_30_dias=merma["cantidad"], merma_30_dias_costo=merma["costo"],
    )


@router.get("/{sku}/historial", response_model=HistorialProducto, summary="Stock, ventas y merma por día")
def historial(sku: str,
              desde: date | None = Query(None, description="Por defecto, 30 días antes de 'hasta'"),
              hasta: date | None = Query(None, description="Por defecto, el último día con stock cargado"),
              conn: psycopg.Connection = Depends(obtener_conexion)):
    p = _producto_o_404(conn, sku)
    if hasta is None:
        hasta = conn.execute("""
            SELECT max(t.fecha) AS f FROM dw.hechos_inventario i JOIN dw.dim_tiempo t USING (fecha_key)
            WHERE i.producto_key = %s""", (p["producto_key"],)).fetchone()["f"] or date.today()
    desde = desde or hasta - timedelta(days=29)
    if desde > hasta:
        raise HTTPException(422, "'desde' debe ser anterior a 'hasta'")
    if (hasta - desde).days > 366:
        raise HTTPException(422, "El período máximo es de un año")
    dias = conn.execute("""
        SELECT t.fecha, inv.stock,
               coalesce(v.unidades, 0) AS ventas,
               coalesce((SELECT sum(m.cantidad) FROM dw.hechos_merma m
                         WHERE m.producto_key = %(pk)s AND m.fecha_key = t.fecha_key), 0) AS merma
        FROM dw.dim_tiempo t
        LEFT JOIN dw.hechos_inventario inv ON inv.fecha_key = t.fecha_key AND inv.producto_key = %(pk)s
        LEFT JOIN dw.hechos_ventas v ON v.fecha_key = t.fecha_key AND v.producto_key = %(pk)s
        WHERE t.fecha BETWEEN %(desde)s AND %(hasta)s
        ORDER BY t.fecha""", {"pk": p["producto_key"], "desde": desde, "hasta": hasta}).fetchall()
    return HistorialProducto(sku=p["sku"], desde=desde, hasta=hasta, dias=dias)
