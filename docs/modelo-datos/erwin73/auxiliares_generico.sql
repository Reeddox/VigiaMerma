-- Variante en SQL estandar para CA ERwin 7.3, destino ODBC/Generic (no tiene PostgreSQL).
-- Generado desde la base con: python -m merma_etl exportar-modelo
-- La base real es PostgreSQL: el DDL completo esta en docs/modelo-datos/auxiliares_erwin.sql.
-- Diferencias con el: tipos estandar (ver la tabla de equivalencias en docs/modelo-datos/README.md),
-- sin valores por defecto, indices, comentarios ni columnas calculadas, y solo los CHECK simples.
-- Las reglas que quedaron fuera estan listadas en docs/modelo-datos/README.md.
-- Nombres con el esquema como prefijo (dw.dim_producto).

CREATE TABLE staging.calendario_retiro (
    ejecucion_id             integer          NULL,
    archivo                  varchar(255)     NULL,
    fila                     integer          NULL,
    categoria                varchar(4000)    NULL,
    dias_anticipacion        varchar(4000)    NULL
);

CREATE TABLE staging.productos (
    ejecucion_id             integer          NULL,
    archivo                  varchar(255)     NULL,
    fila                     integer          NULL,
    sku                      varchar(4000)    NULL,
    descripcion              varchar(4000)    NULL,
    categoria                varchar(4000)    NULL,
    marca                    varchar(4000)    NULL,
    unidad_medida            varchar(4000)    NULL,
    costo_unitario           varchar(4000)    NULL,
    ean                      varchar(4000)    NULL,
    dias_anticipacion        varchar(4000)    NULL,
    tipo_retiro              varchar(4000)    NULL,
    origen_dias              varchar(4000)    NULL,
    origen                   varchar(4000)    NULL
);

CREATE TABLE staging.stock (
    ejecucion_id             integer          NULL,
    archivo                  varchar(255)     NULL,
    fila                     integer          NULL,
    fecha                    varchar(4000)    NULL,
    sku                      varchar(4000)    NULL,
    lote                     varchar(4000)    NULL,
    stock                    varchar(4000)    NULL,
    fecha_vencimiento        varchar(4000)    NULL
);

CREATE TABLE staging.ventas (
    ejecucion_id             integer          NULL,
    archivo                  varchar(255)     NULL,
    fila                     integer          NULL,
    fecha                    varchar(4000)    NULL,
    sku                      varchar(4000)    NULL,
    unidades                 varchar(4000)    NULL
);

CREATE TABLE staging.merma (
    ejecucion_id             integer          NULL,
    archivo                  varchar(255)     NULL,
    fila                     integer          NULL,
    folio                    varchar(4000)    NULL,
    fecha                    varchar(4000)    NULL,
    sku                      varchar(4000)    NULL,
    cantidad                 varchar(4000)    NULL,
    motivo                   varchar(4000)    NULL
);

-- Una sola fila: semilla, periodo y opciones con que se genero la base mixta.
CREATE TABLE simulacion.parametro (
    parametro_id             smallint         NOT NULL,
    semilla                  integer          NOT NULL,
    fecha_desde              date             NOT NULL,
    fecha_hasta              date             NOT NULL,
    cajas_completas_ut       boolean          NOT NULL,
    seleccion_archivo        varchar(4000)    NULL,
    seleccion_sha256         varchar(64)      NULL,
    parametros               varchar(4000)    NOT NULL,
    registrado_en            timestamp        NOT NULL
);

-- Parametros simulados de cada producto (demanda, vida util, UT, sobrepedido y dias de retiro).
CREATE TABLE simulacion.producto (
    sku                      varchar(20)      NOT NULL,
    ean                      varchar(14)      NULL,
    descripcion              varchar(150)     NOT NULL,
    area                     varchar(30)      NOT NULL,
    origen                   varchar(8)       NOT NULL,
    unidades_totales         numeric(14,3)    NOT NULL,
    ut                       integer          NOT NULL,
    costo                    integer          NOT NULL,
    vida_util                integer          NOT NULL,
    demanda                  numeric(12,3)    NOT NULL,
    sobrepedido              numeric(6,3)     NOT NULL,
    antic                    smallint         NOT NULL,
    dias_propios             smallint         NULL,
    tipo_retiro              varchar(150)     NULL,
    origen_dias              varchar(8)       NULL
);

-- Una fila por consulta a GET /salud del monitor de disponibilidad (RNF-07).
CREATE TABLE monitoreo.verificacion_salud (
    verificacion_id          bigint           NOT NULL,
    verificado_en            timestamp        NOT NULL,
    codigo_http              smallint         NULL,
    milisegundos             integer          NULL,
    error                    varchar(4000)    NULL,
    origen                   varchar(30)      NOT NULL,
    ejecucion                varchar(40)      NULL,
    operativo                boolean          NULL
);

-- Llaves primarias
ALTER TABLE simulacion.parametro ADD CONSTRAINT pk_simulacion_parametro PRIMARY KEY (parametro_id);
ALTER TABLE simulacion.producto ADD CONSTRAINT pk_simulacion_producto PRIMARY KEY (sku);
ALTER TABLE monitoreo.verificacion_salud ADD CONSTRAINT pk_verificacion_salud PRIMARY KEY (verificacion_id);

-- Llaves unicas (llaves de negocio)
-- Ninguna.

-- Reglas de validacion (CHECK simples)
ALTER TABLE simulacion.parametro ADD CONSTRAINT ck_simulacion_parametro_fechas CHECK ((fecha_hasta >= fecha_desde));
ALTER TABLE simulacion.parametro ADD CONSTRAINT ck_simulacion_parametro_unico CHECK ((parametro_id = 1));
ALTER TABLE simulacion.producto ADD CONSTRAINT ck_simulacion_producto_demanda CHECK ((demanda > 0));
ALTER TABLE simulacion.producto ADD CONSTRAINT ck_simulacion_producto_origen CHECK ((origen IN ('real', 'simulado')));
ALTER TABLE simulacion.producto ADD CONSTRAINT ck_simulacion_producto_ut CHECK ((ut > 0));
ALTER TABLE simulacion.producto ADD CONSTRAINT ck_simulacion_producto_vida CHECK ((vida_util > antic));
ALTER TABLE monitoreo.verificacion_salud ADD CONSTRAINT ck_verificacion_salud_codigo CHECK (((codigo_http IS NULL) OR (codigo_http BETWEEN 100 AND 599)));
ALTER TABLE monitoreo.verificacion_salud ADD CONSTRAINT ck_verificacion_salud_ms CHECK (((milisegundos IS NULL) OR (milisegundos >= 0)));

-- Relaciones (llaves foraneas)
-- Ninguna: estas tablas no se relacionan con otras por llave foranea.
