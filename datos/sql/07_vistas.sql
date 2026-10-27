-- =============================================================
-- 07 · Vistas de consulta (API y Power BI)
-- =============================================================

-- Producto con su categoría y criterio de retiro (RF-15)
CREATE OR REPLACE VIEW dw.v_producto AS
SELECT p.producto_key, p.sku, p.descripcion, p.marca, p.unidad_medida, p.costo_unitario,
       c.codigo AS categoria_codigo, c.nombre AS categoria,
       c.dias_anticipacion, c.dias_vpd, u.umbral_medio, u.umbral_alto, p.activo
FROM dw.dim_producto p
JOIN app.categoria c      ON c.categoria_id = p.categoria_id
LEFT JOIN app.umbral_riesgo u ON u.categoria_id = p.categoria_id;

-- Último cálculo del índice, ordenado de mayor a menor riesgo (RF-27, RF-29)
CREATE OR REPLACE VIEW dw.v_riesgo_actual AS
SELECT t.fecha AS fecha_calculo, p.sku, p.descripcion, p.categoria,
       i.stock, i.fecha_vencimiento, i.dias_hasta_vencimiento, i.dhr, i.vpd, i.dc, i.ur, i.ir, i.nivel,
       i.producto_key
FROM dw.indicadores_riesgo i
JOIN dw.v_producto p ON p.producto_key = i.producto_key
JOIN dw.dim_tiempo t ON t.fecha_key = i.fecha_key
WHERE i.fecha_key = (SELECT max(fecha_key) FROM dw.indicadores_riesgo)
ORDER BY i.ir DESC, i.dhr ASC NULLS LAST;

-- Resumen de cada ejecución del ETL
CREATE OR REPLACE VIEW app.v_bitacora_etl AS
SELECT e.ejecucion_id, e.inicio, e.fin, e.origen, e.estado,
       e.archivos_procesados, e.archivos_omitidos,
       e.registros_leidos, e.registros_validos, e.registros_rechazados,
       e.registros_insertados, e.registros_existentes,
       e.fecha_calculo, e.productos_evaluados, e.alertas_generadas, e.mensaje
FROM app.etl_ejecucion e
ORDER BY e.ejecucion_id DESC;
