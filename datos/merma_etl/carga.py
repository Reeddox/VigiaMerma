"""Operaciones contra PostgreSQL: staging, carga al DW, bitácora, índice y alertas."""
from __future__ import annotations

import json
from datetime import date, timedelta

import pandas as pd
import psycopg

from . import indice
from .validacion import ESPECIFICACION, Contexto


def _fecha_key(f: date) -> int:
    return int(f.strftime("%Y%m%d"))


def _limpio(valor):
    """Convierte NaN/NaT de pandas a None para PostgreSQL."""
    if valor is None:
        return None
    try:
        if pd.isna(valor):
            return None
    except (TypeError, ValueError):
        pass
    return valor.item() if hasattr(valor, "item") else valor  # numpy -> tipo nativo


# ---------------------------------------------------------------- contexto

def obtener_contexto(conn: psycopg.Connection, hoy: date) -> Contexto:
    with conn.cursor() as cur:
        skus = {r[0] for r in cur.execute("SELECT sku FROM dw.dim_producto WHERE activo")}
        categorias = {r[0] for r in cur.execute("SELECT codigo FROM app.categoria WHERE activo")}
        motivos = {r[0] for r in cur.execute("SELECT codigo FROM dw.dim_motivo")}
    return Contexto(hoy=hoy, skus=skus, categorias=categorias, motivos=motivos)


# ---------------------------------------------------------------- bitácora

def iniciar_ejecucion(conn, origen: str) -> int:
    ejecucion_id = conn.execute(
        "INSERT INTO app.etl_ejecucion (origen) VALUES (%s) RETURNING ejecucion_id", (origen,)
    ).fetchone()[0]
    conn.commit()
    return ejecucion_id


def finalizar_ejecucion(conn, ejecucion_id: int, estado: str, contadores: dict, mensaje: str | None) -> None:
    columnas = ", ".join(f"{k} = %({k})s" for k in contadores)
    conn.execute(
        f"UPDATE app.etl_ejecucion SET fin = now(), estado = %(estado)s, mensaje = %(mensaje)s, {columnas} "
        "WHERE ejecucion_id = %(id)s",
        {**contadores, "estado": estado, "mensaje": mensaje, "id": ejecucion_id},
    )
    conn.commit()


def archivo_ya_procesado(conn, hash_sha256: str) -> bool:
    return conn.execute("SELECT 1 FROM app.etl_archivo WHERE hash_sha256 = %s", (hash_sha256,)).fetchone() is not None


def registrar_archivo(conn, ejecucion_id, nombre, tipo, hash_sha256, leidas, validas, rechazadas, insertadas):
    conn.execute(
        "INSERT INTO app.etl_archivo (ejecucion_id, nombre, tipo, hash_sha256, filas_leidas, filas_validas, "
        "filas_rechazadas, filas_insertadas) VALUES (%s, %s, %s, %s, %s, %s, %s, %s)",
        (ejecucion_id, nombre, tipo, hash_sha256, leidas, validas, rechazadas, insertadas),
    )


def registrar_rechazos(conn, ejecucion_id: int, archivo: str, tipo: str, rechazos: pd.DataFrame) -> None:
    if rechazos.empty:
        return
    with conn.cursor() as cur:
        cur.executemany(
            "INSERT INTO app.etl_rechazo (ejecucion_id, archivo, tipo, fila, motivo, datos) "
            "VALUES (%s, %s, %s, %s, %s, %s::jsonb)",
            [(ejecucion_id, archivo, tipo, _limpio(r.fila), r.motivo, json.dumps(r.datos, ensure_ascii=False))
             for r in rechazos.itertuples()],
        )


# ---------------------------------------------------------------- staging

def limpiar_staging(conn) -> None:
    """Las tablas de carga son temporales: solo guardan la última ejecución."""
    for tipo in ESPECIFICACION:
        conn.execute(f"TRUNCATE staging.{tipo}")
    conn.commit()


def copiar_a_staging(conn, tipo: str, crudo: pd.DataFrame, archivo: str, ejecucion_id: int) -> int:
    columnas = list(ESPECIFICACION[tipo]["campos"])
    datos = crudo.reindex(columns=["_fila", *columnas], fill_value="")
    with conn.cursor() as cur:
        with cur.copy(f"COPY staging.{tipo} (ejecucion_id, archivo, fila, {', '.join(columnas)}) FROM STDIN") as cp:
            for fila in datos.itertuples(index=False):
                cp.write_row((ejecucion_id, archivo, int(fila[0]), *fila[1:]))
    return len(datos)


# ---------------------------------------------------------------- carga al DW

_TEMPORALES = {
    "calendario_retiro": "categoria text, dias_anticipacion int",
    "productos": "sku text, descripcion text, categoria text, marca text, unidad_medida text, costo_unitario numeric",
    "stock": "fecha date, sku text, stock numeric, fecha_vencimiento date",
    "ventas": "fecha date, sku text, unidades numeric",
    "merma": "folio text, fecha date, sku text, cantidad numeric, motivo text",
}

_INSERCION = {
    "calendario_retiro": """
        INSERT INTO app.categoria (codigo, nombre, dias_anticipacion)
        SELECT categoria, initcap(replace(categoria, '_', ' ')), dias_anticipacion FROM tmp_carga
        ON CONFLICT (codigo) DO UPDATE
            SET dias_anticipacion = EXCLUDED.dias_anticipacion, actualizado_en = now()
            WHERE app.categoria.dias_anticipacion IS DISTINCT FROM EXCLUDED.dias_anticipacion""",
    "productos": """
        INSERT INTO dw.dim_producto (sku, descripcion, marca, unidad_medida, costo_unitario, categoria_id, categoria_nombre)
        SELECT t.sku, t.descripcion, t.marca, t.unidad_medida, t.costo_unitario, c.categoria_id, c.nombre
        FROM tmp_carga t JOIN app.categoria c ON c.codigo = t.categoria
        ON CONFLICT (sku) DO UPDATE SET
            descripcion = EXCLUDED.descripcion, marca = EXCLUDED.marca, unidad_medida = EXCLUDED.unidad_medida,
            costo_unitario = EXCLUDED.costo_unitario, categoria_id = EXCLUDED.categoria_id,
            categoria_nombre = EXCLUDED.categoria_nombre, actualizado_en = now()
        WHERE (dw.dim_producto.descripcion, dw.dim_producto.marca, dw.dim_producto.unidad_medida,
               dw.dim_producto.costo_unitario, dw.dim_producto.categoria_id)
              IS DISTINCT FROM
              (EXCLUDED.descripcion, EXCLUDED.marca, EXCLUDED.unidad_medida,
               EXCLUDED.costo_unitario, EXCLUDED.categoria_id)""",
    "stock": """
        INSERT INTO dw.hechos_inventario (fecha_key, producto_key, stock, fecha_vencimiento, ejecucion_id)
        SELECT to_char(t.fecha, 'YYYYMMDD')::int, p.producto_key, t.stock, t.fecha_vencimiento, %(ejecucion)s
        FROM tmp_carga t JOIN dw.dim_producto p ON p.sku = t.sku
        ON CONFLICT (producto_key, fecha_key) DO NOTHING""",
    "ventas": """
        INSERT INTO dw.hechos_ventas (fecha_key, producto_key, unidades, ejecucion_id)
        SELECT to_char(t.fecha, 'YYYYMMDD')::int, p.producto_key, t.unidades, %(ejecucion)s
        FROM tmp_carga t JOIN dw.dim_producto p ON p.sku = t.sku
        ON CONFLICT (producto_key, fecha_key) DO NOTHING""",
    "merma": """
        INSERT INTO dw.hechos_merma (folio, fecha_key, producto_key, motivo_key, cantidad, costo_total, ejecucion_id)
        SELECT t.folio, to_char(t.fecha, 'YYYYMMDD')::int, p.producto_key, m.motivo_key, t.cantidad,
               round(t.cantidad * p.costo_unitario, 2), %(ejecucion)s
        FROM tmp_carga t
        JOIN dw.dim_producto p ON p.sku = t.sku
        JOIN dw.dim_motivo m   ON m.codigo = t.motivo
        ON CONFLICT (folio) DO NOTHING""",
}


def cargar_validos(conn, tipo: str, validos: pd.DataFrame, ejecucion_id: int) -> int:
    """Carga los registros válidos y devuelve cuántos son nuevos (o cambiaron, en referencias)."""
    if validos.empty:
        return 0
    columnas = [c.split()[0] for c in _TEMPORALES[tipo].split(", ")]
    if "fecha" in validos.columns:
        conn.execute("SELECT dw.asegurar_dim_tiempo(%s, %s)", (min(validos["fecha"]), max(validos["fecha"])))
    conn.execute("DROP TABLE IF EXISTS tmp_carga")
    conn.execute(f"CREATE TEMP TABLE tmp_carga ({_TEMPORALES[tipo]}) ON COMMIT DROP")
    with conn.cursor() as cur:
        with cur.copy(f"COPY tmp_carga ({', '.join(columnas)}) FROM STDIN") as cp:
            for fila in validos[columnas].itertuples(index=False):
                cp.write_row([_limpio(v) for v in fila])
        cur.execute(_INSERCION[tipo], {"ejecucion": ejecucion_id})
        insertados = cur.rowcount
    if tipo == "calendario_retiro":  # categorías nuevas reciben los umbrales por defecto
        conn.execute("INSERT INTO app.umbral_riesgo (categoria_id) SELECT categoria_id FROM app.categoria "
                     "ON CONFLICT (categoria_id) DO NOTHING")
    return insertados


# ---------------------------------------------------------------- índice de riesgo

def calcular_indice(conn, ejecucion_id: int | None, fecha_calculo: date | None = None) -> tuple[date | None, int, int]:
    """Calcula y guarda los indicadores para la fecha de cálculo y genera alertas.

    Si no se indica fecha, se usa el día siguiente al último stock cargado.
    Devuelve (fecha_calculo, productos_evaluados, alertas_de_riesgo_alto).
    """
    fila = conn.execute(
        "SELECT max(t.fecha) FROM dw.hechos_inventario i JOIN dw.dim_tiempo t USING (fecha_key) "
        "WHERE %(f)s::date IS NULL OR t.fecha < %(f)s::date", {"f": fecha_calculo}
    ).fetchone()
    fecha_stock = fila[0]
    if fecha_stock is None:
        return fecha_calculo, 0, 0
    if fecha_calculo is None:
        fecha_calculo = fecha_stock + timedelta(days=1)

    inventario = pd.DataFrame(conn.execute("""
        SELECT i.producto_key, i.stock, i.fecha_vencimiento, c.dias_anticipacion, c.dias_vpd,
               coalesce(u.umbral_medio, 0.25) AS umbral_medio, coalesce(u.umbral_alto, 0.5) AS umbral_alto
        FROM dw.hechos_inventario i
        JOIN dw.dim_producto p ON p.producto_key = i.producto_key AND p.activo
        JOIN app.categoria c ON c.categoria_id = p.categoria_id
        LEFT JOIN app.umbral_riesgo u ON u.categoria_id = c.categoria_id
        WHERE i.fecha_key = %s""", (_fecha_key(fecha_stock),)).fetchall(),
        columns=indice.COLUMNAS_INVENTARIO)
    if inventario.empty:
        return fecha_calculo, 0, 0

    max_n = int(inventario["dias_vpd"].max())
    ventas = pd.DataFrame(conn.execute("""
        SELECT v.producto_key, t.fecha, v.unidades
        FROM dw.hechos_ventas v JOIN dw.dim_tiempo t USING (fecha_key)
        WHERE t.fecha >= %s AND t.fecha < %s""",
        (fecha_calculo - timedelta(days=max_n), fecha_calculo)).fetchall(),
        columns=["producto_key", "fecha", "unidades"])

    resultado = indice.calcular_indicadores(inventario, ventas, fecha_calculo)
    fk = _fecha_key(fecha_calculo)
    columnas = ["producto_key", "stock", "fecha_vencimiento", "dias_anticipacion", "dias_vpd", "vpd",
                "dias_hasta_vencimiento", "dhr", "dc", "ur", "ir", "nivel", "umbral_medio", "umbral_alto"]

    conn.execute("SELECT dw.asegurar_dim_tiempo(%s, %s)", (fecha_calculo, fecha_calculo))
    conn.execute("DELETE FROM dw.indicadores_riesgo WHERE fecha_key = %s", (fk,))
    with conn.cursor() as cur:
        with cur.copy(f"COPY dw.indicadores_riesgo (fecha_key, ejecucion_id, {', '.join(columnas)}) FROM STDIN") as cp:
            for f in resultado[columnas].itertuples(index=False):
                cp.write_row([fk, ejecucion_id, *[_limpio(v) for v in f]])

    # Alertas de riesgo alto (RF-36): se crean o actualizan; las pendientes que ya no
    # son de riesgo alto (p. ej. tras cambiar un umbral) se eliminan.
    conn.execute("""
        INSERT INTO app.alerta (producto_key, fecha_key, indice_riesgo, unidades_riesgo)
        SELECT producto_key, fecha_key, ir, ur FROM dw.indicadores_riesgo
        WHERE fecha_key = %(fk)s AND nivel = 'alto'
        ON CONFLICT (producto_key, fecha_key) DO UPDATE
            SET indice_riesgo = EXCLUDED.indice_riesgo, unidades_riesgo = EXCLUDED.unidades_riesgo,
                actualizada_en = now()""", {"fk": fk})
    conn.execute("""
        DELETE FROM app.alerta a WHERE a.fecha_key = %(fk)s AND a.estado = 'pendiente'
        AND NOT EXISTS (SELECT 1 FROM dw.indicadores_riesgo i
                        WHERE i.fecha_key = a.fecha_key AND i.producto_key = a.producto_key AND i.nivel = 'alto')""",
                 {"fk": fk})
    alertas = int((resultado["nivel"] == "alto").sum())
    return fecha_calculo, len(resultado), alertas
