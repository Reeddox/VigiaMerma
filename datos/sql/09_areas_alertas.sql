-- =============================================================
-- 09 · Áreas por usuario y alertas enviadas por la jefatura
--   RF-37: cada usuario tiene una o más áreas (categorías), asignadas
--          por la jefatura o el administrador.
--   RF-39: la jefatura envía alertas de un producto con una instrucción;
--          el trabajador registra la acción realizada al atenderla.
-- Idempotente y solo agrega: se puede aplicar sobre una base con datos.
-- Se ejecuta después de 04, así que también vale cuando reiniciar-dw
-- recrea app.alerta.
-- =============================================================

-- ------------------------------------------------------------- áreas por usuario
CREATE TABLE IF NOT EXISTS app.usuario_area (
    usuario_id    integer  NOT NULL REFERENCES app.usuario(usuario_id) ON DELETE CASCADE,
    categoria_id  smallint NOT NULL REFERENCES app.categoria(categoria_id) ON DELETE CASCADE,
    asignada_por  integer  REFERENCES app.usuario(usuario_id) ON DELETE SET NULL,
    asignada_en   timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_usuario_area PRIMARY KEY (usuario_id, categoria_id)
);
CREATE INDEX IF NOT EXISTS ix_usuario_area_categoria ON app.usuario_area(categoria_id);
COMMENT ON TABLE app.usuario_area IS
    'Áreas (categorías) de cada usuario. El operario omnicanal tiene una fila por cada categoría.';

-- ------------------------------------------------------------- columnas nuevas de la alerta
ALTER TABLE app.alerta
    ADD COLUMN IF NOT EXISTS origen              varchar(10) NOT NULL DEFAULT 'automatica',
    ADD COLUMN IF NOT EXISTS instruccion         varchar(10),
    ADD COLUMN IF NOT EXISTS comentario          text,
    ADD COLUMN IF NOT EXISTS lote                varchar(30),
    ADD COLUMN IF NOT EXISTS enviada_por         integer,
    ADD COLUMN IF NOT EXISTS enviada_en          timestamptz,
    ADD COLUMN IF NOT EXISTS accion              varchar(12),
    ADD COLUMN IF NOT EXISTS unidades_accion     numeric(12,3),
    ADD COLUMN IF NOT EXISTS comentario_atencion text;

COMMENT ON COLUMN app.alerta.origen      IS 'automatica: la crea el ETL por riesgo alto; jefatura: la envía la jefatura';
COMMENT ON COLUMN app.alerta.instruccion IS 'Instrucción de la jefatura: retirar, rebajar, reubicar o revisar (la última enviada)';
COMMENT ON COLUMN app.alerta.lote        IS 'Lote al que se refiere la instrucción (opcional)';
COMMENT ON COLUMN app.alerta.accion      IS 'Acción registrada al atender: retiro, rebaja, reubicacion o sin_accion';

DO $$
DECLARE
    restricciones constant text[][] := ARRAY[
        ['fk_alerta_enviada_por',      'FOREIGN KEY (enviada_por) REFERENCES app.usuario (usuario_id)'],
        ['ck_alerta_origen',           'CHECK (origen IN (''automatica'', ''jefatura''))'],
        ['ck_alerta_instruccion',      'CHECK (instruccion IN (''retirar'', ''rebajar'', ''reubicar'', ''revisar''))'],
        ['ck_alerta_accion',           'CHECK (accion IN (''retiro'', ''rebaja'', ''reubicacion'', ''sin_accion''))'],
        ['ck_alerta_unidades_accion',  'CHECK (unidades_accion >= 0)'],
        -- Una instrucción siempre registra quién la envió y cuándo, y viceversa.
        ['ck_alerta_envio',            'CHECK ((instruccion IS NULL) = (enviada_en IS NULL) '
                                       'AND (instruccion IS NULL) = (enviada_por IS NULL))'],
        ['ck_alerta_jefatura',         'CHECK (origen <> ''jefatura'' OR instruccion IS NOT NULL)'],
        ['ck_alerta_lote',             'CHECK (lote IS NULL OR instruccion IS NOT NULL)'],
        -- Los datos de la atención solo existen en una alerta atendida. No se exige que
        -- toda alerta atendida los tenga: las atendidas antes de este cambio no los traen.
        ['ck_alerta_atencion',         'CHECK (estado = ''atendida'' OR (accion IS NULL '
                                       'AND unidades_accion IS NULL AND comentario_atencion IS NULL))'],
        ['ck_alerta_unidades_con_accion', 'CHECK (unidades_accion IS NULL OR accion IS NOT NULL)'],
        ['ck_alerta_sin_accion',       'CHECK (accion IS DISTINCT FROM ''sin_accion'' '
                                       'OR coalesce(unidades_accion, 0) = 0)']
    ];
    i integer;
BEGIN
    FOR i IN 1 .. array_length(restricciones, 1) LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_constraint
                       WHERE conrelid = 'app.alerta'::regclass AND conname = restricciones[i][1]) THEN
            EXECUTE format('ALTER TABLE app.alerta ADD CONSTRAINT %I %s',
                           restricciones[i][1], restricciones[i][2]);
        END IF;
    END LOOP;
END $$;

-- ------------------------------------------------------------- unicidad
-- Antes había una sola alerta por producto y día. Ahora puede haber además una de
-- la jefatura, así que la unicidad aplica solo a las automáticas (el ETL la usa en
-- su ON CONFLICT).
ALTER TABLE app.alerta DROP CONSTRAINT IF EXISTS uq_alerta;
CREATE UNIQUE INDEX IF NOT EXISTS uq_alerta_automatica
    ON app.alerta (producto_key, fecha_key) WHERE origen = 'automatica';
CREATE INDEX IF NOT EXISTS ix_alerta_sin_atender
    ON app.alerta (producto_key) WHERE estado <> 'atendida';

-- ------------------------------------------------------------- envío de la jefatura (RF-39)
-- Si el producto tiene una alerta sin atender, la instrucción se agrega a esa alerta
-- (no se duplica) y vuelve a quedar pendiente, sin el trabajador que la había revisado. Si no, se crea una alerta de origen
-- jefatura con el último cálculo de riesgo del producto. Devuelve el id de la alerta.
CREATE OR REPLACE FUNCTION app.enviar_alerta(
    p_producto_key  integer,
    p_instruccion   varchar,
    p_enviada_por   integer,
    p_comentario    text    DEFAULT NULL,
    p_lote          varchar DEFAULT NULL
) RETURNS integer
LANGUAGE plpgsql AS $$
DECLARE
    v_alerta_id integer;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM app.usuario u JOIN app.rol r USING (rol_id)
                   WHERE u.usuario_id = p_enviada_por AND u.activo
                     AND r.nombre IN ('jefatura', 'administrador')) THEN
        RAISE EXCEPTION 'El usuario % no puede enviar alertas', p_enviada_por
              USING ERRCODE = 'insufficient_privilege';
    END IF;

    IF p_lote IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dw.hechos_inventario
                                          WHERE producto_key = p_producto_key AND lote = p_lote) THEN
        RAISE EXCEPTION 'El lote % no existe para el producto %', p_lote, p_producto_key
              USING ERRCODE = 'foreign_key_violation';
    END IF;

    PERFORM pg_advisory_xact_lock(hashtext('app.enviar_alerta'), p_producto_key);

    SELECT alerta_id INTO v_alerta_id
    FROM app.alerta
    WHERE producto_key = p_producto_key AND estado <> 'atendida'
    ORDER BY fecha_key DESC, alerta_id DESC
    LIMIT 1
    FOR UPDATE;

    IF FOUND THEN
        UPDATE app.alerta
        SET instruccion = p_instruccion, comentario = p_comentario, lote = p_lote,
            enviada_por = p_enviada_por, enviada_en = now(),
            estado = 'pendiente', usuario_id = NULL, actualizada_en = now()
        WHERE alerta_id = v_alerta_id;
        RETURN v_alerta_id;
    END IF;

    INSERT INTO app.alerta (producto_key, fecha_key, indice_riesgo, unidades_riesgo, origen,
                            instruccion, comentario, lote, enviada_por, enviada_en)
    SELECT r.producto_key, r.fecha_key, r.ir, r.ur, 'jefatura',
           p_instruccion, p_comentario, p_lote, p_enviada_por, now()
    FROM dw.hechos_riesgo r
    WHERE r.producto_key = p_producto_key
    ORDER BY r.fecha_key DESC
    LIMIT 1
    RETURNING alerta_id INTO v_alerta_id;

    IF v_alerta_id IS NULL THEN
        RAISE EXCEPTION 'El producto % no tiene índice de riesgo calculado', p_producto_key
              USING ERRCODE = 'no_data_found';
    END IF;
    RETURN v_alerta_id;
END $$;
COMMENT ON FUNCTION app.enviar_alerta(integer, varchar, integer, text, varchar) IS
    'RF-39: envía una instrucción de la jefatura; la agrega a la alerta sin atender del producto o crea una nueva';
