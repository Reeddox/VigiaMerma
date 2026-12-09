-- =============================================================
-- 12 · Monitoreo de disponibilidad (RNF-07)
--   El flujo .github/workflows/disponibilidad.yml consulta GET /salud de la API cada
--   10 minutos en horario de atención (09:00 a 22:00 de Chile) y guarda aquí cada
--   resultado. La disponibilidad es el porcentaje de verificaciones con HTTP 200; los
--   momentos en que el monitor no corrió (huecos) se informan aparte con
--   python -m merma_etl disponibilidad, para no confundirlos con caídas de la API.
-- Esquema propio, separado del modelo operacional; reiniciar-dw no lo toca.
-- Idempotente y solo agrega.
-- =============================================================

CREATE SCHEMA IF NOT EXISTS monitoreo;
COMMENT ON SCHEMA monitoreo IS 'Verificaciones de disponibilidad de la API (RNF-07).';

CREATE TABLE IF NOT EXISTS monitoreo.verificacion_salud (
    verificacion_id  bigint       GENERATED ALWAYS AS IDENTITY,
    verificado_en    timestamptz  NOT NULL,
    codigo_http      smallint,
    milisegundos     integer,
    error            text,
    origen           varchar(30)  NOT NULL DEFAULT 'github_actions',
    ejecucion        varchar(40),
    operativo        boolean      GENERATED ALWAYS AS (coalesce(codigo_http = 200, false)) STORED,
    CONSTRAINT pk_verificacion_salud PRIMARY KEY (verificacion_id),
    CONSTRAINT ck_verificacion_salud_codigo CHECK (codigo_http IS NULL OR codigo_http BETWEEN 100 AND 599),
    CONSTRAINT ck_verificacion_salud_ms CHECK (milisegundos IS NULL OR milisegundos >= 0)
);
COMMENT ON TABLE monitoreo.verificacion_salud IS
    'Una fila por consulta a GET /salud del monitor de disponibilidad (RNF-07).';
COMMENT ON COLUMN monitoreo.verificacion_salud.verificado_en IS 'Momento de la consulta.';
COMMENT ON COLUMN monitoreo.verificacion_salud.codigo_http IS
    'Código HTTP de la respuesta; NULL si no hubo respuesta (tiempo agotado o error de conexión).';
COMMENT ON COLUMN monitoreo.verificacion_salud.milisegundos IS 'Tiempo total de la consulta.';
COMMENT ON COLUMN monitoreo.verificacion_salud.error IS 'Detalle cuando no hubo respuesta (p. ej. el código de salida de curl).';
COMMENT ON COLUMN monitoreo.verificacion_salud.origen IS 'Quién hizo la consulta (github_actions o manual).';
COMMENT ON COLUMN monitoreo.verificacion_salud.ejecucion IS 'Identificador de la ejecución de GitHub Actions.';
COMMENT ON COLUMN monitoreo.verificacion_salud.operativo IS 'Verdadero si /salud respondió HTTP 200 (la API y la base funcionan).';

CREATE INDEX IF NOT EXISTS ix_verificacion_salud_fecha ON monitoreo.verificacion_salud (verificado_en);

-- Porcentaje diario, en hora de Chile y solo dentro del horario de atención
CREATE OR REPLACE VIEW monitoreo.v_disponibilidad_diaria AS
SELECT (v.verificado_en AT TIME ZONE 'America/Santiago')::date            AS fecha,
       count(*)                                                           AS verificaciones,
       count(*) FILTER (WHERE v.operativo)                                AS operativas,
       round(100.0 * count(*) FILTER (WHERE v.operativo) / count(*), 2)   AS porcentaje,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY v.milisegundos)
           FILTER (WHERE v.operativo)                                     AS p50_ms,
       max(v.milisegundos) FILTER (WHERE v.operativo)                     AS max_ms
FROM monitoreo.verificacion_salud v
WHERE (v.verificado_en AT TIME ZONE 'America/Santiago')::time BETWEEN '09:00' AND '22:00'
GROUP BY 1;
COMMENT ON VIEW monitoreo.v_disponibilidad_diaria IS
    'Disponibilidad por día en horario de atención (09:00 a 22:00 de Chile): verificaciones hechas y % con HTTP 200.';
