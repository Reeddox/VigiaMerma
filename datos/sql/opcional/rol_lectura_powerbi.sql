-- =============================================================
-- Opcional · Usuario de solo lectura para Power BI
-- Ejecutar a mano UNA vez, después de cambiar la contraseña.
-- =============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'powerbi_lectura') THEN
        CREATE ROLE powerbi_lectura LOGIN PASSWORD 'CAMBIAR_ESTA_CLAVE';
    END IF;
END $$;

GRANT USAGE ON SCHEMA dw TO powerbi_lectura;
GRANT SELECT ON ALL TABLES IN SCHEMA dw TO powerbi_lectura;
ALTER DEFAULT PRIVILEGES IN SCHEMA dw GRANT SELECT ON TABLES TO powerbi_lectura;
-- Para leer v_producto (une con app.categoria y app.umbral_riesgo):
GRANT USAGE ON SCHEMA app TO powerbi_lectura;
GRANT SELECT ON app.categoria, app.umbral_riesgo, app.v_bitacora_etl TO powerbi_lectura;
-- Cumplimiento de alertas (RF-41): la vista se ejecuta con los permisos de su dueño,
-- así que basta con el permiso sobre la vista (no hace falta leer app.alerta).
GRANT SELECT ON app.v_cumplimiento_alertas TO powerbi_lectura;
-- Disponibilidad de la API (RNF-07): verificaciones del monitor y porcentaje diario.
-- Requiere 12_monitoreo.sql. Si el rol ya existe, basta con ejecutar estas tres líneas.
GRANT USAGE ON SCHEMA monitoreo TO powerbi_lectura;
GRANT SELECT ON ALL TABLES IN SCHEMA monitoreo TO powerbi_lectura;
ALTER DEFAULT PRIVILEGES IN SCHEMA monitoreo GRANT SELECT ON TABLES TO powerbi_lectura;
