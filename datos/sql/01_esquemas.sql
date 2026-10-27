-- =============================================================
-- 01 · Esquemas
-- staging : tablas de carga (datos crudos, todo como texto)
-- dw      : almacén de datos, modelo en estrella
-- app     : modelo relacional de la aplicación (3FN)
-- =============================================================
CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS dw;
CREATE SCHEMA IF NOT EXISTS app;

COMMENT ON SCHEMA staging IS 'Tablas de carga: datos crudos de los archivos antes de validarlos';
COMMENT ON SCHEMA dw      IS 'Almacén de datos (esquema en estrella) e indicadores calculados';
COMMENT ON SCHEMA app     IS 'Usuarios, roles, categorías, umbrales, alertas y bitácora del ETL';
