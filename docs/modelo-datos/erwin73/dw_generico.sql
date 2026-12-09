-- Variante en SQL estandar para CA ERwin 7.3, destino ODBC/Generic (no tiene PostgreSQL).
-- Generado desde la base con: python -m merma_etl exportar-modelo
-- La base real es PostgreSQL: el DDL completo esta en docs/modelo-datos/dw_erwin.sql.
-- Diferencias con el: tipos estandar (ver la tabla de equivalencias en docs/modelo-datos/README.md),
-- sin valores por defecto, indices, comentarios ni columnas calculadas, y solo los CHECK simples.
-- Las reglas que quedaron fuera estan listadas en docs/modelo-datos/README.md.
-- Nombres con el esquema como prefijo (dw.dim_producto).

-- Dimension tiempo: un registro por dia calendario. Cumple dos roles: fecha del hecho y fecha de vencimiento.
CREATE TABLE dw.dim_tiempo (
    fecha_key                integer          NOT NULL,
    fecha                    date             NOT NULL,
    dia                      smallint         NOT NULL,
    dia_semana               smallint         NOT NULL,
    nombre_dia               varchar(10)      NOT NULL,
    semana_iso               smallint         NOT NULL,
    anio_iso                 smallint         NOT NULL,
    mes                      smallint         NOT NULL,
    nombre_mes               varchar(10)      NOT NULL,
    trimestre                smallint         NOT NULL,
    anio                     smallint         NOT NULL,
    anio_mes                 char(7)          NOT NULL,
    es_fin_de_semana         boolean          NOT NULL
);

-- Dimension producto: un registro por SKU perecible, con su categoria y criterio de retiro. SCD tipo 1 (se sobrescribe).
CREATE TABLE dw.dim_producto (
    producto_key             integer          NOT NULL,
    sku                      varchar(20)      NOT NULL,
    descripcion              varchar(150)     NOT NULL,
    marca                    varchar(80)      NULL,
    unidad_medida            char(2)          NOT NULL,
    costo_unitario           integer          NULL,
    categoria_codigo         varchar(40)      NOT NULL,
    categoria_nombre         varchar(80)      NOT NULL,
    dias_anticipacion        smallint         NOT NULL,
    activo                   boolean          NOT NULL,
    fecha_alta               timestamp        NOT NULL,
    fecha_actualizacion      timestamp        NOT NULL,
    ean                      varchar(14)      NULL,
    dias_anticipacion_producto smallint         NULL,
    tipo_retiro              varchar(150)     NULL,
    origen_dias              varchar(8)       NULL,
    origen                   varchar(8)       NULL
);

-- Dimension motivo de merma (vencimiento, retiro por calendario, deterioro, etc.).
CREATE TABLE dw.dim_motivo (
    motivo_key               smallint         NOT NULL,
    codigo                   varchar(30)      NOT NULL,
    descripcion              varchar(100)     NOT NULL,
    es_prevenible            boolean          NOT NULL
);

-- Hechos de inventario: stock de cada lote de cada producto al cierre de cada dia (snapshot periodico).
CREATE TABLE dw.hechos_inventario (
    fecha_key                integer          NOT NULL,
    producto_key             integer          NOT NULL,
    lote                     varchar(30)      NOT NULL,
    fecha_vencimiento_key    integer          NULL,
    stock                    numeric(12,3)    NOT NULL,
    ejecucion_id             integer          NULL,
    fecha_carga              timestamp        NOT NULL
);

-- Hechos de ventas: unidades vendidas de cada producto en cada dia. Un dia sin registro equivale a 0.
CREATE TABLE dw.hechos_ventas (
    fecha_key                integer          NOT NULL,
    producto_key             integer          NOT NULL,
    unidades                 numeric(12,3)    NOT NULL,
    ejecucion_id             integer          NULL,
    fecha_carga              timestamp        NOT NULL
);

-- Hechos de merma: cada registro de merma informado por la sucursal (hecho transaccional).
CREATE TABLE dw.hechos_merma (
    merma_key                bigint           NOT NULL,
    folio                    varchar(30)      NOT NULL,
    fecha_key                integer          NOT NULL,
    producto_key             integer          NOT NULL,
    motivo_key               smallint         NOT NULL,
    cantidad                 numeric(12,3)    NOT NULL,
    costo_total              bigint           NULL,
    ejecucion_id             integer          NULL,
    fecha_carga              timestamp        NOT NULL
);

-- Hechos de riesgo: indicadores del indice de riesgo de merma de cada producto en cada fecha de calculo (snapshot periodico).
CREATE TABLE dw.hechos_riesgo (
    fecha_key                integer          NOT NULL,
    producto_key             integer          NOT NULL,
    fecha_vencimiento_key    integer          NULL,
    stock                    numeric(12,3)    NOT NULL,
    lotes                    smallint         NOT NULL,
    dias_anticipacion        smallint         NOT NULL,
    dias_vpd                 smallint         NOT NULL,
    vpd                      numeric(12,3)    NULL,
    dias_hasta_vencimiento   integer          NULL,
    dhr                      integer          NULL,
    dc                       numeric(12,2)    NULL,
    ur                       numeric(12,3)    NULL,
    ir                       numeric(5,4)     NULL,
    nivel                    varchar(5)       NULL,
    umbral_medio             numeric(4,3)     NOT NULL,
    umbral_alto              numeric(4,3)     NOT NULL,
    ejecucion_id             integer          NULL,
    fecha_calculo            timestamp        NOT NULL,
    estado_calculo           varchar(13)      NOT NULL,
    dias_historial           smallint         NOT NULL
);

-- Hechos de riesgo por lote: reparto FEFO de la venta esperada entre los lotes de cada producto y unidades de cada lote que habra que retirar.
CREATE TABLE dw.hechos_riesgo_lote (
    fecha_key                integer          NOT NULL,
    producto_key             integer          NOT NULL,
    lote                     varchar(30)      NOT NULL,
    fecha_vencimiento_key    integer          NOT NULL,
    stock                    numeric(12,3)    NOT NULL,
    dhr                      integer          NOT NULL,
    unidades_vendibles       numeric(12,3)    NOT NULL,
    ur                       numeric(12,3)    NOT NULL,
    ejecucion_id             integer          NULL,
    fecha_calculo            timestamp        NOT NULL
);

-- Llaves primarias
ALTER TABLE dw.dim_tiempo ADD CONSTRAINT pk_dim_tiempo PRIMARY KEY (fecha_key);
ALTER TABLE dw.dim_producto ADD CONSTRAINT pk_dim_producto PRIMARY KEY (producto_key);
ALTER TABLE dw.dim_motivo ADD CONSTRAINT pk_dim_motivo PRIMARY KEY (motivo_key);
ALTER TABLE dw.hechos_inventario ADD CONSTRAINT pk_hechos_inventario PRIMARY KEY (fecha_key, producto_key, lote);
ALTER TABLE dw.hechos_ventas ADD CONSTRAINT pk_hechos_ventas PRIMARY KEY (fecha_key, producto_key);
ALTER TABLE dw.hechos_merma ADD CONSTRAINT pk_hechos_merma PRIMARY KEY (merma_key);
ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT pk_hechos_riesgo PRIMARY KEY (fecha_key, producto_key);
ALTER TABLE dw.hechos_riesgo_lote ADD CONSTRAINT pk_hechos_riesgo_lote PRIMARY KEY (fecha_key, producto_key, lote);

-- Llaves unicas (llaves de negocio)
ALTER TABLE dw.dim_tiempo ADD CONSTRAINT uq_dim_tiempo_fecha UNIQUE (fecha);
ALTER TABLE dw.dim_producto ADD CONSTRAINT uq_dim_producto_sku UNIQUE (sku);
ALTER TABLE dw.dim_motivo ADD CONSTRAINT uq_dim_motivo_codigo UNIQUE (codigo);
ALTER TABLE dw.hechos_merma ADD CONSTRAINT uq_hechos_merma_folio UNIQUE (folio);

-- Reglas de validacion (CHECK simples)
ALTER TABLE dw.dim_tiempo ADD CONSTRAINT ck_dim_tiempo_anio CHECK ((anio BETWEEN 2000 AND 2100));
ALTER TABLE dw.dim_tiempo ADD CONSTRAINT ck_dim_tiempo_dia CHECK ((dia BETWEEN 1 AND 31));
ALTER TABLE dw.dim_tiempo ADD CONSTRAINT ck_dim_tiempo_dia_semana CHECK ((dia_semana BETWEEN 1 AND 7));
ALTER TABLE dw.dim_tiempo ADD CONSTRAINT ck_dim_tiempo_key CHECK ((fecha_key = (((anio * 10000) + (mes * 100)) + dia)));
ALTER TABLE dw.dim_tiempo ADD CONSTRAINT ck_dim_tiempo_mes CHECK ((mes BETWEEN 1 AND 12));
ALTER TABLE dw.dim_tiempo ADD CONSTRAINT ck_dim_tiempo_semana CHECK ((semana_iso BETWEEN 1 AND 53));
ALTER TABLE dw.dim_tiempo ADD CONSTRAINT ck_dim_tiempo_trimestre CHECK ((trimestre BETWEEN 1 AND 4));
ALTER TABLE dw.dim_producto ADD CONSTRAINT ck_dim_producto_anticipacion CHECK ((dias_anticipacion BETWEEN 0 AND 60));
ALTER TABLE dw.dim_producto ADD CONSTRAINT ck_dim_producto_costo CHECK ((costo_unitario >= 0));
ALTER TABLE dw.dim_producto ADD CONSTRAINT ck_dim_producto_dias_propios CHECK ((dias_anticipacion_producto BETWEEN 0 AND 60));
ALTER TABLE dw.dim_producto ADD CONSTRAINT ck_dim_producto_dias_vigentes CHECK (((dias_anticipacion_producto IS NULL) OR (dias_anticipacion = dias_anticipacion_producto)));
ALTER TABLE dw.dim_producto ADD CONSTRAINT ck_dim_producto_fechas CHECK ((fecha_actualizacion >= fecha_alta));
ALTER TABLE dw.dim_producto ADD CONSTRAINT ck_dim_producto_origen CHECK ((origen IN ('real', 'simulado')));
ALTER TABLE dw.dim_producto ADD CONSTRAINT ck_dim_producto_origen_dias CHECK ((origen_dias IN ('tabla', 'respaldo')));
ALTER TABLE dw.dim_producto ADD CONSTRAINT ck_dim_producto_origen_dias_con_dias CHECK (((origen_dias IS NULL) OR (dias_anticipacion_producto IS NOT NULL)));
ALTER TABLE dw.dim_producto ADD CONSTRAINT ck_dim_producto_unidad CHECK ((unidad_medida IN ('UN', 'KG')));
ALTER TABLE dw.hechos_inventario ADD CONSTRAINT ck_inventario_stock CHECK ((stock >= 0));
ALTER TABLE dw.hechos_inventario ADD CONSTRAINT ck_inventario_vencimiento CHECK (((stock = 0) OR (fecha_vencimiento_key IS NOT NULL)));
ALTER TABLE dw.hechos_ventas ADD CONSTRAINT ck_ventas_unidades CHECK ((unidades >= 0));
ALTER TABLE dw.hechos_merma ADD CONSTRAINT ck_merma_cantidad CHECK ((cantidad > 0));
ALTER TABLE dw.hechos_merma ADD CONSTRAINT ck_merma_costo CHECK ((costo_total >= 0));
ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT ck_riesgo_anticipacion CHECK ((dias_anticipacion BETWEEN 0 AND 60));
ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT ck_riesgo_dc CHECK ((((vpd = 0) AND (dc IS NULL)) OR ((vpd > 0) AND (dc >= 0))));
ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT ck_riesgo_dias_vpd CHECK ((dias_vpd BETWEEN 1 AND 90));
ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT ck_riesgo_estado CHECK ((estado_calculo IN ('completo', 'parcial', 'sin_historial')));
ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT ck_riesgo_ir CHECK ((ir BETWEEN 0 AND 1));
ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT ck_riesgo_stock CHECK ((stock >= 0));
ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT ck_riesgo_umbrales CHECK (((umbral_medio > 0) AND (umbral_medio < umbral_alto) AND (umbral_alto <= 1)));
ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT ck_riesgo_ur CHECK (((ur >= 0) AND (ur <= stock)));
ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT ck_riesgo_vpd CHECK ((vpd >= 0));
ALTER TABLE dw.hechos_riesgo_lote ADD CONSTRAINT ck_riesgo_lote_cuadre CHECK (((unidades_vendibles + ur) = stock));
ALTER TABLE dw.hechos_riesgo_lote ADD CONSTRAINT ck_riesgo_lote_stock CHECK ((stock > 0));
ALTER TABLE dw.hechos_riesgo_lote ADD CONSTRAINT ck_riesgo_lote_ur CHECK ((ur >= 0));
ALTER TABLE dw.hechos_riesgo_lote ADD CONSTRAINT ck_riesgo_lote_vendibles CHECK ((unidades_vendibles >= 0));

-- Relaciones (llaves foraneas)
ALTER TABLE dw.hechos_inventario ADD CONSTRAINT fk_inventario_producto FOREIGN KEY (producto_key) REFERENCES dw.dim_producto (producto_key);
ALTER TABLE dw.hechos_inventario ADD CONSTRAINT fk_inventario_tiempo FOREIGN KEY (fecha_key) REFERENCES dw.dim_tiempo (fecha_key);
ALTER TABLE dw.hechos_inventario ADD CONSTRAINT fk_inventario_vencimiento FOREIGN KEY (fecha_vencimiento_key) REFERENCES dw.dim_tiempo (fecha_key);
ALTER TABLE dw.hechos_ventas ADD CONSTRAINT fk_ventas_producto FOREIGN KEY (producto_key) REFERENCES dw.dim_producto (producto_key);
ALTER TABLE dw.hechos_ventas ADD CONSTRAINT fk_ventas_tiempo FOREIGN KEY (fecha_key) REFERENCES dw.dim_tiempo (fecha_key);
ALTER TABLE dw.hechos_merma ADD CONSTRAINT fk_merma_motivo FOREIGN KEY (motivo_key) REFERENCES dw.dim_motivo (motivo_key);
ALTER TABLE dw.hechos_merma ADD CONSTRAINT fk_merma_producto FOREIGN KEY (producto_key) REFERENCES dw.dim_producto (producto_key);
ALTER TABLE dw.hechos_merma ADD CONSTRAINT fk_merma_tiempo FOREIGN KEY (fecha_key) REFERENCES dw.dim_tiempo (fecha_key);
ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT fk_riesgo_producto FOREIGN KEY (producto_key) REFERENCES dw.dim_producto (producto_key);
ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT fk_riesgo_tiempo FOREIGN KEY (fecha_key) REFERENCES dw.dim_tiempo (fecha_key);
ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT fk_riesgo_vencimiento FOREIGN KEY (fecha_vencimiento_key) REFERENCES dw.dim_tiempo (fecha_key);
ALTER TABLE dw.hechos_riesgo_lote ADD CONSTRAINT fk_riesgo_lote_producto FOREIGN KEY (producto_key) REFERENCES dw.dim_producto (producto_key);
ALTER TABLE dw.hechos_riesgo_lote ADD CONSTRAINT fk_riesgo_lote_tiempo FOREIGN KEY (fecha_key) REFERENCES dw.dim_tiempo (fecha_key);
ALTER TABLE dw.hechos_riesgo_lote ADD CONSTRAINT fk_riesgo_lote_vencimiento FOREIGN KEY (fecha_vencimiento_key) REFERENCES dw.dim_tiempo (fecha_key);
