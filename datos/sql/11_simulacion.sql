-- =============================================================
-- 11 · Parámetros de la simulación de la base mixta (RF-42)
--   El modo diario (generar-dia, ponerse-al-dia) necesita la semilla y los parámetros
--   simulados de cada producto. Se guardan en un esquema propio, separado del modelo
--   operacional (dw y app): cuando existan exportaciones reales de la sucursal, basta con
--   DROP SCHEMA simulacion CASCADE. Ningún otro esquema depende de este.
-- Idempotente y solo agrega. Se completa con: python -m merma_etl registrar-simulacion
-- =============================================================

CREATE SCHEMA IF NOT EXISTS simulacion;
COMMENT ON SCHEMA simulacion IS
    'Parámetros de la base mixta simulada (modo diario). Se elimina cuando haya exportaciones reales.';

CREATE TABLE IF NOT EXISTS simulacion.parametro (
    parametro_id        smallint     NOT NULL DEFAULT 1,
    semilla             integer      NOT NULL,
    fecha_desde         date         NOT NULL,
    fecha_hasta         date         NOT NULL,
    cajas_completas_ut  boolean      NOT NULL,
    seleccion_archivo   text,
    seleccion_sha256    varchar(64),
    parametros          jsonb        NOT NULL,
    registrado_en       timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT pk_simulacion_parametro PRIMARY KEY (parametro_id),
    CONSTRAINT ck_simulacion_parametro_unico CHECK (parametro_id = 1),
    CONSTRAINT ck_simulacion_parametro_fechas CHECK (fecha_hasta >= fecha_desde)
);
COMMENT ON TABLE simulacion.parametro IS 'Una sola fila: semilla, período y opciones con que se generó la base mixta.';
COMMENT ON COLUMN simulacion.parametro.parametros IS 'Contenido completo de parametros_generacion.json.';

CREATE TABLE IF NOT EXISTS simulacion.producto (
    sku               varchar(20)    NOT NULL,
    ean               varchar(14),
    descripcion       varchar(150)   NOT NULL,
    area              varchar(30)    NOT NULL,
    origen            varchar(8)     NOT NULL,
    unidades_totales  numeric(14,3)  NOT NULL,
    ut                integer        NOT NULL,
    costo             integer        NOT NULL,
    vida_util         integer        NOT NULL,
    demanda           numeric(12,3)  NOT NULL,
    sobrepedido       numeric(6,3)   NOT NULL,
    antic             smallint       NOT NULL,
    dias_propios      smallint,
    tipo_retiro       varchar(150),
    origen_dias       varchar(8),
    CONSTRAINT pk_simulacion_producto PRIMARY KEY (sku),
    CONSTRAINT ck_simulacion_producto_origen CHECK (origen IN ('real', 'simulado')),
    CONSTRAINT ck_simulacion_producto_ut CHECK (ut > 0),
    CONSTRAINT ck_simulacion_producto_vida CHECK (vida_util > antic),
    CONSTRAINT ck_simulacion_producto_demanda CHECK (demanda > 0)
);
COMMENT ON TABLE simulacion.producto IS
    'Parámetros simulados de cada producto (demanda, vida útil, UT, sobrepedido y días de retiro).';
