-- =============================================================
-- 04 · Alertas (app) — dependen de dw.dim_producto y dw.dim_tiempo
-- =============================================================
CREATE TABLE IF NOT EXISTS app.alerta (
    alerta_id        serial PRIMARY KEY,
    producto_key     integer NOT NULL REFERENCES dw.dim_producto(producto_key),
    fecha_key        integer NOT NULL REFERENCES dw.dim_tiempo(fecha_key),
    indice_riesgo    numeric(6,4)  NOT NULL,
    unidades_riesgo  numeric(12,3) NOT NULL,
    estado           varchar(10) NOT NULL DEFAULT 'pendiente'
                     CHECK (estado IN ('pendiente','revisada','atendida')),
    usuario_id       integer REFERENCES app.usuario(usuario_id),
    creada_en        timestamptz NOT NULL DEFAULT now(),
    actualizada_en   timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_alerta UNIQUE (producto_key, fecha_key)
);
CREATE INDEX IF NOT EXISTS ix_alerta_estado ON app.alerta(estado, fecha_key);
