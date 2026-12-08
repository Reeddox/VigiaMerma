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
    "productos": "sku text, descripcion text, categoria text, marca text, unidad_medida text, costo_unitario numeric, "
                 "ean text, dias_anticipacion int, tipo_retiro text, origen_dias text, origen text",
    "stock": "fecha date, sku text, lote text, stock numeric, fecha_vencimiento date",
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
    # Los días propios del producto (si vienen) mandan sobre los de su categoría (RF-20)
    "productos": """
        INSERT INTO dw.dim_producto (sku, descripcion, marca, unidad_medida, costo_unitario,
                                     categoria_codigo, categoria_nombre, dias_anticipacion,
                                     ean, dias_anticipacion_producto, tipo_retiro, origen_dias, origen)
        SELECT t.sku, t.descripcion, t.marca, t.unidad_medida, round(t.costo_unitario)::integer,
               c.codigo, c.nombre, coalesce(t.dias_anticipacion, c.dias_anticipacion),
               t.ean, t.dias_anticipacion, t.tipo_retiro, t.origen_dias, t.origen
        FROM tmp_carga t JOIN app.categoria c ON c.codigo = t.categoria
        ON CONFLICT (sku) DO UPDATE SET
            descripcion = EXCLUDED.descripcion, marca = EXCLUDED.marca, unidad_medida = EXCLUDED.unidad_medida,
            costo_unitario = EXCLUDED.costo_unitario, categoria_codigo = EXCLUDED.categoria_codigo,
            categoria_nombre = EXCLUDED.categoria_nombre, dias_anticipacion = EXCLUDED.dias_anticipacion,
            ean = EXCLUDED.ean, dias_anticipacion_producto = EXCLUDED.dias_anticipacion_producto,
            tipo_retiro = EXCLUDED.tipo_retiro, origen_dias = EXCLUDED.origen_dias, origen = EXCLUDED.origen,
            fecha_actualizacion = now()
        WHERE (dw.dim_producto.descripcion, dw.dim_producto.marca, dw.dim_producto.unidad_medida,
               dw.dim_producto.costo_unitario, dw.dim_producto.categoria_codigo,
               dw.dim_producto.categoria_nombre, dw.dim_producto.dias_anticipacion,
               dw.dim_producto.ean, dw.dim_producto.dias_anticipacion_producto, dw.dim_producto.tipo_retiro,
               dw.dim_producto.origen_dias, dw.dim_producto.origen)
              IS DISTINCT FROM
              (EXCLUDED.descripcion, EXCLUDED.marca, EXCLUDED.unidad_medida, EXCLUDED.costo_unitario,
               EXCLUDED.categoria_codigo, EXCLUDED.categoria_nombre, EXCLUDED.dias_anticipacion,
               EXCLUDED.ean, EXCLUDED.dias_anticipacion_producto, EXCLUDED.tipo_retiro,
               EXCLUDED.origen_dias, EXCLUDED.origen)""",
    "stock": """
        INSERT INTO dw.hechos_inventario (fecha_key, producto_key, lote, fecha_vencimiento_key, stock, ejecucion_id)
        SELECT to_char(t.fecha, 'YYYYMMDD')::int, p.producto_key, t.lote,
               to_char(t.fecha_vencimiento, 'YYYYMMDD')::int, t.stock, %(ejecucion)s
        FROM tmp_carga t JOIN dw.dim_producto p ON p.sku = t.sku
        ON CONFLICT (fecha_key, producto_key, lote) DO NOTHING""",
    "ventas": """
        INSERT INTO dw.hechos_ventas (fecha_key, producto_key, unidades, ejecucion_id)
        SELECT to_char(t.fecha, 'YYYYMMDD')::int, p.producto_key, t.unidades, %(ejecucion)s
        FROM tmp_carga t JOIN dw.dim_producto p ON p.sku = t.sku
        ON CONFLICT (producto_key, fecha_key) DO NOTHING""",
    "merma": """
        INSERT INTO dw.hechos_merma (folio, fecha_key, producto_key, motivo_key, cantidad, costo_total, ejecucion_id)
        SELECT t.folio, to_char(t.fecha, 'YYYYMMDD')::int, p.producto_key, m.motivo_key, t.cantidad,
               round(t.cantidad * p.costo_unitario)::bigint, %(ejecucion)s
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
    for col in ("fecha", "fecha_vencimiento"):  # ambas fechas deben existir en dim_tiempo (dos roles)
        if col in validos.columns:
            fechas = [f for f in validos[col] if f is not None and not pd.isna(f)]
            if fechas:
                conn.execute("SELECT dw.asegurar_dim_tiempo(%s, %s)", (min(fechas), max(fechas)))
    conn.execute("DROP TABLE IF EXISTS tmp_carga")
    conn.execute(f"CREATE TEMP TABLE tmp_carga ({_TEMPORALES[tipo]}) ON COMMIT DROP")
    with conn.cursor() as cur:
        with cur.copy(f"COPY tmp_carga ({', '.join(columnas)}) FROM STDIN") as cp:
            for fila in validos[columnas].itertuples(index=False):
                cp.write_row([_limpio(v) for v in fila])
        cur.execute(_INSERCION[tipo], {"ejecucion": ejecucion_id})
        insertados = cur.rowcount
    if tipo == "calendario_retiro":
        # categorías nuevas reciben los umbrales por defecto
        conn.execute("INSERT INTO app.umbral_riesgo (categoria_id) SELECT categoria_id FROM app.categoria "
                     "ON CONFLICT (categoria_id) DO NOTHING")
        # el criterio de retiro se replica en la dimensión producto (SCD tipo 1), salvo en los
        # productos con días propios: esos no cambian con el calendario de su área (RF-20)
        conn.execute("""
            UPDATE dw.dim_producto p
            SET dias_anticipacion = coalesce(p.dias_anticipacion_producto, c.dias_anticipacion),
                categoria_nombre = c.nombre, fecha_actualizacion = now()
            FROM app.categoria c
            WHERE c.codigo = p.categoria_codigo
              AND (p.dias_anticipacion, p.categoria_nombre)
                  IS DISTINCT FROM (coalesce(p.dias_anticipacion_producto, c.dias_anticipacion), c.nombre)""")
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
        SELECT i.producto_key, i.lote, i.stock, tv.fecha AS fecha_vencimiento,
               p.dias_anticipacion, p.dias_vpd, p.umbral_medio, p.umbral_alto
        FROM dw.hechos_inventario i
        JOIN dw.v_producto p ON p.producto_key = i.producto_key AND p.activo
        LEFT JOIN dw.dim_tiempo tv ON tv.fecha_key = i.fecha_vencimiento_key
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

    # Días de la ventana en que cada producto tiene registro de inventario (RF-21)
    dias_inventario = pd.DataFrame(conn.execute("""
        SELECT DISTINCT i.producto_key, t.fecha
        FROM dw.hechos_inventario i JOIN dw.dim_tiempo t USING (fecha_key)
        WHERE t.fecha >= %s AND t.fecha < %s""",
        (fecha_calculo - timedelta(days=max_n), fecha_calculo)).fetchall(),
        columns=["producto_key", "fecha"])

    calculo = indice.calcular_indicadores(inventario, ventas, fecha_calculo, dias_inventario)
    resultado, lotes = calculo.productos, calculo.lotes
    fk = _fecha_key(fecha_calculo)
    for df in (resultado, lotes):
        df["fecha_vencimiento_key"] = df["fecha_vencimiento"].map(
            lambda f: None if f is None or pd.isna(f) else _fecha_key(f))
    columnas = ["producto_key", "fecha_vencimiento_key", "stock", "lotes", "dias_anticipacion", "dias_vpd", "vpd",
                "dias_hasta_vencimiento", "dhr", "dc", "ur", "ir", "nivel", "umbral_medio", "umbral_alto",
                "estado_calculo", "dias_historial"]
    columnas_lote = ["producto_key", "lote", "fecha_vencimiento_key", "stock", "dhr", "unidades_vendibles", "ur"]

    conn.execute("SELECT dw.asegurar_dim_tiempo(%s, %s)", (fecha_calculo, fecha_calculo))
    conn.execute("DELETE FROM dw.hechos_riesgo_lote WHERE fecha_key = %s", (fk,))
    conn.execute("DELETE FROM dw.hechos_riesgo WHERE fecha_key = %s", (fk,))
    with conn.cursor() as cur:
        for tabla, cols, datos in (("hechos_riesgo", columnas, resultado),
                                   ("hechos_riesgo_lote", columnas_lote, lotes)):
            with cur.copy(f"COPY dw.{tabla} (fecha_key, ejecucion_id, {', '.join(cols)}) FROM STDIN") as cp:
                for f in datos[cols].itertuples(index=False):
                    cp.write_row([fk, ejecucion_id, *[_limpio(v) for v in f]])

    # Alertas automáticas de riesgo alto (RF-36): se crean o actualizan. No se crea una si
    # el producto ya tiene una instrucción de la jefatura sin atender (RF-39), salvo que
    # sea la propia automática de hoy: esa es la fila del ON CONFLICT y se actualiza.
    conn.execute("""
        INSERT INTO app.alerta (producto_key, fecha_key, indice_riesgo, unidades_riesgo)
        SELECT r.producto_key, r.fecha_key, r.ir, r.ur FROM dw.hechos_riesgo r
        WHERE r.fecha_key = %(fk)s AND r.nivel = 'alto'
          AND NOT EXISTS (SELECT 1 FROM app.alerta x
                          WHERE x.producto_key = r.producto_key AND x.fecha_key <= %(fk)s
                            AND x.instruccion IS NOT NULL AND x.estado <> 'atendida'
                            AND (x.origen = 'jefatura' OR x.fecha_key < %(fk)s))
        ON CONFLICT (producto_key, fecha_key) WHERE origen = 'automatica' DO UPDATE
            SET indice_riesgo = EXCLUDED.indice_riesgo, unidades_riesgo = EXCLUDED.unidades_riesgo,
                actualizada_en = now()""", {"fk": fk})
    # Las automáticas pendientes que ya no son de riesgo alto (p. ej. tras cambiar un
    # umbral) se eliminan. Nunca se borra una alerta con instrucción de la jefatura.
    conn.execute("""
        DELETE FROM app.alerta a WHERE a.fecha_key = %(fk)s AND a.estado = 'pendiente'
        AND a.origen = 'automatica' AND a.instruccion IS NULL
        AND NOT EXISTS (SELECT 1 FROM dw.hechos_riesgo i
                        WHERE i.fecha_key = a.fecha_key AND i.producto_key = a.producto_key AND i.nivel = 'alto')""",
                 {"fk": fk})
    alertas = int((resultado["nivel"] == "alto").sum())  # sin historial: nivel vacío, sin alerta (RF-36)
    return fecha_calculo, len(resultado), alertas


def alertas_nuevas_por_area(conn, fecha_calculo: date | None) -> list[tuple[str, str, int]]:
    """Alertas automáticas creadas por esta transacción, por área: [(código, nombre, cantidad)].

    Se llama antes del commit de calcular_indice: las alertas recién insertadas tienen
    creada_en = now() (la hora de inicio de la transacción), mientras que las que solo se
    actualizaron conservan la de su creación. Así, repetir la carga del mismo día no las
    vuelve a contar (RF-40)."""
    if fecha_calculo is None:
        return []
    return [tuple(f) for f in conn.execute("""
        SELECT c.codigo, c.nombre, count(*)::int
        FROM app.alerta a
        JOIN dw.dim_producto p USING (producto_key)
        JOIN app.categoria c ON c.codigo = p.categoria_codigo
        WHERE a.origen = 'automatica' AND a.fecha_key = %s AND a.creada_en = now()
        GROUP BY c.codigo, c.nombre ORDER BY c.codigo""", (_fecha_key(fecha_calculo),)).fetchall()]
