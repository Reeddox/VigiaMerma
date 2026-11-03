-- =============================================================
-- 08 · Soporte para la API
-- Registro de accesos (trazabilidad, Tabla 27 del informe)
-- =============================================================
CREATE TABLE IF NOT EXISTS app.registro_acceso (
    acceso_id   bigserial PRIMARY KEY,
    fecha       timestamptz NOT NULL DEFAULT now(),
    username    varchar(50) NOT NULL,
    usuario_id  integer REFERENCES app.usuario(usuario_id),
    exito       boolean NOT NULL,
    ip          varchar(45),
    agente      text
);
CREATE INDEX IF NOT EXISTS ix_registro_acceso_fecha ON app.registro_acceso(fecha DESC);
COMMENT ON TABLE app.registro_acceso IS 'Intentos de inicio de sesión en la API (exitosos y fallidos)';

-- Búsqueda de productos sin distinguir tildes ni mayúsculas ("lacteo" encuentra "Lácteo")
CREATE OR REPLACE FUNCTION dw.sin_tildes(texto text) RETURNS text
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
    SELECT translate(lower(texto), 'áéíóúüñàèìòù', 'aeiouunaeiou')
$$;
