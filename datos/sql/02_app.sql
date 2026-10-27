-- =============================================================
-- 02 · Esquema app (tercera forma normal)
-- =============================================================

-- Roles y usuarios (las contraseñas se guardan con hash bcrypt desde el backend)
CREATE TABLE IF NOT EXISTS app.rol (
    rol_id      smallserial PRIMARY KEY,
    nombre      varchar(30) NOT NULL UNIQUE,
    descripcion text
);

CREATE TABLE IF NOT EXISTS app.usuario (
    usuario_id     serial PRIMARY KEY,
    username       varchar(50)  NOT NULL UNIQUE,
    nombre         varchar(100) NOT NULL,
    email          varchar(150) UNIQUE,
    password_hash  varchar(100) NOT NULL,           -- hash bcrypt, nunca texto plano
    rol_id         smallint NOT NULL REFERENCES app.rol(rol_id),
    activo         boolean  NOT NULL DEFAULT true,
    creado_en      timestamptz NOT NULL DEFAULT now(),
    ultimo_acceso  timestamptz
);

-- Categorías: incluyen el criterio de retiro (calendario) y el período n para la VPD
CREATE TABLE IF NOT EXISTS app.categoria (
    categoria_id       smallserial PRIMARY KEY,
    codigo             varchar(40)  NOT NULL UNIQUE,   -- ej.: lacteos
    nombre             varchar(80)  NOT NULL,
    dias_anticipacion  integer NOT NULL DEFAULT 0 CHECK (dias_anticipacion >= 0),
    dias_vpd           integer NOT NULL DEFAULT 7 CHECK (dias_vpd BETWEEN 1 AND 90),
    activo             boolean NOT NULL DEFAULT true,
    actualizado_en     timestamptz NOT NULL DEFAULT now()
);
COMMENT ON COLUMN app.categoria.dias_anticipacion IS 'Días antes del vencimiento en que el producto debe salir de sala (calendario de retiro)';
COMMENT ON COLUMN app.categoria.dias_vpd          IS 'n: cantidad de días usados para calcular la venta promedio diaria (RF-25)';

-- Umbrales de clasificación del índice de riesgo por categoría (RF-26)
CREATE TABLE IF NOT EXISTS app.umbral_riesgo (
    categoria_id    smallint PRIMARY KEY REFERENCES app.categoria(categoria_id) ON DELETE CASCADE,
    umbral_medio    numeric(4,3) NOT NULL DEFAULT 0.250,
    umbral_alto     numeric(4,3) NOT NULL DEFAULT 0.500,
    actualizado_en  timestamptz NOT NULL DEFAULT now(),
    actualizado_por integer REFERENCES app.usuario(usuario_id),
    CONSTRAINT umbral_orden CHECK (umbral_medio > 0 AND umbral_medio < umbral_alto AND umbral_alto <= 1)
);
COMMENT ON TABLE app.umbral_riesgo IS 'IR < medio → bajo; medio ≤ IR < alto → medio; IR ≥ alto → alto';

-- Bitácora del ETL (RF-12)
CREATE TABLE IF NOT EXISTS app.etl_ejecucion (
    ejecucion_id          serial PRIMARY KEY,
    inicio                timestamptz NOT NULL DEFAULT now(),
    fin                   timestamptz,
    origen                varchar(12) NOT NULL DEFAULT 'manual' CHECK (origen IN ('manual','programada')),
    estado                varchar(15) NOT NULL DEFAULT 'en_curso'
                          CHECK (estado IN ('en_curso','exitoso','con_rechazos','con_errores','fallido')),
    archivos_procesados   integer NOT NULL DEFAULT 0,
    archivos_omitidos     integer NOT NULL DEFAULT 0,   -- ya cargados antes (mismo hash)
    registros_leidos      integer NOT NULL DEFAULT 0,
    registros_validos     integer NOT NULL DEFAULT 0,
    registros_rechazados  integer NOT NULL DEFAULT 0,
    registros_insertados  integer NOT NULL DEFAULT 0,
    registros_existentes  integer NOT NULL DEFAULT 0,   -- válidos pero ya presentes en el DW
    fecha_calculo         date,                          -- fecha de corte del índice de riesgo
    productos_evaluados   integer NOT NULL DEFAULT 0,
    alertas_generadas     integer NOT NULL DEFAULT 0,
    mensaje               text
);

CREATE TABLE IF NOT EXISTS app.etl_archivo (
    archivo_id       serial PRIMARY KEY,
    ejecucion_id     integer NOT NULL REFERENCES app.etl_ejecucion(ejecucion_id) ON DELETE CASCADE,
    nombre           varchar(255) NOT NULL,
    tipo             varchar(20)  NOT NULL,
    hash_sha256      char(64)     NOT NULL UNIQUE,     -- evita reprocesar el mismo archivo (RF-13)
    filas_leidas     integer NOT NULL,
    filas_validas    integer NOT NULL,
    filas_rechazadas integer NOT NULL,
    filas_insertadas integer NOT NULL,
    procesado_en     timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS app.etl_rechazo (
    rechazo_id    bigserial PRIMARY KEY,
    ejecucion_id  integer NOT NULL REFERENCES app.etl_ejecucion(ejecucion_id) ON DELETE CASCADE,
    archivo       varchar(255) NOT NULL,
    tipo          varchar(20)  NOT NULL,
    fila          integer,                 -- número de fila en el archivo (1 = encabezado)
    motivo        text NOT NULL,
    datos         jsonb
);
CREATE INDEX IF NOT EXISTS ix_etl_rechazo_ejecucion ON app.etl_rechazo(ejecucion_id);
