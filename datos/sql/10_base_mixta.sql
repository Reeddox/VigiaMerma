-- =============================================================
-- 10 · Base mixta: calendario por producto, estado del cálculo y cumplimiento de alertas
--   RF-20 (ampliado): días de anticipación propios del producto; si no tiene, los de su área.
--   RF-21 (ampliado): la VPD usa solo los días con inventario dentro de la ventana
--                     (estado completo, parcial o sin_historial).
--   RF-36 (ampliado): un producto sin historial no tiene índice ni genera alerta.
--   RF-41: cumplimiento de alertas (vista para Power BI).
-- Idempotente y solo agrega: se puede aplicar sobre una base con datos (Supabase).
-- Aquí se definen v_producto, v_riesgo y v_riesgo_actual (antes estaban en 07): usan
-- columnas que este script agrega, y CREATE OR REPLACE VIEW solo admite columnas nuevas al final.
-- =============================================================

-- ------------------------------------------------------------- staging: columnas opcionales del maestro
ALTER TABLE staging.productos
    ADD COLUMN IF NOT EXISTS ean               text,
    ADD COLUMN IF NOT EXISTS dias_anticipacion text,
    ADD COLUMN IF NOT EXISTS tipo_retiro       text,
    ADD COLUMN IF NOT EXISTS origen_dias       text,
    ADD COLUMN IF NOT EXISTS origen            text;

-- ------------------------------------------------------------- dim_producto: calendario por producto
ALTER TABLE dw.dim_producto
    ADD COLUMN IF NOT EXISTS ean                         varchar(14),
    ADD COLUMN IF NOT EXISTS dias_anticipacion_producto  smallint,
    ADD COLUMN IF NOT EXISTS tipo_retiro                 varchar(150),
    ADD COLUMN IF NOT EXISTS origen_dias                 varchar(8),
    ADD COLUMN IF NOT EXISTS origen                      varchar(8);

COMMENT ON COLUMN dw.dim_producto.dias_anticipacion IS 'Criterio de retiro vigente: días antes del vencimiento en que el producto debe salir de sala. Son los días propios del producto si los tiene; si no, los de su categoría.';
COMMENT ON COLUMN dw.dim_producto.ean IS 'Código de barras EAN del producto (texto, conserva los ceros iniciales). Opcional.';
COMMENT ON COLUMN dw.dim_producto.dias_anticipacion_producto IS 'Días de anticipación propios del producto según la tabla de retiro. Vacío: se usan los de su categoría.';
COMMENT ON COLUMN dw.dim_producto.tipo_retiro IS 'Fila de la tabla de retiro que corresponde al producto (texto). Opcional.';
COMMENT ON COLUMN dw.dim_producto.origen_dias IS 'De dónde salen los días propios: tabla (fila de la tabla de retiro) o respaldo (fila de respaldo del área).';
COMMENT ON COLUMN dw.dim_producto.origen IS 'real: producto del surtido de la sucursal; simulado: producto creado para las pruebas. Vacío si no se informó.';

DO $$
DECLARE
    restricciones constant text[][] := ARRAY[
        ['ck_dim_producto_ean',          'CHECK (ean ~ ''^[0-9]{8,14}$'')'],
        ['ck_dim_producto_dias_propios', 'CHECK (dias_anticipacion_producto BETWEEN 0 AND 60)'],
        ['ck_dim_producto_origen_dias',  'CHECK (origen_dias IN (''tabla'', ''respaldo''))'],
        ['ck_dim_producto_origen_dias_con_dias', 'CHECK (origen_dias IS NULL OR dias_anticipacion_producto IS NOT NULL)'],
        ['ck_dim_producto_origen',       'CHECK (origen IN (''real'', ''simulado''))'],
        ['ck_dim_producto_dias_vigentes', 'CHECK (dias_anticipacion_producto IS NULL '
                                          'OR dias_anticipacion = dias_anticipacion_producto)']
    ];
    i integer;
BEGIN
    FOR i IN 1 .. array_length(restricciones, 1) LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_constraint
                       WHERE conrelid = 'dw.dim_producto'::regclass AND conname = restricciones[i][1]) THEN
            EXECUTE format('ALTER TABLE dw.dim_producto ADD CONSTRAINT %I %s',
                           restricciones[i][1], restricciones[i][2]);
        END IF;
    END LOOP;
END $$;

-- ------------------------------------------------------------- hechos_riesgo: estado del cálculo
ALTER TABLE dw.hechos_riesgo
    ADD COLUMN IF NOT EXISTS estado_calculo  varchar(13) NOT NULL DEFAULT 'completo',
    ADD COLUMN IF NOT EXISTS dias_historial  smallint;
UPDATE dw.hechos_riesgo SET dias_historial = dias_vpd WHERE dias_historial IS NULL;
ALTER TABLE dw.hechos_riesgo
    ALTER COLUMN dias_historial SET NOT NULL,
    ALTER COLUMN vpd   DROP NOT NULL,
    ALTER COLUMN ur    DROP NOT NULL,
    ALTER COLUMN ir    DROP NOT NULL,
    ALTER COLUMN nivel DROP NOT NULL;

COMMENT ON COLUMN dw.hechos_riesgo.estado_calculo IS 'completo: hubo inventario los n días de la ventana; parcial: menos de n (la VPD usa los días disponibles); sin_historial: ninguno (sin VPD, DC, UR, IR ni nivel, y sin alerta).';
COMMENT ON COLUMN dw.hechos_riesgo.dias_historial IS 'Días de la ventana de la VPD en que el producto tiene registro de inventario (0 a n).';
COMMENT ON COLUMN dw.hechos_riesgo.vpd IS 'VPD: ventas de los días con inventario dentro de los últimos n días cerrados / esos días. Vacío si no hay historial.';
COMMENT ON COLUMN dw.hechos_riesgo.dc IS 'DC: stock / VPD. Vacío si la VPD es 0 o no hay historial.';
COMMENT ON COLUMN dw.hechos_riesgo.ur IS 'UR: suma de las unidades en riesgo de sus lotes (reparto FEFO). Con un lote: máx(0; stock − VPD × máx(DHR; 0)). Vacío si no hay historial.';
COMMENT ON COLUMN dw.hechos_riesgo.ir IS 'IR: UR / stock, entre 0 y 1 (0 si no hay stock). Vacío si no hay historial.';
COMMENT ON COLUMN dw.hechos_riesgo.nivel IS 'Clasificación: bajo (IR < umbral medio), medio, alto (IR ≥ umbral alto). Vacío si no hay historial.';

DO $$
DECLARE
    restricciones constant text[][] := ARRAY[
        ['ck_riesgo_estado',     'CHECK (estado_calculo IN (''completo'', ''parcial'', ''sin_historial''))'],
        ['ck_riesgo_historial',  'CHECK (dias_historial BETWEEN 0 AND dias_vpd AND estado_calculo = '
                                 'CASE WHEN dias_historial = 0 THEN ''sin_historial'' '
                                 'WHEN dias_historial < dias_vpd THEN ''parcial'' ELSE ''completo'' END)'],
        -- Solo un producto sin historial puede dejar los indicadores vacíos, y entonces todos lo están.
        ['ck_riesgo_sin_historial', 'CHECK (CASE WHEN estado_calculo = ''sin_historial'' '
                                    'THEN vpd IS NULL AND dc IS NULL AND ur IS NULL AND ir IS NULL AND nivel IS NULL '
                                    'ELSE vpd IS NOT NULL AND ur IS NOT NULL AND ir IS NOT NULL AND nivel IS NOT NULL END)']
    ];
    i integer;
BEGIN
    FOR i IN 1 .. array_length(restricciones, 1) LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_constraint
                       WHERE conrelid = 'dw.hechos_riesgo'::regclass AND conname = restricciones[i][1]) THEN
            EXECUTE format('ALTER TABLE dw.hechos_riesgo ADD CONSTRAINT %I %s',
                           restricciones[i][1], restricciones[i][2]);
        END IF;
    END LOOP;
END $$;

-- ------------------------------------------------------------- vistas de producto y riesgo
-- Producto con su categoría, criterio de retiro vigente, n de la VPD y umbrales (RF-15, RF-20)
CREATE OR REPLACE VIEW dw.v_producto AS
SELECT p.producto_key, p.sku, p.descripcion, p.marca, p.unidad_medida, p.costo_unitario,
       p.categoria_codigo, p.categoria_nombre AS categoria,
       coalesce(p.dias_anticipacion_producto, c.dias_anticipacion, p.dias_anticipacion) AS dias_anticipacion,
       coalesce(c.dias_vpd, 7) AS dias_vpd,
       coalesce(u.umbral_medio, 0.25) AS umbral_medio,
       coalesce(u.umbral_alto, 0.50) AS umbral_alto,
       p.activo,
       p.ean, p.tipo_retiro,
       CASE WHEN p.dias_anticipacion_producto IS NOT NULL THEN p.origen_dias ELSE 'area' END AS origen_dias,
       p.origen,
       p.dias_anticipacion_producto,
       c.dias_anticipacion AS dias_anticipacion_area
FROM dw.dim_producto p
LEFT JOIN app.categoria c     ON c.codigo = p.categoria_codigo
LEFT JOIN app.umbral_riesgo u ON u.categoria_id = c.categoria_id;

-- Indicadores de riesgo con fechas legibles (todas las fechas de cálculo). Solo los productos
-- con índice: los que no tienen historial quedan en dw.hechos_riesgo, sin nivel.
CREATE OR REPLACE VIEW dw.v_riesgo AS
SELECT r.fecha_key, t.fecha AS fecha_calculo, r.producto_key,
       p.sku, p.descripcion, p.categoria_codigo, p.categoria_nombre AS categoria, p.unidad_medida,
       r.stock, r.lotes, tv.fecha AS fecha_vencimiento, r.dias_hasta_vencimiento, r.dias_anticipacion,
       r.dhr, r.vpd, r.dias_vpd, r.dc, r.ur, r.ir, r.nivel, r.umbral_medio, r.umbral_alto,
       r.fecha_calculo AS calculado_en,
       r.estado_calculo, r.dias_historial
FROM dw.hechos_riesgo r
JOIN dw.dim_producto p     ON p.producto_key = r.producto_key
JOIN dw.dim_tiempo t       ON t.fecha_key = r.fecha_key
LEFT JOIN dw.dim_tiempo tv ON tv.fecha_key = r.fecha_vencimiento_key
WHERE r.nivel IS NOT NULL;

-- Último cálculo, ordenado de mayor a menor riesgo (RF-27, RF-29)
CREATE OR REPLACE VIEW dw.v_riesgo_actual AS
SELECT * FROM dw.v_riesgo
WHERE fecha_key = (SELECT max(fecha_key) FROM dw.hechos_riesgo)
ORDER BY ir DESC, dhr ASC NULLS LAST, ur DESC;

-- ------------------------------------------------------------- hora de atención de la alerta
ALTER TABLE app.alerta ADD COLUMN IF NOT EXISTS atendida_en timestamptz;
COMMENT ON COLUMN app.alerta.atendida_en IS 'Fecha y hora en que la alerta pasó a atendida (la registra un trigger si no se informa).';
UPDATE app.alerta SET atendida_en = actualizada_en WHERE estado = 'atendida' AND atendida_en IS NULL;

CREATE OR REPLACE FUNCTION app.registrar_atendida_en() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.estado <> 'atendida' THEN
        NEW.atendida_en := NULL;                       -- solo una alerta atendida tiene hora de atención
    ELSIF TG_OP = 'UPDATE' AND OLD.estado = 'atendida' THEN
        NEW.atendida_en := coalesce(NEW.atendida_en, OLD.atendida_en, NEW.actualizada_en);  -- se conserva
    ELSIF NEW.atendida_en IS NULL THEN
        NEW.atendida_en := now();                      -- pasa a atendida: se registra la hora
    END IF;
    RETURN NEW;
END $$;
COMMENT ON FUNCTION app.registrar_atendida_en() IS 'Registra en app.alerta.atendida_en el momento en que la alerta pasa a atendida (RF-41).';

DROP TRIGGER IF EXISTS tg_alerta_atendida_en ON app.alerta;
CREATE TRIGGER tg_alerta_atendida_en BEFORE INSERT OR UPDATE ON app.alerta
    FOR EACH ROW EXECUTE FUNCTION app.registrar_atendida_en();

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint
                   WHERE conrelid = 'app.alerta'::regclass AND conname = 'ck_alerta_atendida_en') THEN
        ALTER TABLE app.alerta ADD CONSTRAINT ck_alerta_atendida_en
            CHECK ((estado = 'atendida') = (atendida_en IS NOT NULL));
    END IF;
END $$;

-- ------------------------------------------------------------- cumplimiento de alertas (RF-41)
-- Una fila por alerta. resultado:
--   atendida     se atendió (si es automática, antes del cálculo siguiente);
--   no_atendida  automática sin atender (o atendida tarde) cuando ya existe un cálculo posterior;
--   abierta      aún se puede atender (la del último cálculo, o una de la jefatura sin atender).
CREATE OR REPLACE VIEW app.v_cumplimiento_alertas AS
WITH base AS (
    SELECT a.*,
           (SELECT min(r.fecha_calculo) FROM dw.hechos_riesgo r WHERE r.fecha_key > a.fecha_key)
               AS siguiente_calculo_en
    FROM app.alerta a
)
SELECT b.alerta_id, b.fecha_key, t.fecha AS fecha_alerta, b.producto_key, p.sku, p.descripcion,
       p.categoria_codigo AS area, p.categoria_nombre AS area_nombre, p.origen AS origen_producto,
       b.origen, b.instruccion, b.lote, b.estado,
       CASE WHEN b.estado = 'atendida'
                 AND (b.origen <> 'automatica' OR b.siguiente_calculo_en IS NULL
                      OR b.atendida_en <= b.siguiente_calculo_en) THEN 'atendida'
            WHEN b.origen = 'automatica' AND b.siguiente_calculo_en IS NOT NULL THEN 'no_atendida'
            ELSE 'abierta' END AS resultado,
       b.accion, b.unidades_accion, b.unidades_riesgo, b.indice_riesgo,
       b.creada_en, b.enviada_en, b.atendida_en, b.siguiente_calculo_en,
       b.usuario_id AS atendida_por,
       round((extract(epoch FROM b.atendida_en - coalesce(b.enviada_en, b.creada_en)) / 60)::numeric, 1)
           AS minutos_respuesta
FROM base b
JOIN dw.dim_producto p ON p.producto_key = b.producto_key
JOIN dw.dim_tiempo t   ON t.fecha_key = b.fecha_key;
COMMENT ON VIEW app.v_cumplimiento_alertas IS 'RF-41: una fila por alerta con su resultado (atendida, no_atendida o abierta), la acción y los minutos de respuesta (desde que se creó o se envió la instrucción hasta que se atendió).';
