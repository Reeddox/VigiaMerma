-- Variante en SQL estandar para CA ERwin 7.3, destino ODBC/Generic (no tiene PostgreSQL).
-- Generado desde la base con: python -m merma_etl exportar-modelo
-- La base real es PostgreSQL: el DDL completo esta en docs/modelo-datos/app_erwin.sql.
-- Diferencias con el: tipos estandar (ver la tabla de equivalencias en docs/modelo-datos/README.md),
-- sin valores por defecto, indices, comentarios ni columnas calculadas, y solo los CHECK simples.
-- Las restricciones van dentro de cada CREATE TABLE, sin nombre y sin ON DELETE (el parser de
-- erwin 7.3 no acepta ALTER TABLE ... ADD CONSTRAINT). Sus nombres originales, las reglas
-- ON DELETE y los CHECK que quedaron fuera estan en docs/modelo-datos/README.md.
-- Las tablas van en orden: cada tabla referenciada se crea antes de la que la referencia.
-- Nombres con el esquema como prefijo (dw.dim_producto).

-- Entidad del esquema dw, solo con su llave (ver dw_generico.sql)
CREATE TABLE dw.dim_tiempo (
    fecha_key                integer          NOT NULL,
    PRIMARY KEY (fecha_key)
);

-- Entidad del esquema dw, solo con su llave (ver dw_generico.sql)
CREATE TABLE dw.dim_producto (
    producto_key             integer          NOT NULL,
    PRIMARY KEY (producto_key)
);

-- Roles de la aplicacion: operativo (personal de sala), jefatura y administrador. Definen que puede ver y hacer cada usuario.
CREATE TABLE app.rol (
    rol_id                   smallint         NOT NULL,
    nombre                   varchar(30)      NOT NULL,
    descripcion              varchar(4000)    NULL,
    PRIMARY KEY (rol_id),
    UNIQUE (nombre)
);

-- Usuarios de la aplicacion y de la API. Un usuario inactivo no puede iniciar sesion, y su sesion abierta deja de valer.
CREATE TABLE app.usuario (
    usuario_id               integer          NOT NULL,
    username                 varchar(50)      NOT NULL,
    nombre                   varchar(100)     NOT NULL,
    email                    varchar(150)     NULL,
    password_hash            varchar(100)     NOT NULL,
    rol_id                   smallint         NOT NULL,
    activo                   boolean          NOT NULL,
    creado_en                timestamp        NOT NULL,
    ultimo_acceso            timestamp        NULL,
    PRIMARY KEY (usuario_id),
    UNIQUE (email),
    UNIQUE (username),
    FOREIGN KEY (rol_id) REFERENCES app.rol (rol_id)
);

-- Categorias (areas) de productos perecibles, con su calendario de retiro y el periodo n de la VPD. Se unen con el DW por la llave de negocio codigo = dw.dim_producto.categoria_codigo.
CREATE TABLE app.categoria (
    categoria_id             smallint         NOT NULL,
    codigo                   varchar(40)      NOT NULL,
    nombre                   varchar(80)      NOT NULL,
    dias_anticipacion        integer          NOT NULL,
    dias_vpd                 integer          NOT NULL,
    activo                   boolean          NOT NULL,
    actualizado_en           timestamp        NOT NULL,
    PRIMARY KEY (categoria_id),
    UNIQUE (codigo),
    CHECK ((dias_anticipacion >= 0)),
    CHECK ((dias_vpd BETWEEN 1 AND 90))
);

-- Areas (categorias) de cada usuario. El operario omnicanal tiene una fila por cada categoria.
CREATE TABLE app.usuario_area (
    usuario_id               integer          NOT NULL,
    categoria_id             smallint         NOT NULL,
    asignada_por             integer          NULL,
    asignada_en              timestamp        NOT NULL,
    PRIMARY KEY (usuario_id, categoria_id),
    FOREIGN KEY (asignada_por) REFERENCES app.usuario (usuario_id),
    FOREIGN KEY (categoria_id) REFERENCES app.categoria (categoria_id),
    FOREIGN KEY (usuario_id) REFERENCES app.usuario (usuario_id)
);

-- IR < medio -> bajo; medio <= IR < alto -> medio; IR >= alto -> alto
CREATE TABLE app.umbral_riesgo (
    categoria_id             smallint         NOT NULL,
    umbral_medio             numeric(4,3)     NOT NULL,
    umbral_alto              numeric(4,3)     NOT NULL,
    actualizado_en           timestamp        NOT NULL,
    actualizado_por          integer          NULL,
    PRIMARY KEY (categoria_id),
    CHECK (((umbral_medio > 0) AND (umbral_medio < umbral_alto) AND (umbral_alto <= 1))),
    FOREIGN KEY (actualizado_por) REFERENCES app.usuario (usuario_id),
    FOREIGN KEY (categoria_id) REFERENCES app.categoria (categoria_id)
);

-- Alertas de productos en riesgo: las crea el ETL cuando el nivel es alto (automaticas) o las envia la jefatura con una instruccion (RF-39). El personal las revisa y las atiende registrando la accion (RF-41).
CREATE TABLE app.alerta (
    alerta_id                integer          NOT NULL,
    producto_key             integer          NOT NULL,
    fecha_key                integer          NOT NULL,
    indice_riesgo            numeric(5,4)     NOT NULL,
    unidades_riesgo          numeric(12,3)    NOT NULL,
    estado                   varchar(10)      NOT NULL,
    usuario_id               integer          NULL,
    creada_en                timestamp        NOT NULL,
    actualizada_en           timestamp        NOT NULL,
    origen                   varchar(10)      NOT NULL,
    instruccion              varchar(10)      NULL,
    comentario               varchar(4000)    NULL,
    lote                     varchar(30)      NULL,
    enviada_por              integer          NULL,
    enviada_en               timestamp        NULL,
    accion                   varchar(12)      NULL,
    unidades_accion          numeric(12,3)    NULL,
    comentario_atencion      varchar(4000)    NULL,
    atendida_en              timestamp        NULL,
    PRIMARY KEY (alerta_id),
    CHECK ((estado IN ('pendiente', 'revisada', 'atendida'))),
    CHECK ((indice_riesgo BETWEEN 0 AND 1)),
    CHECK ((unidades_riesgo >= 0)),
    CHECK ((accion IN ('retiro', 'rebaja', 'reubicacion', 'sin_accion'))),
    CHECK (((estado = 'atendida') OR ((accion IS NULL) AND (unidades_accion IS NULL) AND (comentario_atencion IS NULL)))),
    CHECK ((instruccion IN ('retirar', 'rebajar', 'reubicar', 'revisar'))),
    CHECK (((origen <> 'jefatura') OR (instruccion IS NOT NULL))),
    CHECK (((lote IS NULL) OR (instruccion IS NOT NULL))),
    CHECK ((origen IN ('automatica', 'jefatura'))),
    CHECK ((unidades_accion >= 0)),
    CHECK (((unidades_accion IS NULL) OR (accion IS NOT NULL))),
    FOREIGN KEY (usuario_id) REFERENCES app.usuario (usuario_id),
    FOREIGN KEY (enviada_por) REFERENCES app.usuario (usuario_id),
    FOREIGN KEY (producto_key) REFERENCES dw.dim_producto (producto_key),
    FOREIGN KEY (fecha_key) REFERENCES dw.dim_tiempo (fecha_key)
);

-- Intentos de inicio de sesion en la API (exitosos y fallidos)
CREATE TABLE app.registro_acceso (
    acceso_id                bigint           NOT NULL,
    fecha                    timestamp        NOT NULL,
    username                 varchar(50)      NOT NULL,
    usuario_id               integer          NULL,
    exito                    boolean          NOT NULL,
    ip                       varchar(45)      NULL,
    agente                   varchar(4000)    NULL,
    PRIMARY KEY (acceso_id),
    FOREIGN KEY (usuario_id) REFERENCES app.usuario (usuario_id)
);

-- Bitacora del ETL (RF-12): una fila por ejecucion, con su estado y totales. Resumen en app.v_bitacora_etl.
CREATE TABLE app.etl_ejecucion (
    ejecucion_id             integer          NOT NULL,
    inicio                   timestamp        NOT NULL,
    fin                      timestamp        NULL,
    origen                   varchar(12)      NOT NULL,
    estado                   varchar(15)      NOT NULL,
    archivos_procesados      integer          NOT NULL,
    archivos_omitidos        integer          NOT NULL,
    registros_leidos         integer          NOT NULL,
    registros_validos        integer          NOT NULL,
    registros_rechazados     integer          NOT NULL,
    registros_insertados     integer          NOT NULL,
    registros_existentes     integer          NOT NULL,
    fecha_calculo            date             NULL,
    productos_evaluados      integer          NOT NULL,
    alertas_generadas        integer          NOT NULL,
    mensaje                  varchar(4000)    NULL,
    PRIMARY KEY (ejecucion_id),
    CHECK ((estado IN ('en_curso', 'exitoso', 'con_rechazos', 'con_errores', 'fallido'))),
    CHECK ((origen IN ('manual', 'programada')))
);

-- Archivos procesados por el ETL: una fila por archivo cargado, con su hash para no cargarlo dos veces (RF-13).
CREATE TABLE app.etl_archivo (
    archivo_id               integer          NOT NULL,
    ejecucion_id             integer          NOT NULL,
    nombre                   varchar(255)     NOT NULL,
    tipo                     varchar(20)      NOT NULL,
    hash_sha256              char(64)         NOT NULL,
    filas_leidas             integer          NOT NULL,
    filas_validas            integer          NOT NULL,
    filas_rechazadas         integer          NOT NULL,
    filas_insertadas         integer          NOT NULL,
    procesado_en             timestamp        NOT NULL,
    PRIMARY KEY (archivo_id),
    UNIQUE (hash_sha256),
    FOREIGN KEY (ejecucion_id) REFERENCES app.etl_ejecucion (ejecucion_id)
);

-- Registros rechazados por el ETL (RF-10, RF-11): una fila por registro con su motivo, o por archivo si no se pudo leer.
CREATE TABLE app.etl_rechazo (
    rechazo_id               bigint           NOT NULL,
    ejecucion_id             integer          NOT NULL,
    archivo                  varchar(255)     NOT NULL,
    tipo                     varchar(20)      NOT NULL,
    fila                     integer          NULL,
    motivo                   varchar(4000)    NOT NULL,
    datos                    varchar(4000)    NULL,
    PRIMARY KEY (rechazo_id),
    FOREIGN KEY (ejecucion_id) REFERENCES app.etl_ejecucion (ejecucion_id)
);
