-- =============================================================
-- 03 · Esquema dw (modelo en estrella)
-- Grano:
--   hechos_inventario : stock por producto y día
--   hechos_ventas     : unidades vendidas por producto y día
--   hechos_merma      : un registro de merma (folio) con producto, fecha y motivo
-- =============================================================

-- ---------- Dimensión tiempo (RF-16) ----------
CREATE TABLE IF NOT EXISTS dw.dim_tiempo (
    fecha_key        integer PRIMARY KEY,          -- AAAAMMDD
    fecha            date     NOT NULL UNIQUE,
    dia              smallint NOT NULL,
    dia_semana       smallint NOT NULL,            -- 1 = lunes … 7 = domingo (ISO)
    nombre_dia       varchar(10) NOT NULL,
    semana_iso       smallint NOT NULL,
    anio_iso         smallint NOT NULL,
    mes              smallint NOT NULL,
    nombre_mes       varchar(12) NOT NULL,
    trimestre        smallint NOT NULL,
    anio             smallint NOT NULL,
    anio_mes         char(7)  NOT NULL,            -- 2026-10
    es_fin_de_semana boolean  NOT NULL
);

CREATE OR REPLACE FUNCTION dw.asegurar_dim_tiempo(p_desde date, p_hasta date)
RETURNS integer LANGUAGE sql AS $$
    WITH ins AS (
        INSERT INTO dw.dim_tiempo
        SELECT to_char(d, 'YYYYMMDD')::int,
               d::date,
               extract(day FROM d)::smallint,
               extract(isodow FROM d)::smallint,
               (ARRAY['lunes','martes','miércoles','jueves','viernes','sábado','domingo'])[extract(isodow FROM d)::int],
               extract(week FROM d)::smallint,
               extract(isoyear FROM d)::smallint,
               extract(month FROM d)::smallint,
               (ARRAY['enero','febrero','marzo','abril','mayo','junio','julio','agosto',
                      'septiembre','octubre','noviembre','diciembre'])[extract(month FROM d)::int],
               extract(quarter FROM d)::smallint,
               extract(year FROM d)::smallint,
               to_char(d, 'YYYY-MM'),
               extract(isodow FROM d) IN (6, 7)
        FROM generate_series(p_desde, p_hasta, interval '1 day') AS g(d)
        ON CONFLICT (fecha_key) DO NOTHING
        RETURNING 1
    )
    SELECT count(*)::int FROM ins;
$$;

SELECT dw.asegurar_dim_tiempo(DATE '2025-01-01', DATE '2027-12-31');

-- ---------- Dimensión producto (RF-15) ----------
CREATE TABLE IF NOT EXISTS dw.dim_producto (
    producto_key     serial PRIMARY KEY,
    sku              varchar(20)  NOT NULL UNIQUE,
    descripcion      varchar(150) NOT NULL,
    marca            varchar(80),
    unidad_medida    varchar(3)   NOT NULL DEFAULT 'UN' CHECK (unidad_medida IN ('UN','KG')),
    costo_unitario   numeric(12,2) CHECK (costo_unitario >= 0),
    categoria_id     smallint NOT NULL REFERENCES app.categoria(categoria_id),
    categoria_nombre varchar(80) NOT NULL,          -- desnormalizado para Power BI
    activo           boolean NOT NULL DEFAULT true,
    creado_en        timestamptz NOT NULL DEFAULT now(),
    actualizado_en   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ix_dim_producto_categoria ON dw.dim_producto(categoria_id);

-- ---------- Dimensión motivo de merma ----------
CREATE TABLE IF NOT EXISTS dw.dim_motivo (
    motivo_key   smallserial PRIMARY KEY,
    codigo       varchar(30) NOT NULL UNIQUE,
    descripcion  varchar(100) NOT NULL,
    es_prevenible boolean NOT NULL DEFAULT true
);

-- ---------- Hechos: inventario (RF-17) ----------
CREATE TABLE IF NOT EXISTS dw.hechos_inventario (
    inventario_id     bigserial PRIMARY KEY,
    fecha_key         integer NOT NULL REFERENCES dw.dim_tiempo(fecha_key),
    producto_key      integer NOT NULL REFERENCES dw.dim_producto(producto_key),
    stock             numeric(12,3) NOT NULL CHECK (stock >= 0),
    fecha_vencimiento date,                         -- vencimiento más próximo del stock en sala
    ejecucion_id      integer REFERENCES app.etl_ejecucion(ejecucion_id),
    cargado_en        timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_inventario UNIQUE (producto_key, fecha_key)
);
CREATE INDEX IF NOT EXISTS ix_inventario_fecha ON dw.hechos_inventario(fecha_key);

-- ---------- Hechos: ventas (RF-18) ----------
CREATE TABLE IF NOT EXISTS dw.hechos_ventas (
    venta_id      bigserial PRIMARY KEY,
    fecha_key     integer NOT NULL REFERENCES dw.dim_tiempo(fecha_key),
    producto_key  integer NOT NULL REFERENCES dw.dim_producto(producto_key),
    unidades      numeric(12,3) NOT NULL CHECK (unidades >= 0),
    ejecucion_id  integer REFERENCES app.etl_ejecucion(ejecucion_id),
    cargado_en    timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_ventas UNIQUE (producto_key, fecha_key)
);
CREATE INDEX IF NOT EXISTS ix_ventas_fecha ON dw.hechos_ventas(fecha_key);

-- ---------- Hechos: merma (RF-19) ----------
CREATE TABLE IF NOT EXISTS dw.hechos_merma (
    merma_id      bigserial PRIMARY KEY,
    folio         varchar(30) NOT NULL UNIQUE,      -- dimensión degenerada (identificador de origen)
    fecha_key     integer  NOT NULL REFERENCES dw.dim_tiempo(fecha_key),
    producto_key  integer  NOT NULL REFERENCES dw.dim_producto(producto_key),
    motivo_key    smallint NOT NULL REFERENCES dw.dim_motivo(motivo_key),
    cantidad      numeric(12,3) NOT NULL CHECK (cantidad > 0),
    costo_total   numeric(14,2),                    -- cantidad × costo unitario al momento de la carga
    ejecucion_id  integer REFERENCES app.etl_ejecucion(ejecucion_id),
    cargado_en    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ix_merma_producto_fecha ON dw.hechos_merma(producto_key, fecha_key);

-- ---------- Indicadores precalculados (RF-20 a RF-27) ----------
CREATE TABLE IF NOT EXISTS dw.indicadores_riesgo (
    fecha_key               integer NOT NULL REFERENCES dw.dim_tiempo(fecha_key),
    producto_key            integer NOT NULL REFERENCES dw.dim_producto(producto_key),
    stock                   numeric(12,3) NOT NULL,
    fecha_vencimiento       date,
    dias_anticipacion       integer NOT NULL,
    dias_vpd                integer NOT NULL,
    vpd                     numeric(12,3) NOT NULL,   -- venta promedio diaria
    dias_hasta_vencimiento  integer,
    dhr                     integer,                  -- días hasta retiro
    dc                      numeric(12,2),            -- días de cobertura (NULL si VPD = 0)
    ur                      numeric(12,3) NOT NULL,   -- unidades en riesgo
    ir                      numeric(6,4)  NOT NULL CHECK (ir BETWEEN 0 AND 1),
    nivel                   varchar(5)    NOT NULL CHECK (nivel IN ('bajo','medio','alto')),
    umbral_medio            numeric(4,3)  NOT NULL,
    umbral_alto             numeric(4,3)  NOT NULL,
    ejecucion_id            integer REFERENCES app.etl_ejecucion(ejecucion_id),
    calculado_en            timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (fecha_key, producto_key)
);
CREATE INDEX IF NOT EXISTS ix_indicadores_nivel ON dw.indicadores_riesgo(fecha_key, nivel, ir DESC);
