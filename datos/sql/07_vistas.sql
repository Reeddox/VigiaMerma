-- =============================================================
-- 07 · Vistas de consulta (API y Power BI)
-- Unen el DW con la configuración vigente de la aplicación (app.categoria
-- y app.umbral_riesgo) por la llave de negocio categoria_codigo.
-- =============================================================

-- Producto con su categoría, criterio de retiro, n de la VPD y umbrales vigentes (RF-15)
CREATE OR REPLACE VIEW dw.v_producto AS
SELECT p.producto_key, p.sku, p.descripcion, p.marca, p.unidad_medida, p.costo_unitario,
       p.categoria_codigo, p.categoria_nombre AS categoria,
       coalesce(c.dias_anticipacion, p.dias_anticipacion) AS dias_anticipacion,
       coalesce(c.dias_vpd, 7) AS dias_vpd,
       coalesce(u.umbral_medio, 0.25) AS umbral_medio,
       coalesce(u.umbral_alto, 0.50) AS umbral_alto,
       p.activo
FROM dw.dim_producto p
LEFT JOIN app.categoria c     ON c.codigo = p.categoria_codigo
LEFT JOIN app.umbral_riesgo u ON u.categoria_id = c.categoria_id;

-- Indicadores de riesgo con fechas legibles (todas las fechas de cálculo)
CREATE OR REPLACE VIEW dw.v_riesgo AS
SELECT r.fecha_key, t.fecha AS fecha_calculo, r.producto_key,
       p.sku, p.descripcion, p.categoria_codigo, p.categoria_nombre AS categoria, p.unidad_medida,
       r.stock, r.lotes, tv.fecha AS fecha_vencimiento, r.dias_hasta_vencimiento, r.dias_anticipacion,
       r.dhr, r.vpd, r.dias_vpd, r.dc, r.ur, r.ir, r.nivel, r.umbral_medio, r.umbral_alto,
       r.fecha_calculo AS calculado_en
FROM dw.hechos_riesgo r
JOIN dw.dim_producto p     ON p.producto_key = r.producto_key
JOIN dw.dim_tiempo t       ON t.fecha_key = r.fecha_key
LEFT JOIN dw.dim_tiempo tv ON tv.fecha_key = r.fecha_vencimiento_key;

-- Último cálculo, ordenado de mayor a menor riesgo (RF-27, RF-29)
CREATE OR REPLACE VIEW dw.v_riesgo_actual AS
SELECT * FROM dw.v_riesgo
WHERE fecha_key = (SELECT max(fecha_key) FROM dw.hechos_riesgo)
ORDER BY ir DESC, dhr ASC NULLS LAST, ur DESC;

-- Detalle por lote del cálculo de riesgo (unidades a retirar de cada lote)
CREATE OR REPLACE VIEW dw.v_riesgo_lote AS
SELECT l.fecha_key, t.fecha AS fecha_calculo, l.producto_key, p.sku, l.lote,
       tv.fecha AS fecha_vencimiento, l.dhr, (tv.fecha - l.dhr - t.fecha) AS dias_anticipacion,
       l.stock, l.unidades_vendibles, l.ur
FROM dw.hechos_riesgo_lote l
JOIN dw.dim_producto p ON p.producto_key = l.producto_key
JOIN dw.dim_tiempo t   ON t.fecha_key = l.fecha_key
JOIN dw.dim_tiempo tv  ON tv.fecha_key = l.fecha_vencimiento_key;

-- Integración de hechos al grano común producto × día (drill-across).
-- Cada hecho se agrega por separado ANTES de unirlo, así ninguna medida se duplica
-- aunque el inventario tenga varios lotes por día o la merma varios folios.
CREATE OR REPLACE VIEW dw.v_producto_dia AS
WITH inventario AS (
    SELECT i.fecha_key, i.producto_key, sum(i.stock) AS stock,
           count(*) FILTER (WHERE i.stock > 0) AS lotes,
           min(i.fecha_vencimiento_key) FILTER (WHERE i.stock > 0) AS vencimiento_proximo_key
    FROM dw.hechos_inventario i GROUP BY i.fecha_key, i.producto_key
), ventas AS (
    SELECT fecha_key, producto_key, sum(unidades) AS unidades_vendidas
    FROM dw.hechos_ventas GROUP BY fecha_key, producto_key
), merma AS (
    SELECT fecha_key, producto_key, sum(cantidad) AS merma_cantidad, sum(costo_total) AS merma_costo,
           count(*) AS merma_registros
    FROM dw.hechos_merma GROUP BY fecha_key, producto_key
), claves AS (
    SELECT fecha_key, producto_key FROM inventario
    UNION SELECT fecha_key, producto_key FROM ventas
    UNION SELECT fecha_key, producto_key FROM merma
)
SELECT k.fecha_key, t.fecha, k.producto_key, p.sku, p.descripcion, p.categoria_codigo,
       p.categoria_nombre AS categoria,
       i.stock, coalesce(i.lotes, 0) AS lotes, tv.fecha AS vencimiento_proximo,
       coalesce(v.unidades_vendidas, 0) AS unidades_vendidas,
       coalesce(m.merma_cantidad, 0) AS merma_cantidad,
       coalesce(m.merma_costo, 0) AS merma_costo,
       coalesce(m.merma_registros, 0) AS merma_registros
FROM claves k
JOIN dw.dim_tiempo t   ON t.fecha_key = k.fecha_key
JOIN dw.dim_producto p ON p.producto_key = k.producto_key
LEFT JOIN inventario i ON i.fecha_key = k.fecha_key AND i.producto_key = k.producto_key
LEFT JOIN ventas v     ON v.fecha_key = k.fecha_key AND v.producto_key = k.producto_key
LEFT JOIN merma m      ON m.fecha_key = k.fecha_key AND m.producto_key = k.producto_key
LEFT JOIN dw.dim_tiempo tv ON tv.fecha_key = i.vencimiento_proximo_key;

-- Tasa histórica de merma por producto y mes (RF-23):
-- merma / volumen manejado, donde volumen manejado = unidades vendidas + unidades mermadas.
-- Para la tasa por categoría, sumar merma y volumen de sus productos antes de dividir.
CREATE OR REPLACE VIEW dw.v_tasa_merma_mensual AS
SELECT t.anio_mes, pd.producto_key, pd.sku, pd.descripcion, pd.categoria_codigo, pd.categoria,
       sum(pd.unidades_vendidas) AS unidades_vendidas,
       sum(pd.merma_cantidad) AS merma_cantidad,
       sum(pd.merma_costo) AS merma_costo,
       sum(pd.unidades_vendidas + pd.merma_cantidad) AS volumen_manejado,
       round(sum(pd.merma_cantidad) / nullif(sum(pd.unidades_vendidas + pd.merma_cantidad), 0), 4) AS tasa_merma
FROM dw.v_producto_dia pd
JOIN dw.dim_tiempo t ON t.fecha_key = pd.fecha_key
GROUP BY t.anio_mes, pd.producto_key, pd.sku, pd.descripcion, pd.categoria_codigo, pd.categoria;

-- Resumen de cada ejecución del ETL
CREATE OR REPLACE VIEW app.v_bitacora_etl AS
SELECT e.ejecucion_id, e.inicio, e.fin, e.origen, e.estado,
       e.archivos_procesados, e.archivos_omitidos,
       e.registros_leidos, e.registros_validos, e.registros_rechazados,
       e.registros_insertados, e.registros_existentes,
       e.fecha_calculo, e.productos_evaluados, e.alertas_generadas, e.mensaje
FROM app.etl_ejecucion e
ORDER BY e.ejecucion_id DESC;
