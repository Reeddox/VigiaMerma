-- =============================================================
-- 05 · Esquema staging: copia fiel de los archivos (todo texto)
-- Cada fila guarda la ejecución, el archivo y el número de fila de origen.
-- =============================================================
CREATE TABLE IF NOT EXISTS staging.calendario_retiro (
    ejecucion_id integer, archivo varchar(255), fila integer,
    categoria text, dias_anticipacion text
);
CREATE TABLE IF NOT EXISTS staging.productos (
    ejecucion_id integer, archivo varchar(255), fila integer,
    sku text, descripcion text, categoria text, marca text, unidad_medida text, costo_unitario text
);
CREATE TABLE IF NOT EXISTS staging.stock (
    ejecucion_id integer, archivo varchar(255), fila integer,
    fecha text, sku text, lote text, stock text, fecha_vencimiento text
);
ALTER TABLE staging.stock ADD COLUMN IF NOT EXISTS lote text;
CREATE TABLE IF NOT EXISTS staging.ventas (
    ejecucion_id integer, archivo varchar(255), fila integer,
    fecha text, sku text, unidades text
);
CREATE TABLE IF NOT EXISTS staging.merma (
    ejecucion_id integer, archivo varchar(255), fila integer,
    folio text, fecha text, sku text, cantidad text, motivo text
);
