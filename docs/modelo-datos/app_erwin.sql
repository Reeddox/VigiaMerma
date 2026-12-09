-- Modelo físico de la aplicación VigiaMerma (esquema app, tercera forma normal) · PostgreSQL
-- Generado desde la base con: python -m merma_etl exportar-modelo
-- Para erwin: Actions → Reverse Engineer → From script file.
-- Las llaves sustitutas son serial (autoincrementales).
-- dw.dim_tiempo y dw.dim_producto se incluyen solo con su llave primaria: son las dimensiones
-- del DW a las que apunta app.alerta (relaciones entre esquemas). Su definición completa está
-- en dw_erwin.sql.

CREATE SCHEMA dw;
CREATE SCHEMA app;

-- Entidad del esquema dw, solo con su llave (ver dw_erwin.sql)
CREATE TABLE dw.dim_tiempo (
    fecha_key                integer                    NOT NULL,
    CONSTRAINT pk_dim_tiempo PRIMARY KEY (fecha_key)
);

-- Entidad del esquema dw, solo con su llave (ver dw_erwin.sql)
CREATE TABLE dw.dim_producto (
    producto_key             integer                    NOT NULL,
    CONSTRAINT pk_dim_producto PRIMARY KEY (producto_key)
);

CREATE TABLE app.rol (
    rol_id                   smallserial                NOT NULL,
    nombre                   varchar(30)                NOT NULL,
    descripcion              text                       NULL,
    CONSTRAINT rol_pkey PRIMARY KEY (rol_id)
);

CREATE TABLE app.usuario (
    usuario_id               serial                     NOT NULL,
    username                 varchar(50)                NOT NULL,
    nombre                   varchar(100)               NOT NULL,
    email                    varchar(150)               NULL,
    password_hash            varchar(100)               NOT NULL,
    rol_id                   smallint                   NOT NULL,
    activo                   boolean                    DEFAULT true NOT NULL,
    creado_en                timestamp with time zone   DEFAULT now() NOT NULL,
    ultimo_acceso            timestamp with time zone   NULL,
    CONSTRAINT usuario_pkey PRIMARY KEY (usuario_id)
);

CREATE TABLE app.usuario_area (
    usuario_id               integer                    NOT NULL,
    categoria_id             smallint                   NOT NULL,
    asignada_por             integer                    NULL,
    asignada_en              timestamp with time zone   DEFAULT now() NOT NULL,
    CONSTRAINT pk_usuario_area PRIMARY KEY (usuario_id, categoria_id)
);

CREATE TABLE app.categoria (
    categoria_id             smallserial                NOT NULL,
    codigo                   varchar(40)                NOT NULL,
    nombre                   varchar(80)                NOT NULL,
    dias_anticipacion        integer                    DEFAULT 0 NOT NULL,
    dias_vpd                 integer                    DEFAULT 7 NOT NULL,
    activo                   boolean                    DEFAULT true NOT NULL,
    actualizado_en           timestamp with time zone   DEFAULT now() NOT NULL,
    CONSTRAINT categoria_pkey PRIMARY KEY (categoria_id)
);

CREATE TABLE app.umbral_riesgo (
    categoria_id             smallint                   NOT NULL,
    umbral_medio             numeric(4,3)               DEFAULT 0.250 NOT NULL,
    umbral_alto              numeric(4,3)               DEFAULT 0.500 NOT NULL,
    actualizado_en           timestamp with time zone   DEFAULT now() NOT NULL,
    actualizado_por          integer                    NULL,
    CONSTRAINT umbral_riesgo_pkey PRIMARY KEY (categoria_id)
);

CREATE TABLE app.alerta (
    alerta_id                serial                     NOT NULL,
    producto_key             integer                    NOT NULL,
    fecha_key                integer                    NOT NULL,
    indice_riesgo            numeric(5,4)               NOT NULL,
    unidades_riesgo          numeric(12,3)              NOT NULL,
    estado                   varchar(10)                DEFAULT 'pendiente' NOT NULL,
    usuario_id               integer                    NULL,
    creada_en                timestamp with time zone   DEFAULT now() NOT NULL,
    actualizada_en           timestamp with time zone   DEFAULT now() NOT NULL,
    origen                   varchar(10)                DEFAULT 'automatica' NOT NULL,
    instruccion              varchar(10)                NULL,
    comentario               text                       NULL,
    lote                     varchar(30)                NULL,
    enviada_por              integer                    NULL,
    enviada_en               timestamp with time zone   NULL,
    accion                   varchar(12)                NULL,
    unidades_accion          numeric(12,3)              NULL,
    comentario_atencion      text                       NULL,
    atendida_en              timestamp with time zone   NULL,
    CONSTRAINT alerta_pkey PRIMARY KEY (alerta_id)
);

CREATE TABLE app.registro_acceso (
    acceso_id                bigserial                  NOT NULL,
    fecha                    timestamp with time zone   DEFAULT now() NOT NULL,
    username                 varchar(50)                NOT NULL,
    usuario_id               integer                    NULL,
    exito                    boolean                    NOT NULL,
    ip                       varchar(45)                NULL,
    agente                   text                       NULL,
    CONSTRAINT registro_acceso_pkey PRIMARY KEY (acceso_id)
);

CREATE TABLE app.etl_ejecucion (
    ejecucion_id             serial                     NOT NULL,
    inicio                   timestamp with time zone   DEFAULT now() NOT NULL,
    fin                      timestamp with time zone   NULL,
    origen                   varchar(12)                DEFAULT 'manual' NOT NULL,
    estado                   varchar(15)                DEFAULT 'en_curso' NOT NULL,
    archivos_procesados      integer                    DEFAULT 0 NOT NULL,
    archivos_omitidos        integer                    DEFAULT 0 NOT NULL,
    registros_leidos         integer                    DEFAULT 0 NOT NULL,
    registros_validos        integer                    DEFAULT 0 NOT NULL,
    registros_rechazados     integer                    DEFAULT 0 NOT NULL,
    registros_insertados     integer                    DEFAULT 0 NOT NULL,
    registros_existentes     integer                    DEFAULT 0 NOT NULL,
    fecha_calculo            date                       NULL,
    productos_evaluados      integer                    DEFAULT 0 NOT NULL,
    alertas_generadas        integer                    DEFAULT 0 NOT NULL,
    mensaje                  text                       NULL,
    CONSTRAINT etl_ejecucion_pkey PRIMARY KEY (ejecucion_id)
);

CREATE TABLE app.etl_archivo (
    archivo_id               serial                     NOT NULL,
    ejecucion_id             integer                    NOT NULL,
    nombre                   varchar(255)               NOT NULL,
    tipo                     varchar(20)                NOT NULL,
    hash_sha256              char(64)                   NOT NULL,
    filas_leidas             integer                    NOT NULL,
    filas_validas            integer                    NOT NULL,
    filas_rechazadas         integer                    NOT NULL,
    filas_insertadas         integer                    NOT NULL,
    procesado_en             timestamp with time zone   DEFAULT now() NOT NULL,
    CONSTRAINT etl_archivo_pkey PRIMARY KEY (archivo_id)
);

CREATE TABLE app.etl_rechazo (
    rechazo_id               bigserial                  NOT NULL,
    ejecucion_id             integer                    NOT NULL,
    archivo                  varchar(255)               NOT NULL,
    tipo                     varchar(20)                NOT NULL,
    fila                     integer                    NULL,
    motivo                   text                       NOT NULL,
    datos                    jsonb                      NULL,
    CONSTRAINT etl_rechazo_pkey PRIMARY KEY (rechazo_id)
);

-- Llaves únicas (llaves de negocio)
ALTER TABLE app.rol ADD CONSTRAINT rol_nombre_key UNIQUE (nombre);
ALTER TABLE app.usuario ADD CONSTRAINT usuario_email_key UNIQUE (email);
ALTER TABLE app.usuario ADD CONSTRAINT usuario_username_key UNIQUE (username);
ALTER TABLE app.categoria ADD CONSTRAINT categoria_codigo_key UNIQUE (codigo);
ALTER TABLE app.etl_archivo ADD CONSTRAINT etl_archivo_hash_sha256_key UNIQUE (hash_sha256);

-- Reglas de validación (CHECK)
ALTER TABLE app.categoria ADD CONSTRAINT categoria_dias_anticipacion_check CHECK ((dias_anticipacion >= 0));
ALTER TABLE app.categoria ADD CONSTRAINT categoria_dias_vpd_check CHECK ((dias_vpd BETWEEN 1 AND 90));
ALTER TABLE app.umbral_riesgo ADD CONSTRAINT umbral_orden CHECK (((umbral_medio > 0) AND (umbral_medio < umbral_alto) AND (umbral_alto <= 1)));
ALTER TABLE app.alerta ADD CONSTRAINT alerta_estado_check CHECK (((estado) IN ('pendiente', 'revisada', 'atendida')));
ALTER TABLE app.alerta ADD CONSTRAINT alerta_indice_riesgo_check CHECK ((indice_riesgo BETWEEN 0 AND 1));
ALTER TABLE app.alerta ADD CONSTRAINT alerta_unidades_riesgo_check CHECK ((unidades_riesgo >= 0));
ALTER TABLE app.alerta ADD CONSTRAINT ck_alerta_accion CHECK (((accion) IN ('retiro', 'rebaja', 'reubicacion', 'sin_accion')));
ALTER TABLE app.alerta ADD CONSTRAINT ck_alerta_atencion CHECK ((((estado) = 'atendida') OR ((accion IS NULL) AND (unidades_accion IS NULL) AND (comentario_atencion IS NULL))));
ALTER TABLE app.alerta ADD CONSTRAINT ck_alerta_atendida_en CHECK ((((estado) = 'atendida') = (atendida_en IS NOT NULL)));
ALTER TABLE app.alerta ADD CONSTRAINT ck_alerta_envio CHECK ((((instruccion IS NULL) = (enviada_en IS NULL)) AND ((instruccion IS NULL) = (enviada_por IS NULL))));
ALTER TABLE app.alerta ADD CONSTRAINT ck_alerta_instruccion CHECK (((instruccion) IN ('retirar', 'rebajar', 'reubicar', 'revisar')));
ALTER TABLE app.alerta ADD CONSTRAINT ck_alerta_jefatura CHECK ((((origen) <> 'jefatura') OR (instruccion IS NOT NULL)));
ALTER TABLE app.alerta ADD CONSTRAINT ck_alerta_lote CHECK (((lote IS NULL) OR (instruccion IS NOT NULL)));
ALTER TABLE app.alerta ADD CONSTRAINT ck_alerta_origen CHECK (((origen) IN ('automatica', 'jefatura')));
ALTER TABLE app.alerta ADD CONSTRAINT ck_alerta_sin_accion CHECK ((((accion) IS DISTINCT FROM 'sin_accion') OR (COALESCE(unidades_accion, 0) = 0)));
ALTER TABLE app.alerta ADD CONSTRAINT ck_alerta_unidades_accion CHECK ((unidades_accion >= 0));
ALTER TABLE app.alerta ADD CONSTRAINT ck_alerta_unidades_con_accion CHECK (((unidades_accion IS NULL) OR (accion IS NOT NULL)));
ALTER TABLE app.etl_ejecucion ADD CONSTRAINT etl_ejecucion_estado_check CHECK (((estado) IN ('en_curso', 'exitoso', 'con_rechazos', 'con_errores', 'fallido')));
ALTER TABLE app.etl_ejecucion ADD CONSTRAINT etl_ejecucion_origen_check CHECK (((origen) IN ('manual', 'programada')));

-- Relaciones (llaves foráneas)
ALTER TABLE app.usuario ADD CONSTRAINT usuario_rol_id_fkey FOREIGN KEY (rol_id) REFERENCES app.rol(rol_id);
ALTER TABLE app.usuario_area ADD CONSTRAINT usuario_area_asignada_por_fkey FOREIGN KEY (asignada_por) REFERENCES app.usuario(usuario_id) ON DELETE SET NULL;
ALTER TABLE app.usuario_area ADD CONSTRAINT usuario_area_categoria_id_fkey FOREIGN KEY (categoria_id) REFERENCES app.categoria(categoria_id) ON DELETE CASCADE;
ALTER TABLE app.usuario_area ADD CONSTRAINT usuario_area_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES app.usuario(usuario_id) ON DELETE CASCADE;
ALTER TABLE app.umbral_riesgo ADD CONSTRAINT umbral_riesgo_actualizado_por_fkey FOREIGN KEY (actualizado_por) REFERENCES app.usuario(usuario_id);
ALTER TABLE app.umbral_riesgo ADD CONSTRAINT umbral_riesgo_categoria_id_fkey FOREIGN KEY (categoria_id) REFERENCES app.categoria(categoria_id) ON DELETE CASCADE;
ALTER TABLE app.alerta ADD CONSTRAINT alerta_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES app.usuario(usuario_id);
ALTER TABLE app.alerta ADD CONSTRAINT fk_alerta_enviada_por FOREIGN KEY (enviada_por) REFERENCES app.usuario(usuario_id);
ALTER TABLE app.alerta ADD CONSTRAINT fk_alerta_producto FOREIGN KEY (producto_key) REFERENCES dw.dim_producto(producto_key);
ALTER TABLE app.alerta ADD CONSTRAINT fk_alerta_tiempo FOREIGN KEY (fecha_key) REFERENCES dw.dim_tiempo(fecha_key);
ALTER TABLE app.registro_acceso ADD CONSTRAINT registro_acceso_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES app.usuario(usuario_id);
ALTER TABLE app.etl_archivo ADD CONSTRAINT etl_archivo_ejecucion_id_fkey FOREIGN KEY (ejecucion_id) REFERENCES app.etl_ejecucion(ejecucion_id) ON DELETE CASCADE;
ALTER TABLE app.etl_rechazo ADD CONSTRAINT etl_rechazo_ejecucion_id_fkey FOREIGN KEY (ejecucion_id) REFERENCES app.etl_ejecucion(ejecucion_id) ON DELETE CASCADE;

-- Índices
CREATE INDEX ix_usuario_area_categoria ON app.usuario_area (categoria_id);
CREATE INDEX ix_alerta_estado ON app.alerta (estado, fecha_key);
CREATE INDEX ix_alerta_sin_atender ON app.alerta (producto_key) WHERE ((estado) <> 'atendida');
CREATE UNIQUE INDEX uq_alerta_automatica ON app.alerta (producto_key, fecha_key) WHERE ((origen) = 'automatica');
CREATE INDEX ix_registro_acceso_fecha ON app.registro_acceso (fecha DESC);
CREATE INDEX ix_etl_rechazo_ejecucion ON app.etl_rechazo (ejecucion_id);

-- Definiciones (erwin las importa como comentarios de tablas y columnas)
COMMENT ON SCHEMA app IS 'Usuarios, roles, categorías, umbrales, alertas y bitácora del ETL';
COMMENT ON TABLE app.rol IS 'Roles de la aplicación: operativo (personal de sala), jefatura y administrador. Definen qué puede ver y hacer cada usuario.';
COMMENT ON COLUMN app.rol.rol_id IS 'Llave sustituta del rol (autoincremental).';
COMMENT ON COLUMN app.rol.nombre IS 'Nombre del rol (llave de negocio): operativo, jefatura o administrador.';
COMMENT ON COLUMN app.rol.descripcion IS 'Qué hace el rol en la aplicación.';
COMMENT ON TABLE app.usuario IS 'Usuarios de la aplicación y de la API. Un usuario inactivo no puede iniciar sesión, y su sesión abierta deja de valer.';
COMMENT ON COLUMN app.usuario.usuario_id IS 'Llave sustituta del usuario (autoincremental).';
COMMENT ON COLUMN app.usuario.username IS 'Nombre de usuario para iniciar sesión (llave de negocio). Se compara sin distinguir mayúsculas.';
COMMENT ON COLUMN app.usuario.nombre IS 'Nombre completo de la persona.';
COMMENT ON COLUMN app.usuario.email IS 'Correo electrónico (opcional, único).';
COMMENT ON COLUMN app.usuario.password_hash IS 'Hash bcrypt de la contraseña; la contraseña nunca se guarda en texto plano (RNF-02).';
COMMENT ON COLUMN app.usuario.rol_id IS 'Rol del usuario.';
COMMENT ON COLUMN app.usuario.activo IS 'Falso si el usuario fue desactivado: no puede iniciar sesión. Los usuarios se desactivan, no se borran.';
COMMENT ON COLUMN app.usuario.creado_en IS 'Fecha y hora de creación del usuario.';
COMMENT ON COLUMN app.usuario.ultimo_acceso IS 'Fecha y hora del último inicio de sesión exitoso. Vacío si nunca ha entrado.';
COMMENT ON TABLE app.usuario_area IS 'Áreas (categorías) de cada usuario. El operario omnicanal tiene una fila por cada categoría.';
COMMENT ON COLUMN app.usuario_area.usuario_id IS 'Usuario al que se asigna el área.';
COMMENT ON COLUMN app.usuario_area.categoria_id IS 'Área (categoría) asignada.';
COMMENT ON COLUMN app.usuario_area.asignada_por IS 'Usuario de jefatura o administración que asignó el área. Vacío si ese usuario se eliminó.';
COMMENT ON COLUMN app.usuario_area.asignada_en IS 'Fecha y hora de la asignación.';
COMMENT ON TABLE app.categoria IS 'Categorías (áreas) de productos perecibles, con su calendario de retiro y el período n de la VPD. Se unen con el DW por la llave de negocio codigo = dw.dim_producto.categoria_codigo.';
COMMENT ON COLUMN app.categoria.categoria_id IS 'Llave sustituta de la categoría (autoincremental).';
COMMENT ON COLUMN app.categoria.codigo IS 'Código de la categoría (llave de negocio), en minúsculas y con guion bajo (ej.: lacteos).';
COMMENT ON COLUMN app.categoria.nombre IS 'Nombre de la categoría para mostrar (ej.: Lácteos).';
COMMENT ON COLUMN app.categoria.dias_anticipacion IS 'Días antes del vencimiento en que el producto debe salir de sala (calendario de retiro)';
COMMENT ON COLUMN app.categoria.dias_vpd IS 'n: cantidad de días usados para calcular la venta promedio diaria (RF-25)';
COMMENT ON COLUMN app.categoria.activo IS 'Falso si la categoría no se usa: el ETL rechaza productos de categorías inactivas y la aplicación no la ofrece como área.';
COMMENT ON COLUMN app.categoria.actualizado_en IS 'Fecha y hora del último cambio de los días de anticipación (lo registra el ETL al cargar el calendario de retiro).';
COMMENT ON TABLE app.umbral_riesgo IS 'IR < medio → bajo; medio ≤ IR < alto → medio; IR ≥ alto → alto';
COMMENT ON COLUMN app.umbral_riesgo.categoria_id IS 'Categoría a la que aplican los umbrales (una fila por categoría).';
COMMENT ON COLUMN app.umbral_riesgo.umbral_medio IS 'IR desde el cual el nivel es medio (entre 0 y 1, menor que el umbral alto).';
COMMENT ON COLUMN app.umbral_riesgo.umbral_alto IS 'IR desde el cual el nivel es alto y se genera una alerta (entre 0 y 1).';
COMMENT ON COLUMN app.umbral_riesgo.actualizado_en IS 'Fecha y hora del último cambio de los umbrales.';
COMMENT ON COLUMN app.umbral_riesgo.actualizado_por IS 'Usuario que hizo el último cambio de los umbrales. Vacío si conservan los valores iniciales.';
COMMENT ON TABLE app.alerta IS 'Alertas de productos en riesgo: las crea el ETL cuando el nivel es alto (automáticas) o las envía la jefatura con una instrucción (RF-39). El personal las revisa y las atiende registrando la acción (RF-41).';
COMMENT ON COLUMN app.alerta.alerta_id IS 'Llave sustituta de la alerta (autoincremental).';
COMMENT ON COLUMN app.alerta.producto_key IS 'Producto en riesgo (dimensión producto del DW).';
COMMENT ON COLUMN app.alerta.fecha_key IS 'Fecha de cálculo del índice que originó la alerta (dimensión tiempo del DW).';
COMMENT ON COLUMN app.alerta.indice_riesgo IS 'IR del producto en esa fecha de cálculo (entre 0 y 1).';
COMMENT ON COLUMN app.alerta.unidades_riesgo IS 'UR del producto en esa fecha de cálculo: unidades que habría que retirar si no se actúa.';
COMMENT ON COLUMN app.alerta.estado IS 'pendiente: sin revisar; revisada: alguien la vio; atendida: se registró la acción realizada.';
COMMENT ON COLUMN app.alerta.usuario_id IS 'Usuario que hizo el último cambio de estado (la revisó o la atendió). Vacío mientras está pendiente.';
COMMENT ON COLUMN app.alerta.creada_en IS 'Fecha y hora de creación de la alerta.';
COMMENT ON COLUMN app.alerta.actualizada_en IS 'Fecha y hora del último cambio (estado, instrucción o nuevo cálculo del índice).';
COMMENT ON COLUMN app.alerta.origen IS 'automatica: la crea el ETL por riesgo alto; jefatura: la envía la jefatura';
COMMENT ON COLUMN app.alerta.instruccion IS 'Instrucción de la jefatura: retirar, rebajar, reubicar o revisar (la última enviada)';
COMMENT ON COLUMN app.alerta.comentario IS 'Comentario de la jefatura que acompaña la instrucción (opcional).';
COMMENT ON COLUMN app.alerta.lote IS 'Lote al que se refiere la instrucción (opcional)';
COMMENT ON COLUMN app.alerta.enviada_por IS 'Usuario de jefatura o administración que envió la instrucción. Vacío si no hay instrucción.';
COMMENT ON COLUMN app.alerta.enviada_en IS 'Fecha y hora en que se envió la instrucción. Vacío si no hay instrucción.';
COMMENT ON COLUMN app.alerta.accion IS 'Acción registrada al atender: retiro, rebaja, reubicacion o sin_accion';
COMMENT ON COLUMN app.alerta.unidades_accion IS 'Unidades retiradas, rebajadas o reubicadas al atender. Con sin_accion es 0 o vacío.';
COMMENT ON COLUMN app.alerta.comentario_atencion IS 'Comentario del trabajador al atender la alerta (opcional).';
COMMENT ON COLUMN app.alerta.atendida_en IS 'Fecha y hora en que la alerta pasó a atendida (la registra un trigger si no se informa).';
COMMENT ON TABLE app.registro_acceso IS 'Intentos de inicio de sesión en la API (exitosos y fallidos)';
COMMENT ON COLUMN app.registro_acceso.acceso_id IS 'Llave sustituta del intento (autoincremental).';
COMMENT ON COLUMN app.registro_acceso.fecha IS 'Fecha y hora del intento de inicio de sesión.';
COMMENT ON COLUMN app.registro_acceso.username IS 'Nombre de usuario ingresado, en minúsculas (aunque no exista).';
COMMENT ON COLUMN app.registro_acceso.usuario_id IS 'Usuario al que corresponde el nombre ingresado. Vacío si no existe ningún usuario con ese nombre.';
COMMENT ON COLUMN app.registro_acceso.exito IS 'Verdadero si la contraseña era correcta y el usuario estaba activo.';
COMMENT ON COLUMN app.registro_acceso.ip IS 'Dirección IP de origen de la solicitud, tal como la recibe la API (IPv4 o IPv6).';
COMMENT ON COLUMN app.registro_acceso.agente IS 'Encabezado User-Agent del cliente (app, navegador o herramienta), hasta 300 caracteres.';
COMMENT ON TABLE app.etl_ejecucion IS 'Bitácora del ETL (RF-12): una fila por ejecución, con su estado y totales. Resumen en app.v_bitacora_etl.';
COMMENT ON COLUMN app.etl_ejecucion.ejecucion_id IS 'Llave sustituta de la ejecución (autoincremental). Los hechos del DW la guardan en ejecucion_id, sin llave foránea.';
COMMENT ON COLUMN app.etl_ejecucion.inicio IS 'Fecha y hora de inicio.';
COMMENT ON COLUMN app.etl_ejecucion.fin IS 'Fecha y hora de término. Vacío mientras está en curso.';
COMMENT ON COLUMN app.etl_ejecucion.origen IS 'manual: la ejecutó una persona; programada: la ejecutó la carga diaria automática.';
COMMENT ON COLUMN app.etl_ejecucion.estado IS 'en_curso; exitoso: sin rechazos; con_rechazos: hubo registros rechazados; con_errores: algún archivo no se pudo leer; fallido: la ejecución se interrumpió y se deshizo.';
COMMENT ON COLUMN app.etl_ejecucion.archivos_procesados IS 'Archivos leídos y cargados en esta ejecución.';
COMMENT ON COLUMN app.etl_ejecucion.archivos_omitidos IS 'Archivos que no se cargaron porque ya se habían procesado antes (mismo hash SHA-256, RF-13).';
COMMENT ON COLUMN app.etl_ejecucion.registros_leidos IS 'Filas de datos leídas de los archivos procesados.';
COMMENT ON COLUMN app.etl_ejecucion.registros_validos IS 'Filas que pasaron la validación.';
COMMENT ON COLUMN app.etl_ejecucion.registros_rechazados IS 'Filas rechazadas por la validación (detalle en app.etl_rechazo).';
COMMENT ON COLUMN app.etl_ejecucion.registros_insertados IS 'Filas válidas nuevas en la base (en productos y calendario de retiro, también las que cambiaron).';
COMMENT ON COLUMN app.etl_ejecucion.registros_existentes IS 'Filas válidas que ya estaban en la base con la misma llave, por lo que no se agregaron.';
COMMENT ON COLUMN app.etl_ejecucion.fecha_calculo IS 'Fecha de corte del índice de riesgo calculado en esta ejecución.';
COMMENT ON COLUMN app.etl_ejecucion.productos_evaluados IS 'Productos a los que se calculó el índice.';
COMMENT ON COLUMN app.etl_ejecucion.alertas_generadas IS 'Productos que quedaron en riesgo alto en el cálculo.';
COMMENT ON COLUMN app.etl_ejecucion.mensaje IS 'Errores de archivo o causa de la falla. Vacío si no hubo.';
COMMENT ON TABLE app.etl_archivo IS 'Archivos procesados por el ETL: una fila por archivo cargado, con su hash para no cargarlo dos veces (RF-13).';
COMMENT ON COLUMN app.etl_archivo.archivo_id IS 'Llave sustituta del archivo (autoincremental).';
COMMENT ON COLUMN app.etl_archivo.ejecucion_id IS 'Ejecución que procesó el archivo.';
COMMENT ON COLUMN app.etl_archivo.nombre IS 'Nombre del archivo.';
COMMENT ON COLUMN app.etl_archivo.tipo IS 'Tipo de archivo: calendario_retiro, productos, stock, ventas o merma.';
COMMENT ON COLUMN app.etl_archivo.hash_sha256 IS 'Hash SHA-256 del contenido (único): un archivo con el mismo contenido se omite.';
COMMENT ON COLUMN app.etl_archivo.filas_leidas IS 'Filas de datos leídas del archivo.';
COMMENT ON COLUMN app.etl_archivo.filas_validas IS 'Filas que pasaron la validación.';
COMMENT ON COLUMN app.etl_archivo.filas_rechazadas IS 'Filas rechazadas (detalle en app.etl_rechazo).';
COMMENT ON COLUMN app.etl_archivo.filas_insertadas IS 'Filas válidas nuevas en la base (en productos y calendario de retiro, también las que cambiaron).';
COMMENT ON COLUMN app.etl_archivo.procesado_en IS 'Fecha y hora en que se procesó.';
COMMENT ON TABLE app.etl_rechazo IS 'Registros rechazados por el ETL (RF-10, RF-11): una fila por registro con su motivo, o por archivo si no se pudo leer.';
COMMENT ON COLUMN app.etl_rechazo.rechazo_id IS 'Llave sustituta del rechazo (autoincremental).';
COMMENT ON COLUMN app.etl_rechazo.ejecucion_id IS 'Ejecución en que se produjo el rechazo.';
COMMENT ON COLUMN app.etl_rechazo.archivo IS 'Nombre del archivo de origen.';
COMMENT ON COLUMN app.etl_rechazo.tipo IS 'Tipo de archivo: calendario_retiro, productos, stock, ventas o merma.';
COMMENT ON COLUMN app.etl_rechazo.fila IS 'Número de fila en el archivo (1 = encabezado). Vacío si se rechazó el archivo completo.';
COMMENT ON COLUMN app.etl_rechazo.motivo IS 'Motivo del rechazo (ej.: fecha futura, SKU que no existe en el maestro, registro duplicado).';
COMMENT ON COLUMN app.etl_rechazo.datos IS 'Valores originales de la fila rechazada, como documento JSON. Vacío si se rechazó el archivo completo.';
