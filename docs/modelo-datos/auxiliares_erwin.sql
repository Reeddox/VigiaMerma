-- Componentes auxiliares de VigiaMerma (esquemas staging, simulacion y monitoreo) · PostgreSQL
-- Generado desde la base con: python -m merma_etl exportar-modelo
-- Para erwin: Actions → Reverse Engineer → From script file.
-- No forman parte del modelo operacional (dw y app) y no tienen llaves foráneas hacia él:
--   staging     copia fiel de los archivos de la sucursal (todo texto), antes de validarlos;
--   simulacion  parámetros de la base mixta simulada (se elimina cuando haya datos reales);
--   monitoreo   verificaciones de disponibilidad de la API (RNF-07).
-- monitoreo.verificacion_salud.verificacion_id es una columna de identidad (autoincremental).

CREATE SCHEMA staging;
CREATE SCHEMA simulacion;
CREATE SCHEMA monitoreo;

CREATE TABLE staging.calendario_retiro (
    ejecucion_id             integer                    NULL,
    archivo                  varchar(255)               NULL,
    fila                     integer                    NULL,
    categoria                text                       NULL,
    dias_anticipacion        text                       NULL
);

CREATE TABLE staging.productos (
    ejecucion_id             integer                    NULL,
    archivo                  varchar(255)               NULL,
    fila                     integer                    NULL,
    sku                      text                       NULL,
    descripcion              text                       NULL,
    categoria                text                       NULL,
    marca                    text                       NULL,
    unidad_medida            text                       NULL,
    costo_unitario           text                       NULL,
    ean                      text                       NULL,
    dias_anticipacion        text                       NULL,
    tipo_retiro              text                       NULL,
    origen_dias              text                       NULL,
    origen                   text                       NULL
);

CREATE TABLE staging.stock (
    ejecucion_id             integer                    NULL,
    archivo                  varchar(255)               NULL,
    fila                     integer                    NULL,
    fecha                    text                       NULL,
    sku                      text                       NULL,
    lote                     text                       NULL,
    stock                    text                       NULL,
    fecha_vencimiento        text                       NULL
);

CREATE TABLE staging.ventas (
    ejecucion_id             integer                    NULL,
    archivo                  varchar(255)               NULL,
    fila                     integer                    NULL,
    fecha                    text                       NULL,
    sku                      text                       NULL,
    unidades                 text                       NULL
);

CREATE TABLE staging.merma (
    ejecucion_id             integer                    NULL,
    archivo                  varchar(255)               NULL,
    fila                     integer                    NULL,
    folio                    text                       NULL,
    fecha                    text                       NULL,
    sku                      text                       NULL,
    cantidad                 text                       NULL,
    motivo                   text                       NULL
);

CREATE TABLE simulacion.parametro (
    parametro_id             smallint                   DEFAULT 1 NOT NULL,
    semilla                  integer                    NOT NULL,
    fecha_desde              date                       NOT NULL,
    fecha_hasta              date                       NOT NULL,
    cajas_completas_ut       boolean                    NOT NULL,
    seleccion_archivo        text                       NULL,
    seleccion_sha256         varchar(64)                NULL,
    parametros               jsonb                      NOT NULL,
    registrado_en            timestamp with time zone   DEFAULT now() NOT NULL,
    CONSTRAINT pk_simulacion_parametro PRIMARY KEY (parametro_id)
);

CREATE TABLE simulacion.producto (
    sku                      varchar(20)                NOT NULL,
    ean                      varchar(14)                NULL,
    descripcion              varchar(150)               NOT NULL,
    area                     varchar(30)                NOT NULL,
    origen                   varchar(8)                 NOT NULL,
    unidades_totales         numeric(14,3)              NOT NULL,
    ut                       integer                    NOT NULL,
    costo                    integer                    NOT NULL,
    vida_util                integer                    NOT NULL,
    demanda                  numeric(12,3)              NOT NULL,
    sobrepedido              numeric(6,3)               NOT NULL,
    antic                    smallint                   NOT NULL,
    dias_propios             smallint                   NULL,
    tipo_retiro              varchar(150)               NULL,
    origen_dias              varchar(8)                 NULL,
    CONSTRAINT pk_simulacion_producto PRIMARY KEY (sku)
);

CREATE TABLE monitoreo.verificacion_salud (
    verificacion_id          bigint                     NOT NULL,
    verificado_en            timestamp with time zone   NOT NULL,
    codigo_http              smallint                   NULL,
    milisegundos             integer                    NULL,
    error                    text                       NULL,
    origen                   varchar(30)                DEFAULT 'github_actions' NOT NULL,
    ejecucion                varchar(40)                NULL,
    operativo                boolean                    GENERATED ALWAYS AS (COALESCE((codigo_http = 200), false)) STORED,
    CONSTRAINT pk_verificacion_salud PRIMARY KEY (verificacion_id)
);

-- Reglas de validación (CHECK)
ALTER TABLE simulacion.parametro ADD CONSTRAINT ck_simulacion_parametro_fechas CHECK ((fecha_hasta >= fecha_desde));
ALTER TABLE simulacion.parametro ADD CONSTRAINT ck_simulacion_parametro_unico CHECK ((parametro_id = 1));
ALTER TABLE simulacion.producto ADD CONSTRAINT ck_simulacion_producto_demanda CHECK ((demanda > 0));
ALTER TABLE simulacion.producto ADD CONSTRAINT ck_simulacion_producto_origen CHECK (((origen) IN ('real', 'simulado')));
ALTER TABLE simulacion.producto ADD CONSTRAINT ck_simulacion_producto_ut CHECK ((ut > 0));
ALTER TABLE simulacion.producto ADD CONSTRAINT ck_simulacion_producto_vida CHECK ((vida_util > antic));
ALTER TABLE monitoreo.verificacion_salud ADD CONSTRAINT ck_verificacion_salud_codigo CHECK (((codigo_http IS NULL) OR (codigo_http BETWEEN 100 AND 599)));
ALTER TABLE monitoreo.verificacion_salud ADD CONSTRAINT ck_verificacion_salud_ms CHECK (((milisegundos IS NULL) OR (milisegundos >= 0)));

-- Relaciones (llaves foráneas)
-- Ninguna: estas tablas no se relacionan con otras por llave foránea.

-- Índices
CREATE INDEX ix_verificacion_salud_fecha ON monitoreo.verificacion_salud (verificado_en);

-- Definiciones (erwin las importa como comentarios de tablas y columnas)
COMMENT ON SCHEMA staging IS 'Tablas de carga: datos crudos de los archivos antes de validarlos';
COMMENT ON SCHEMA simulacion IS 'Parámetros de la base mixta simulada (modo diario). Se elimina cuando haya exportaciones reales.';
COMMENT ON SCHEMA monitoreo IS 'Verificaciones de disponibilidad de la API (RNF-07).';
COMMENT ON TABLE simulacion.parametro IS 'Una sola fila: semilla, período y opciones con que se generó la base mixta.';
COMMENT ON COLUMN simulacion.parametro.parametros IS 'Contenido completo de parametros_generacion.json.';
COMMENT ON TABLE simulacion.producto IS 'Parámetros simulados de cada producto (demanda, vida útil, UT, sobrepedido y días de retiro).';
COMMENT ON TABLE monitoreo.verificacion_salud IS 'Una fila por consulta a GET /salud del monitor de disponibilidad (RNF-07).';
COMMENT ON COLUMN monitoreo.verificacion_salud.verificado_en IS 'Momento de la consulta.';
COMMENT ON COLUMN monitoreo.verificacion_salud.codigo_http IS 'Código HTTP de la respuesta; NULL si no hubo respuesta (tiempo agotado o error de conexión).';
COMMENT ON COLUMN monitoreo.verificacion_salud.milisegundos IS 'Tiempo total de la consulta.';
COMMENT ON COLUMN monitoreo.verificacion_salud.error IS 'Detalle cuando no hubo respuesta (p. ej. el código de salida de curl).';
COMMENT ON COLUMN monitoreo.verificacion_salud.origen IS 'Quién hizo la consulta (github_actions o manual).';
COMMENT ON COLUMN monitoreo.verificacion_salud.ejecucion IS 'Identificador de la ejecución de GitHub Actions.';
COMMENT ON COLUMN monitoreo.verificacion_salud.operativo IS 'Verdadero si /salud respondió HTTP 200 (la API y la base funcionan).';
