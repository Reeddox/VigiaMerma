-- =============================================================
-- 04 · Alertas (app) — apuntan a las dimensiones del DW.
-- Las llaves foráneas se agregan aparte para poder recrearlas si el
-- esquema dw se reinstala (python -m merma_etl reiniciar-dw).
-- =============================================================
CREATE TABLE IF NOT EXISTS app.alerta (
    alerta_id        serial PRIMARY KEY,
    producto_key     integer NOT NULL,
    fecha_key        integer NOT NULL,
    indice_riesgo    numeric(5,4)  NOT NULL CHECK (indice_riesgo BETWEEN 0 AND 1),
    unidades_riesgo  numeric(12,3) NOT NULL CHECK (unidades_riesgo >= 0),
    estado           varchar(10) NOT NULL DEFAULT 'pendiente'
                     CHECK (estado IN ('pendiente','revisada','atendida')),
    usuario_id       integer REFERENCES app.usuario(usuario_id),
    creada_en        timestamptz NOT NULL DEFAULT now(),
    actualizada_en   timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_alerta UNIQUE (producto_key, fecha_key)
);
CREATE INDEX IF NOT EXISTS ix_alerta_estado ON app.alerta(estado, fecha_key);

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'fk_alerta_producto') THEN
        ALTER TABLE app.alerta ADD CONSTRAINT fk_alerta_producto
            FOREIGN KEY (producto_key) REFERENCES dw.dim_producto (producto_key);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'fk_alerta_tiempo') THEN
        ALTER TABLE app.alerta ADD CONSTRAINT fk_alerta_tiempo
            FOREIGN KEY (fecha_key) REFERENCES dw.dim_tiempo (fecha_key);
    END IF;
END $$;
