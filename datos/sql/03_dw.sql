-- =============================================================
-- 03 · Esquema dw — Data warehouse (modelo en estrella)
--
-- Constelación de hechos que comparten las dimensiones conformadas de tiempo y producto.
--
-- Dimensiones                 Hechos (grano)
--   dim_tiempo                  hechos_inventario  : stock por producto, día y lote (snapshot diario)
--   dim_producto (SCD tipo 1)   hechos_ventas      : unidades vendidas por producto y día
--   dim_motivo                  hechos_merma       : un registro de merma (transacción, folio)
--                               hechos_riesgo      : indicadores de riesgo por producto y fecha de cálculo
--                               hechos_riesgo_lote : unidades en riesgo por lote y fecha de cálculo
--
-- Los hechos tienen granos distintos: para combinarlos se agregan primero al grano común
-- (producto × día) y luego se unen (drill-across). Ver la vista dw.v_producto_dia.
--
-- Convenciones
--   * Llaves sustitutas terminadas en _key. Las tablas de hechos de grano producto-día
--     usan como PK la combinación de sus dimensiones (relaciones identificantes).
--   * dim_tiempo cumple dos roles: fecha del hecho y fecha de vencimiento.
--   * Restricciones con nombre: pk_, fk_, uq_, ck_. Índices: ix_.
--   * Cantidades numeric(12,3) (admite kilos). Montos en pesos chilenos como enteros.
--   * El esquema dw no depende de otros esquemas: es autocontenido.
-- =============================================================

-- -------------------------------------------------------------
-- Dimensión tiempo (RF-16)
-- -------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dw.dim_tiempo (
    fecha_key         integer      NOT NULL,
    fecha             date         NOT NULL,
    dia               smallint     NOT NULL,
    dia_semana        smallint     NOT NULL,
    nombre_dia        varchar(10)  NOT NULL,
    semana_iso        smallint     NOT NULL,
    anio_iso          smallint     NOT NULL,
    mes               smallint     NOT NULL,
    nombre_mes        varchar(10)  NOT NULL,
    trimestre         smallint     NOT NULL,
    anio              smallint     NOT NULL,
    anio_mes          char(7)      NOT NULL,
    es_fin_de_semana  boolean      NOT NULL,
    CONSTRAINT pk_dim_tiempo PRIMARY KEY (fecha_key),
    CONSTRAINT uq_dim_tiempo_fecha UNIQUE (fecha),
    CONSTRAINT ck_dim_tiempo_key CHECK (fecha_key = anio * 10000 + mes * 100 + dia),
    CONSTRAINT ck_dim_tiempo_dia CHECK (dia BETWEEN 1 AND 31),
    CONSTRAINT ck_dim_tiempo_dia_semana CHECK (dia_semana BETWEEN 1 AND 7),
    CONSTRAINT ck_dim_tiempo_semana CHECK (semana_iso BETWEEN 1 AND 53),
    CONSTRAINT ck_dim_tiempo_mes CHECK (mes BETWEEN 1 AND 12),
    CONSTRAINT ck_dim_tiempo_trimestre CHECK (trimestre BETWEEN 1 AND 4),
    CONSTRAINT ck_dim_tiempo_anio CHECK (anio BETWEEN 2000 AND 2100),
    CONSTRAINT ck_dim_tiempo_anio_mes CHECK (anio_mes ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    CONSTRAINT ck_dim_tiempo_fin_semana CHECK (es_fin_de_semana = (dia_semana IN (6, 7)))
);
COMMENT ON TABLE  dw.dim_tiempo IS 'Dimensión tiempo: un registro por día calendario. Cumple dos roles: fecha del hecho y fecha de vencimiento.';
COMMENT ON COLUMN dw.dim_tiempo.fecha_key IS 'Llave de la fecha en formato AAAAMMDD (ej.: 20261027).';
COMMENT ON COLUMN dw.dim_tiempo.fecha IS 'Fecha calendario.';
COMMENT ON COLUMN dw.dim_tiempo.dia IS 'Día del mes (1 a 31).';
COMMENT ON COLUMN dw.dim_tiempo.dia_semana IS 'Día de la semana ISO: 1 = lunes … 7 = domingo.';
COMMENT ON COLUMN dw.dim_tiempo.nombre_dia IS 'Nombre del día en español (lunes … domingo).';
COMMENT ON COLUMN dw.dim_tiempo.semana_iso IS 'Número de semana ISO 8601 (1 a 53).';
COMMENT ON COLUMN dw.dim_tiempo.anio_iso IS 'Año al que pertenece la semana ISO (puede diferir del año calendario a fin o inicio de año).';
COMMENT ON COLUMN dw.dim_tiempo.mes IS 'Mes del año (1 a 12).';
COMMENT ON COLUMN dw.dim_tiempo.nombre_mes IS 'Nombre del mes en español.';
COMMENT ON COLUMN dw.dim_tiempo.trimestre IS 'Trimestre del año (1 a 4).';
COMMENT ON COLUMN dw.dim_tiempo.anio IS 'Año calendario.';
COMMENT ON COLUMN dw.dim_tiempo.anio_mes IS 'Año y mes en formato AAAA-MM, para agrupar y ordenar por mes.';
COMMENT ON COLUMN dw.dim_tiempo.es_fin_de_semana IS 'Verdadero si es sábado o domingo.';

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
COMMENT ON FUNCTION dw.asegurar_dim_tiempo(date, date) IS 'Agrega a dim_tiempo los días del rango que falten. La usa el ETL antes de cargar hechos.';

SELECT dw.asegurar_dim_tiempo(DATE '2024-01-01', DATE '2030-12-31');

-- -------------------------------------------------------------
-- Dimensión producto (RF-15) · SCD tipo 1: los cambios sobrescriben
-- -------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dw.dim_producto (
    producto_key         integer      GENERATED BY DEFAULT AS IDENTITY,
    sku                  varchar(20)  NOT NULL,
    descripcion          varchar(150) NOT NULL,
    marca                varchar(80),
    unidad_medida        char(2)      NOT NULL DEFAULT 'UN',
    costo_unitario       integer,
    categoria_codigo     varchar(40)  NOT NULL,
    categoria_nombre     varchar(80)  NOT NULL,
    dias_anticipacion    smallint     NOT NULL,
    activo               boolean      NOT NULL DEFAULT true,
    fecha_alta           timestamptz  NOT NULL DEFAULT now(),
    fecha_actualizacion  timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT pk_dim_producto PRIMARY KEY (producto_key),
    CONSTRAINT uq_dim_producto_sku UNIQUE (sku),
    CONSTRAINT ck_dim_producto_sku CHECK (sku ~ '^[0-9A-Z-]{3,20}$'),
    CONSTRAINT ck_dim_producto_unidad CHECK (unidad_medida IN ('UN', 'KG')),
    CONSTRAINT ck_dim_producto_costo CHECK (costo_unitario >= 0),
    CONSTRAINT ck_dim_producto_categoria CHECK (categoria_codigo ~ '^[a-z0-9_]+$'),
    CONSTRAINT ck_dim_producto_anticipacion CHECK (dias_anticipacion BETWEEN 0 AND 60),
    CONSTRAINT ck_dim_producto_fechas CHECK (fecha_actualizacion >= fecha_alta)
);
CREATE INDEX IF NOT EXISTS ix_dim_producto_categoria ON dw.dim_producto (categoria_codigo);
COMMENT ON TABLE  dw.dim_producto IS 'Dimensión producto: un registro por SKU perecible, con su categoría y criterio de retiro. SCD tipo 1 (se sobrescribe).';
COMMENT ON COLUMN dw.dim_producto.producto_key IS 'Llave sustituta del producto (autoincremental).';
COMMENT ON COLUMN dw.dim_producto.sku IS 'Código del producto en la sucursal (llave de negocio). Mayúsculas, dígitos y guion.';
COMMENT ON COLUMN dw.dim_producto.descripcion IS 'Nombre comercial del producto.';
COMMENT ON COLUMN dw.dim_producto.marca IS 'Marca del producto (opcional).';
COMMENT ON COLUMN dw.dim_producto.unidad_medida IS 'Unidad de venta: UN = unidades, KG = kilogramos.';
COMMENT ON COLUMN dw.dim_producto.costo_unitario IS 'Costo por unidad de medida, en pesos chilenos (sin decimales).';
COMMENT ON COLUMN dw.dim_producto.categoria_codigo IS 'Código de la categoría (ej.: lacteos). Llave de negocio para unir con la configuración de la aplicación.';
COMMENT ON COLUMN dw.dim_producto.categoria_nombre IS 'Nombre de la categoría para reportes (ej.: Lácteos).';
COMMENT ON COLUMN dw.dim_producto.dias_anticipacion IS 'Criterio de retiro: días antes del vencimiento en que el producto debe salir de sala, según el calendario de su categoría.';
COMMENT ON COLUMN dw.dim_producto.activo IS 'Falso si el producto ya no se comercializa; se conserva por la historia.';
COMMENT ON COLUMN dw.dim_producto.fecha_alta IS 'Fecha y hora en que el producto se incorporó al DW.';
COMMENT ON COLUMN dw.dim_producto.fecha_actualizacion IS 'Fecha y hora de la última modificación de sus atributos.';

-- -------------------------------------------------------------
-- Dimensión motivo de merma
-- -------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dw.dim_motivo (
    motivo_key     smallint     GENERATED BY DEFAULT AS IDENTITY,
    codigo         varchar(30)  NOT NULL,
    descripcion    varchar(100) NOT NULL,
    es_prevenible  boolean      NOT NULL DEFAULT true,
    CONSTRAINT pk_dim_motivo PRIMARY KEY (motivo_key),
    CONSTRAINT uq_dim_motivo_codigo UNIQUE (codigo),
    CONSTRAINT ck_dim_motivo_codigo CHECK (codigo ~ '^[a-z_]+$')
);
COMMENT ON TABLE  dw.dim_motivo IS 'Dimensión motivo de merma (vencimiento, retiro por calendario, deterioro, etc.).';
COMMENT ON COLUMN dw.dim_motivo.motivo_key IS 'Llave sustituta del motivo (autoincremental).';
COMMENT ON COLUMN dw.dim_motivo.codigo IS 'Código del motivo (llave de negocio), en minúsculas.';
COMMENT ON COLUMN dw.dim_motivo.descripcion IS 'Descripción del motivo para reportes.';
COMMENT ON COLUMN dw.dim_motivo.es_prevenible IS 'Verdadero si la merma por este motivo se puede evitar con gestión preventiva.';

-- -------------------------------------------------------------
-- Hechos: inventario (RF-17) · grano: producto × día × lote (snapshot al cierre)
-- -------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dw.hechos_inventario (
    fecha_key              integer       NOT NULL,
    producto_key           integer       NOT NULL,
    lote                   varchar(30)   NOT NULL,
    fecha_vencimiento_key  integer,
    stock                  numeric(12,3) NOT NULL,
    ejecucion_id           integer,
    fecha_carga            timestamptz   NOT NULL DEFAULT now(),
    CONSTRAINT pk_hechos_inventario PRIMARY KEY (fecha_key, producto_key, lote),
    CONSTRAINT fk_inventario_tiempo FOREIGN KEY (fecha_key) REFERENCES dw.dim_tiempo (fecha_key),
    CONSTRAINT fk_inventario_producto FOREIGN KEY (producto_key) REFERENCES dw.dim_producto (producto_key),
    CONSTRAINT fk_inventario_vencimiento FOREIGN KEY (fecha_vencimiento_key) REFERENCES dw.dim_tiempo (fecha_key),
    CONSTRAINT ck_inventario_stock CHECK (stock >= 0),
    CONSTRAINT ck_inventario_vencimiento CHECK (stock = 0 OR fecha_vencimiento_key IS NOT NULL),
    CONSTRAINT ck_inventario_lote CHECK (lote ~ '^[0-9A-Z._/-]{1,30}$')
);
CREATE INDEX IF NOT EXISTS ix_inventario_producto ON dw.hechos_inventario (producto_key, fecha_key);
COMMENT ON TABLE  dw.hechos_inventario IS 'Hechos de inventario: stock de cada lote de cada producto al cierre de cada día (snapshot periódico).';
COMMENT ON COLUMN dw.hechos_inventario.fecha_key IS 'Día del cierre de inventario (rol: fecha del hecho).';
COMMENT ON COLUMN dw.hechos_inventario.producto_key IS 'Producto inventariado.';
COMMENT ON COLUMN dw.hechos_inventario.lote IS 'Lote (dimensión degenerada). Si la fuente no lo informa: V + fecha de vencimiento (AAAAMMDD); SIN-STOCK si el producto no tiene stock.';
COMMENT ON COLUMN dw.hechos_inventario.fecha_vencimiento_key IS 'Vencimiento del lote (rol: fecha de vencimiento). Vacío solo si el stock es 0.';
COMMENT ON COLUMN dw.hechos_inventario.stock IS 'Stock del lote al cierre, en la unidad de medida del producto. Semiaditivo: se suma entre lotes y productos, no entre días.';
COMMENT ON COLUMN dw.hechos_inventario.ejecucion_id IS 'Ejecución del ETL que cargó el registro (trazabilidad; ver app.etl_ejecucion).';
COMMENT ON COLUMN dw.hechos_inventario.fecha_carga IS 'Fecha y hora de carga del registro.';

-- -------------------------------------------------------------
-- Hechos: ventas (RF-18) · grano: producto × día
-- -------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dw.hechos_ventas (
    fecha_key     integer       NOT NULL,
    producto_key  integer       NOT NULL,
    unidades      numeric(12,3) NOT NULL,
    ejecucion_id  integer,
    fecha_carga   timestamptz   NOT NULL DEFAULT now(),
    CONSTRAINT pk_hechos_ventas PRIMARY KEY (fecha_key, producto_key),
    CONSTRAINT fk_ventas_tiempo FOREIGN KEY (fecha_key) REFERENCES dw.dim_tiempo (fecha_key),
    CONSTRAINT fk_ventas_producto FOREIGN KEY (producto_key) REFERENCES dw.dim_producto (producto_key),
    CONSTRAINT ck_ventas_unidades CHECK (unidades >= 0)
);
CREATE INDEX IF NOT EXISTS ix_ventas_producto ON dw.hechos_ventas (producto_key, fecha_key);
COMMENT ON TABLE  dw.hechos_ventas IS 'Hechos de ventas: unidades vendidas de cada producto en cada día. Un día sin registro equivale a 0.';
COMMENT ON COLUMN dw.hechos_ventas.fecha_key IS 'Día de la venta.';
COMMENT ON COLUMN dw.hechos_ventas.producto_key IS 'Producto vendido.';
COMMENT ON COLUMN dw.hechos_ventas.unidades IS 'Unidades (o kilos) vendidas en el día. Aditivo.';
COMMENT ON COLUMN dw.hechos_ventas.ejecucion_id IS 'Ejecución del ETL que cargó el registro (trazabilidad; ver app.etl_ejecucion).';
COMMENT ON COLUMN dw.hechos_ventas.fecha_carga IS 'Fecha y hora de carga del registro.';

-- -------------------------------------------------------------
-- Hechos: merma (RF-19) · grano: un registro de merma (folio)
-- -------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dw.hechos_merma (
    merma_key     bigint        GENERATED BY DEFAULT AS IDENTITY,
    folio         varchar(30)   NOT NULL,
    fecha_key     integer       NOT NULL,
    producto_key  integer       NOT NULL,
    motivo_key    smallint      NOT NULL,
    cantidad      numeric(12,3) NOT NULL,
    costo_total   bigint,
    ejecucion_id  integer,
    fecha_carga   timestamptz   NOT NULL DEFAULT now(),
    CONSTRAINT pk_hechos_merma PRIMARY KEY (merma_key),
    CONSTRAINT uq_hechos_merma_folio UNIQUE (folio),
    CONSTRAINT fk_merma_tiempo FOREIGN KEY (fecha_key) REFERENCES dw.dim_tiempo (fecha_key),
    CONSTRAINT fk_merma_producto FOREIGN KEY (producto_key) REFERENCES dw.dim_producto (producto_key),
    CONSTRAINT fk_merma_motivo FOREIGN KEY (motivo_key) REFERENCES dw.dim_motivo (motivo_key),
    CONSTRAINT ck_merma_cantidad CHECK (cantidad > 0),
    CONSTRAINT ck_merma_costo CHECK (costo_total >= 0)
);
CREATE INDEX IF NOT EXISTS ix_merma_producto ON dw.hechos_merma (producto_key, fecha_key);
CREATE INDEX IF NOT EXISTS ix_merma_fecha ON dw.hechos_merma (fecha_key);
COMMENT ON TABLE  dw.hechos_merma IS 'Hechos de merma: cada registro de merma informado por la sucursal (hecho transaccional).';
COMMENT ON COLUMN dw.hechos_merma.merma_key IS 'Llave sustituta del registro de merma (autoincremental).';
COMMENT ON COLUMN dw.hechos_merma.folio IS 'Folio del registro en la sucursal (dimensión degenerada). Evita cargar dos veces la misma merma.';
COMMENT ON COLUMN dw.hechos_merma.fecha_key IS 'Día en que se registró la merma.';
COMMENT ON COLUMN dw.hechos_merma.producto_key IS 'Producto mermado.';
COMMENT ON COLUMN dw.hechos_merma.motivo_key IS 'Motivo de la merma.';
COMMENT ON COLUMN dw.hechos_merma.cantidad IS 'Unidades (o kilos) mermadas. Aditivo.';
COMMENT ON COLUMN dw.hechos_merma.costo_total IS 'Costo de la merma en pesos chilenos: cantidad × costo unitario vigente al cargar. Aditivo.';
COMMENT ON COLUMN dw.hechos_merma.ejecucion_id IS 'Ejecución del ETL que cargó el registro (trazabilidad; ver app.etl_ejecucion).';
COMMENT ON COLUMN dw.hechos_merma.fecha_carga IS 'Fecha y hora de carga del registro.';

-- -------------------------------------------------------------
-- Hechos: riesgo (RF-20 a RF-27) · grano: producto × fecha de cálculo
-- Indicadores precalculados por el ETL para que la app y Power BI solo consulten.
-- -------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dw.hechos_riesgo (
    fecha_key               integer       NOT NULL,
    producto_key            integer       NOT NULL,
    fecha_vencimiento_key   integer,
    stock                   numeric(12,3) NOT NULL,
    lotes                   smallint      NOT NULL,
    dias_anticipacion       smallint      NOT NULL,
    dias_vpd                smallint      NOT NULL,
    vpd                     numeric(12,3) NOT NULL,
    dias_hasta_vencimiento  integer,
    dhr                     integer,
    dc                      numeric(12,2),
    ur                      numeric(12,3) NOT NULL,
    ir                      numeric(5,4)  NOT NULL,
    nivel                   varchar(5)    NOT NULL,
    umbral_medio            numeric(4,3)  NOT NULL,
    umbral_alto             numeric(4,3)  NOT NULL,
    ejecucion_id            integer,
    fecha_calculo           timestamptz   NOT NULL DEFAULT now(),
    CONSTRAINT pk_hechos_riesgo PRIMARY KEY (fecha_key, producto_key),
    CONSTRAINT fk_riesgo_tiempo FOREIGN KEY (fecha_key) REFERENCES dw.dim_tiempo (fecha_key),
    CONSTRAINT fk_riesgo_producto FOREIGN KEY (producto_key) REFERENCES dw.dim_producto (producto_key),
    CONSTRAINT fk_riesgo_vencimiento FOREIGN KEY (fecha_vencimiento_key) REFERENCES dw.dim_tiempo (fecha_key),
    CONSTRAINT ck_riesgo_stock CHECK (stock >= 0),
    CONSTRAINT ck_riesgo_lotes CHECK (lotes >= 0 AND (stock = 0) = (lotes = 0)),
    CONSTRAINT ck_riesgo_anticipacion CHECK (dias_anticipacion BETWEEN 0 AND 60),
    CONSTRAINT ck_riesgo_dias_vpd CHECK (dias_vpd BETWEEN 1 AND 90),
    CONSTRAINT ck_riesgo_vpd CHECK (vpd >= 0),
    CONSTRAINT ck_riesgo_dc CHECK ((vpd = 0 AND dc IS NULL) OR (vpd > 0 AND dc >= 0)),
    CONSTRAINT ck_riesgo_dhr CHECK ((fecha_vencimiento_key IS NULL) = (dhr IS NULL)),
    CONSTRAINT ck_riesgo_ur CHECK (ur >= 0 AND ur <= stock),
    CONSTRAINT ck_riesgo_ir CHECK (ir BETWEEN 0 AND 1),
    CONSTRAINT ck_riesgo_umbrales CHECK (umbral_medio > 0 AND umbral_medio < umbral_alto AND umbral_alto <= 1),
    CONSTRAINT ck_riesgo_nivel CHECK (nivel = CASE WHEN ir >= umbral_alto THEN 'alto'
                                                   WHEN ir >= umbral_medio THEN 'medio'
                                                   ELSE 'bajo' END)
);
CREATE INDEX IF NOT EXISTS ix_riesgo_nivel ON dw.hechos_riesgo (fecha_key, nivel, ir DESC);
CREATE INDEX IF NOT EXISTS ix_riesgo_producto ON dw.hechos_riesgo (producto_key, fecha_key);
COMMENT ON TABLE  dw.hechos_riesgo IS 'Hechos de riesgo: indicadores del índice de riesgo de merma de cada producto en cada fecha de cálculo (snapshot periódico).';
COMMENT ON COLUMN dw.hechos_riesgo.fecha_key IS 'Fecha de cálculo ("fecha actual" de la fórmula): día en que se usa el listado.';
COMMENT ON COLUMN dw.hechos_riesgo.producto_key IS 'Producto evaluado.';
COMMENT ON COLUMN dw.hechos_riesgo.fecha_vencimiento_key IS 'Vencimiento del lote que vence primero (rol: fecha de vencimiento). Vacío si no hay stock.';
COMMENT ON COLUMN dw.hechos_riesgo.stock IS 'Stock total (suma de lotes) del último cierre anterior a la fecha de cálculo.';
COMMENT ON COLUMN dw.hechos_riesgo.lotes IS 'Cantidad de lotes con stock considerados en el cálculo.';
COMMENT ON COLUMN dw.hechos_riesgo.dias_anticipacion IS 'Días de anticipación de la categoría usados en el cálculo.';
COMMENT ON COLUMN dw.hechos_riesgo.dias_vpd IS 'n: cantidad de días usados para la venta promedio diaria.';
COMMENT ON COLUMN dw.hechos_riesgo.vpd IS 'VPD: ventas de los últimos n días cerrados / n.';
COMMENT ON COLUMN dw.hechos_riesgo.dias_hasta_vencimiento IS 'Días restantes de vida útil: vencimiento − fecha de cálculo.';
COMMENT ON COLUMN dw.hechos_riesgo.dhr IS 'DHR del lote que vence primero: vencimiento − días de anticipación − fecha de cálculo. Negativo si ya pasó la fecha de retiro.';
COMMENT ON COLUMN dw.hechos_riesgo.dc IS 'DC: stock / VPD. Vacío si la VPD es 0.';
COMMENT ON COLUMN dw.hechos_riesgo.ur IS 'UR: suma de las unidades en riesgo de sus lotes (reparto FEFO). Con un lote: máx(0; stock − VPD × máx(DHR; 0)).';
COMMENT ON COLUMN dw.hechos_riesgo.ir IS 'IR: UR / stock, entre 0 y 1 (0 si no hay stock).';
COMMENT ON COLUMN dw.hechos_riesgo.nivel IS 'Clasificación: bajo (IR < umbral medio), medio, alto (IR ≥ umbral alto).';
COMMENT ON COLUMN dw.hechos_riesgo.umbral_medio IS 'Umbral medio de la categoría vigente al calcular.';
COMMENT ON COLUMN dw.hechos_riesgo.umbral_alto IS 'Umbral alto de la categoría vigente al calcular.';
COMMENT ON COLUMN dw.hechos_riesgo.ejecucion_id IS 'Ejecución del ETL que hizo el cálculo (trazabilidad; ver app.etl_ejecucion). Vacío si se recalculó a mano.';
COMMENT ON COLUMN dw.hechos_riesgo.fecha_calculo IS 'Fecha y hora en que se calculó el registro.';

-- -------------------------------------------------------------
-- Hechos: riesgo por lote · grano: producto × lote × fecha de cálculo
-- Detalle de hechos_riesgo: cuántas unidades de cada lote alcanzan a venderse
-- antes de su retiro (salida FEFO) y cuántas habrá que retirar.
-- -------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dw.hechos_riesgo_lote (
    fecha_key              integer       NOT NULL,
    producto_key           integer       NOT NULL,
    lote                   varchar(30)   NOT NULL,
    fecha_vencimiento_key  integer       NOT NULL,
    stock                  numeric(12,3) NOT NULL,
    dhr                    integer       NOT NULL,
    unidades_vendibles     numeric(12,3) NOT NULL,
    ur                     numeric(12,3) NOT NULL,
    ejecucion_id           integer,
    fecha_calculo          timestamptz   NOT NULL DEFAULT now(),
    CONSTRAINT pk_hechos_riesgo_lote PRIMARY KEY (fecha_key, producto_key, lote),
    CONSTRAINT fk_riesgo_lote_tiempo FOREIGN KEY (fecha_key) REFERENCES dw.dim_tiempo (fecha_key),
    CONSTRAINT fk_riesgo_lote_producto FOREIGN KEY (producto_key) REFERENCES dw.dim_producto (producto_key),
    CONSTRAINT fk_riesgo_lote_vencimiento FOREIGN KEY (fecha_vencimiento_key) REFERENCES dw.dim_tiempo (fecha_key),
    CONSTRAINT ck_riesgo_lote_stock CHECK (stock > 0),
    CONSTRAINT ck_riesgo_lote_vendibles CHECK (unidades_vendibles >= 0),
    CONSTRAINT ck_riesgo_lote_ur CHECK (ur >= 0),
    CONSTRAINT ck_riesgo_lote_cuadre CHECK (unidades_vendibles + ur = stock),
    CONSTRAINT ck_riesgo_lote_codigo CHECK (lote ~ '^[0-9A-Z._/-]{1,30}$')
);
CREATE INDEX IF NOT EXISTS ix_riesgo_lote_producto ON dw.hechos_riesgo_lote (producto_key, fecha_key);
COMMENT ON TABLE  dw.hechos_riesgo_lote IS 'Hechos de riesgo por lote: reparto FEFO de la venta esperada entre los lotes de cada producto y unidades de cada lote que habrá que retirar.';
COMMENT ON COLUMN dw.hechos_riesgo_lote.fecha_key IS 'Fecha de cálculo (misma que en hechos_riesgo).';
COMMENT ON COLUMN dw.hechos_riesgo_lote.producto_key IS 'Producto al que pertenece el lote.';
COMMENT ON COLUMN dw.hechos_riesgo_lote.lote IS 'Lote evaluado (dimensión degenerada, igual que en hechos_inventario).';
COMMENT ON COLUMN dw.hechos_riesgo_lote.fecha_vencimiento_key IS 'Vencimiento del lote (rol: fecha de vencimiento).';
COMMENT ON COLUMN dw.hechos_riesgo_lote.stock IS 'Stock del lote en el último cierre.';
COMMENT ON COLUMN dw.hechos_riesgo_lote.dhr IS 'Días hasta el retiro del lote: vencimiento − días de anticipación − fecha de cálculo.';
COMMENT ON COLUMN dw.hechos_riesgo_lote.unidades_vendibles IS 'Unidades del lote que se alcanzan a vender antes de su retiro, asignando la demanda primero a los lotes que vencen antes (FEFO).';
COMMENT ON COLUMN dw.hechos_riesgo_lote.ur IS 'Unidades del lote que habrá que retirar si no se actúa: stock − unidades vendibles.';
COMMENT ON COLUMN dw.hechos_riesgo_lote.ejecucion_id IS 'Ejecución del ETL que hizo el cálculo (trazabilidad; ver app.etl_ejecucion).';
COMMENT ON COLUMN dw.hechos_riesgo_lote.fecha_calculo IS 'Fecha y hora en que se calculó el registro.';
