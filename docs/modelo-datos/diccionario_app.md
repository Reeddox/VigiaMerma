# Diccionario de datos · Aplicación (esquema `app`)

Generado desde la base con `python -m merma_etl exportar-modelo`; no editar a mano.

Modelo relacional de la aplicación, en tercera forma normal: usuarios, roles y áreas, categorías y umbrales del índice, alertas, registro de accesos y bitácora del ETL.

`app.alerta` apunta a dos dimensiones del DW (`dw.dim_producto` y `dw.dim_tiempo`): son las únicas relaciones entre esquemas, y van de `app` hacia `dw`, nunca al revés (el DW es autocontenido). Esas dos dimensiones aparecen aquí solo con su llave; su detalle está en `diccionario_dw.md`.

## Diagrama

```mermaid
erDiagram
    dw_dim_tiempo {
        integer fecha_key PK
    }
    dw_dim_producto {
        integer producto_key PK
    }
    rol {
        smallint rol_id PK
        varchar nombre
        text descripcion
    }
    usuario {
        integer usuario_id PK
        varchar username
        varchar nombre
        varchar email
        varchar password_hash
        smallint rol_id FK
        boolean activo
        timestamp creado_en
        timestamp ultimo_acceso
    }
    usuario_area {
        integer usuario_id PK,FK
        smallint categoria_id PK,FK
        integer asignada_por FK
        timestamp asignada_en
    }
    categoria {
        smallint categoria_id PK
        varchar codigo
        varchar nombre
        integer dias_anticipacion
        integer dias_vpd
        boolean activo
        timestamp actualizado_en
    }
    umbral_riesgo {
        smallint categoria_id PK,FK
        numeric umbral_medio
        numeric umbral_alto
        timestamp actualizado_en
        integer actualizado_por FK
    }
    alerta {
        integer alerta_id PK
        integer producto_key FK
        integer fecha_key FK
        numeric indice_riesgo
        numeric unidades_riesgo
        varchar estado
        integer usuario_id FK
        timestamp creada_en
        timestamp actualizada_en
        varchar origen
        varchar instruccion
        text comentario
        varchar lote
        integer enviada_por FK
        timestamp enviada_en
        varchar accion
        numeric unidades_accion
        text comentario_atencion
        timestamp atendida_en
    }
    registro_acceso {
        bigint acceso_id PK
        timestamp fecha
        varchar username
        integer usuario_id FK
        boolean exito
        varchar ip
        text agente
    }
    etl_ejecucion {
        integer ejecucion_id PK
        timestamp inicio
        timestamp fin
        varchar origen
        varchar estado
        integer archivos_procesados
        integer archivos_omitidos
        integer registros_leidos
        integer registros_validos
        integer registros_rechazados
        integer registros_insertados
        integer registros_existentes
        date fecha_calculo
        integer productos_evaluados
        integer alertas_generadas
        text mensaje
    }
    etl_archivo {
        integer archivo_id PK
        integer ejecucion_id FK
        varchar nombre
        varchar tipo
        char hash_sha256
        integer filas_leidas
        integer filas_validas
        integer filas_rechazadas
        integer filas_insertadas
        timestamp procesado_en
    }
    etl_rechazo {
        bigint rechazo_id PK
        integer ejecucion_id FK
        varchar archivo
        varchar tipo
        integer fila
        text motivo
        jsonb datos
    }
    rol ||..o{ usuario : "rol_id"
    usuario o|..o{ usuario_area : "asignada_por"
    categoria ||--o{ usuario_area : "categoria_id"
    usuario ||--o{ usuario_area : "usuario_id"
    usuario o|..o{ umbral_riesgo : "actualizado_por"
    categoria ||--o| umbral_riesgo : "categoria_id"
    usuario o|..o{ alerta : "usuario_id"
    usuario o|..o{ alerta : "enviada_por"
    dw_dim_producto ||..o{ alerta : "producto_key"
    dw_dim_tiempo ||..o{ alerta : "fecha_key"
    usuario o|..o{ registro_acceso : "usuario_id"
    etl_ejecucion ||..o{ etl_archivo : "ejecucion_id"
    etl_ejecucion ||..o{ etl_rechazo : "ejecucion_id"
```

Línea continua: relación identificante (la llave foránea forma parte de la PK). Línea punteada: no identificante.

## Entidades

| Tabla física | Entidad lógica (erwin) | Tipo | Llave primaria | Descripción |
|---|---|---|---|---|
| `dw.dim_tiempo` | Tiempo | Referencia (dw) | fecha_key | Definida en `dw_erwin.sql`; aquí solo su llave, para las relaciones entre esquemas. |
| `dw.dim_producto` | Producto | Referencia (dw) | producto_key | Definida en `dw_erwin.sql`; aquí solo su llave, para las relaciones entre esquemas. |
| `rol` | Rol | Tabla | rol_id | Roles de la aplicación: operativo (personal de sala), jefatura y administrador. Definen qué puede ver y hacer cada usuario. |
| `usuario` | Usuario | Tabla | usuario_id | Usuarios de la aplicación y de la API. Un usuario inactivo no puede iniciar sesión, y su sesión abierta deja de valer. |
| `usuario_area` | Área del Usuario | Tabla | usuario_id, categoria_id | Áreas (categorías) de cada usuario. El operario omnicanal tiene una fila por cada categoría. |
| `categoria` | Categoría | Tabla | categoria_id | Categorías (áreas) de productos perecibles, con su calendario de retiro y el período n de la VPD. Se unen con el DW por la llave de negocio codigo = dw.dim_producto.categoria_codigo. |
| `umbral_riesgo` | Umbral de Riesgo | Tabla | categoria_id | IR < medio → bajo; medio ≤ IR < alto → medio; IR ≥ alto → alto |
| `alerta` | Alerta | Tabla | alerta_id | Alertas de productos en riesgo: las crea el ETL cuando el nivel es alto (automáticas) o las envía la jefatura con una instrucción (RF-39). El personal las revisa y las atiende registrando la acción (RF-41). |
| `registro_acceso` | Registro de Acceso | Tabla | acceso_id | Intentos de inicio de sesión en la API (exitosos y fallidos) |
| `etl_ejecucion` | Ejecución ETL | Tabla | ejecucion_id | Bitácora del ETL (RF-12): una fila por ejecución, con su estado y totales. Resumen en app.v_bitacora_etl. |
| `etl_archivo` | Archivo Cargado | Tabla | archivo_id | Archivos procesados por el ETL: una fila por archivo cargado, con su hash para no cargarlo dos veces (RF-13). |
| `etl_rechazo` | Registro Rechazado | Tabla | rechazo_id | Registros rechazados por el ETL (RF-10, RF-11): una fila por registro con su motivo, o por archivo si no se pudo leer. |

## Relaciones

| Restricción | Padre (1) | Hijo (N) | Columnas | Tipo | Cardinalidad |
|---|---|---|---|---|---|
| `usuario_rol_id_fkey` | rol | usuario | rol_id | No identificante | 1 a 0..N |
| `usuario_area_asignada_por_fkey` | usuario | usuario_area | asignada_por | No identificante | 0..1 a 0..N |
| `usuario_area_categoria_id_fkey` | categoria | usuario_area | categoria_id | Identificante | 1 a 0..N |
| `usuario_area_usuario_id_fkey` | usuario | usuario_area | usuario_id | Identificante | 1 a 0..N |
| `umbral_riesgo_actualizado_por_fkey` | usuario | umbral_riesgo | actualizado_por | No identificante | 0..1 a 0..N |
| `umbral_riesgo_categoria_id_fkey` | categoria | umbral_riesgo | categoria_id | Identificante | 1 a 0..1 |
| `alerta_usuario_id_fkey` | usuario | alerta | usuario_id | No identificante | 0..1 a 0..N |
| `fk_alerta_enviada_por` | usuario | alerta | enviada_por | No identificante | 0..1 a 0..N |
| `fk_alerta_producto` | dw.dim_producto | alerta | producto_key | No identificante | 1 a 0..N |
| `fk_alerta_tiempo` | dw.dim_tiempo | alerta | fecha_key | No identificante | 1 a 0..N |
| `registro_acceso_usuario_id_fkey` | usuario | registro_acceso | usuario_id | No identificante | 0..1 a 0..N |
| `etl_archivo_ejecucion_id_fkey` | etl_ejecucion | etl_archivo | ejecucion_id | No identificante | 1 a 0..N |
| `etl_rechazo_ejecucion_id_fkey` | etl_ejecucion | etl_rechazo | ejecucion_id | No identificante | 1 a 0..N |

## `rol` · Rol

Roles de la aplicación: operativo (personal de sala), jefatura y administrador. Definen qué puede ver y hacer cada usuario.

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `rol_id` | Rol | smallint (smallserial) | Número entero | No | PK |  | Llave sustituta del rol (autoincremental). |
| `nombre` | Nombre | varchar(30) | Texto | No |  | `rol_nombre_key` (única) | Nombre del rol (llave de negocio): operativo, jefatura o administrador. |
| `descripcion` | Descripción | text | Texto | Sí |  |  | Qué hace el rol en la aplicación. |

## `usuario` · Usuario

Usuarios de la aplicación y de la API. Un usuario inactivo no puede iniciar sesión, y su sesión abierta deja de valer.

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `usuario_id` | Usuario | integer (serial) | Número entero | No | PK |  | Llave sustituta del usuario (autoincremental). |
| `username` | Nombre de Usuario | varchar(50) | Texto | No |  | `usuario_username_key` (única) | Nombre de usuario para iniciar sesión (llave de negocio). Se compara sin distinguir mayúsculas. |
| `nombre` | Nombre | varchar(100) | Texto | No |  |  | Nombre completo de la persona. |
| `email` | Correo Electrónico | varchar(150) | Texto | Sí |  | `usuario_email_key` (única) | Correo electrónico (opcional, único). |
| `password_hash` | Hash de Contraseña | varchar(100) | Texto | No |  |  | Hash bcrypt de la contraseña; la contraseña nunca se guarda en texto plano (RNF-02). |
| `rol_id` | Rol | smallint | Número entero | No | FK → rol |  | Rol del usuario. |
| `activo` | Activo | boolean · por defecto true | Sí/No | No |  |  | Falso si el usuario fue desactivado: no puede iniciar sesión. Los usuarios se desactivan, no se borran. |
| `creado_en` | Fecha de Creación | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora de creación del usuario. |
| `ultimo_acceso` | Último Acceso | timestamp with time zone | Fecha y hora | Sí |  |  | Fecha y hora del último inicio de sesión exitoso. Vacío si nunca ha entrado. |

## `usuario_area` · Área del Usuario

Áreas (categorías) de cada usuario. El operario omnicanal tiene una fila por cada categoría.

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `usuario_id` | Usuario | integer | Número entero | No | PK, FK → usuario |  | Usuario al que se asigna el área. |
| `categoria_id` | Categoría | smallint | Número entero | No | PK, FK → categoria |  | Área (categoría) asignada. |
| `asignada_por` | Asignada Por | integer | Número entero | Sí | FK → usuario |  | Usuario de jefatura o administración que asignó el área. Vacío si ese usuario se eliminó. |
| `asignada_en` | Fecha de Asignación | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora de la asignación. |

Índices:

- `ix_usuario_area_categoria`: `(categoria_id)`

## `categoria` · Categoría

Categorías (áreas) de productos perecibles, con su calendario de retiro y el período n de la VPD. Se unen con el DW por la llave de negocio codigo = dw.dim_producto.categoria_codigo.

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `categoria_id` | Categoría | smallint (smallserial) | Número entero | No | PK |  | Llave sustituta de la categoría (autoincremental). |
| `codigo` | Código | varchar(40) | Texto | No |  | `categoria_codigo_key` (única) | Código de la categoría (llave de negocio), en minúsculas y con guion bajo (ej.: lacteos). |
| `nombre` | Nombre | varchar(80) | Texto | No |  |  | Nombre de la categoría para mostrar (ej.: Lácteos). |
| `dias_anticipacion` | Días de Anticipación | integer · por defecto 0 | Número entero | No |  | `categoria_dias_anticipacion_check` | Días antes del vencimiento en que el producto debe salir de sala (calendario de retiro) |
| `dias_vpd` | Días para VPD | integer · por defecto 7 | Número entero | No |  | `categoria_dias_vpd_check` | n: cantidad de días usados para calcular la venta promedio diaria (RF-25) |
| `activo` | Activo | boolean · por defecto true | Sí/No | No |  |  | Falso si la categoría no se usa: el ETL rechaza productos de categorías inactivas y la aplicación no la ofrece como área. |
| `actualizado_en` | Fecha de Actualización | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora del último cambio de los días de anticipación (lo registra el ETL al cargar el calendario de retiro). |

Reglas de validación:

- `categoria_dias_anticipacion_check`: `CHECK ((dias_anticipacion >= 0))`
- `categoria_dias_vpd_check`: `CHECK ((dias_vpd BETWEEN 1 AND 90))`

## `umbral_riesgo` · Umbral de Riesgo

IR < medio → bajo; medio ≤ IR < alto → medio; IR ≥ alto → alto

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `categoria_id` | Categoría | smallint | Número entero | No | PK, FK → categoria |  | Categoría a la que aplican los umbrales (una fila por categoría). |
| `umbral_medio` | Umbral Medio | numeric(4,3) · por defecto 0.250 | Número decimal | No |  | `umbral_orden` | IR desde el cual el nivel es medio (entre 0 y 1, menor que el umbral alto). |
| `umbral_alto` | Umbral Alto | numeric(4,3) · por defecto 0.500 | Número decimal | No |  | `umbral_orden` | IR desde el cual el nivel es alto y se genera una alerta (entre 0 y 1). |
| `actualizado_en` | Fecha de Actualización | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora del último cambio de los umbrales. |
| `actualizado_por` | Actualizado Por | integer | Número entero | Sí | FK → usuario |  | Usuario que hizo el último cambio de los umbrales. Vacío si conservan los valores iniciales. |

Reglas de validación:

- `umbral_orden`: `CHECK (((umbral_medio > 0) AND (umbral_medio < umbral_alto) AND (umbral_alto <= 1)))`

## `alerta` · Alerta

Alertas de productos en riesgo: las crea el ETL cuando el nivel es alto (automáticas) o las envía la jefatura con una instrucción (RF-39). El personal las revisa y las atiende registrando la acción (RF-41).

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `alerta_id` | Alerta | integer (serial) | Número entero | No | PK |  | Llave sustituta de la alerta (autoincremental). |
| `producto_key` | Producto | integer | Número entero | No | FK → dw.dim_producto |  | Producto en riesgo (dimensión producto del DW). |
| `fecha_key` | Fecha | integer | Número entero | No | FK → dw.dim_tiempo |  | Fecha de cálculo del índice que originó la alerta (dimensión tiempo del DW). |
| `indice_riesgo` | Índice de Riesgo | numeric(5,4) | Número decimal | No |  | `alerta_indice_riesgo_check` | IR del producto en esa fecha de cálculo (entre 0 y 1). |
| `unidades_riesgo` | Unidades en Riesgo | numeric(12,3) | Número decimal | No |  | `alerta_unidades_riesgo_check` | UR del producto en esa fecha de cálculo: unidades que habría que retirar si no se actúa. |
| `estado` | Estado | varchar(10) · por defecto 'pendiente' | Texto | No |  | `alerta_estado_check`, `ck_alerta_atencion`, `ck_alerta_atendida_en` | pendiente: sin revisar; revisada: alguien la vio; atendida: se registró la acción realizada. |
| `usuario_id` | Usuario | integer | Número entero | Sí | FK → usuario |  | Usuario que hizo el último cambio de estado (la revisó o la atendió). Vacío mientras está pendiente. |
| `creada_en` | Fecha de Creación | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora de creación de la alerta. |
| `actualizada_en` | Fecha de Actualización | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora del último cambio (estado, instrucción o nuevo cálculo del índice). |
| `origen` | Origen | varchar(10) · por defecto 'automatica' | Texto | No |  | `ck_alerta_jefatura`, `ck_alerta_origen` | automatica: la crea el ETL por riesgo alto; jefatura: la envía la jefatura |
| `instruccion` | Instrucción | varchar(10) | Texto | Sí |  | `ck_alerta_envio`, `ck_alerta_instruccion`, `ck_alerta_jefatura`, `ck_alerta_lote` | Instrucción de la jefatura: retirar, rebajar, reubicar o revisar (la última enviada) |
| `comentario` | Comentario | text | Texto | Sí |  |  | Comentario de la jefatura que acompaña la instrucción (opcional). |
| `lote` | Lote | varchar(30) | Texto | Sí |  | `ck_alerta_lote` | Lote al que se refiere la instrucción (opcional) |
| `enviada_por` | Enviada Por | integer | Número entero | Sí | FK → usuario | `ck_alerta_envio` | Usuario de jefatura o administración que envió la instrucción. Vacío si no hay instrucción. |
| `enviada_en` | Fecha de Envío | timestamp with time zone | Fecha y hora | Sí |  | `ck_alerta_envio` | Fecha y hora en que se envió la instrucción. Vacío si no hay instrucción. |
| `accion` | Acción | varchar(12) | Texto | Sí |  | `ck_alerta_accion`, `ck_alerta_atencion`, `ck_alerta_sin_accion`, `ck_alerta_unidades_con_accion` | Acción registrada al atender: retiro, rebaja, reubicacion o sin_accion |
| `unidades_accion` | Unidades de la Acción | numeric(12,3) | Número decimal | Sí |  | `ck_alerta_atencion`, `ck_alerta_sin_accion`, `ck_alerta_unidades_accion`, `ck_alerta_unidades_con_accion` | Unidades retiradas, rebajadas o reubicadas al atender. Con sin_accion es 0 o vacío. |
| `comentario_atencion` | Comentario de la Atención | text | Texto | Sí |  | `ck_alerta_atencion` | Comentario del trabajador al atender la alerta (opcional). |
| `atendida_en` | Fecha de Atención | timestamp with time zone | Fecha y hora | Sí |  | `ck_alerta_atendida_en` | Fecha y hora en que la alerta pasó a atendida (la registra un trigger si no se informa). |

Reglas de validación:

- `alerta_estado_check`: `CHECK (((estado) IN ('pendiente', 'revisada', 'atendida')))`
- `alerta_indice_riesgo_check`: `CHECK ((indice_riesgo BETWEEN 0 AND 1))`
- `alerta_unidades_riesgo_check`: `CHECK ((unidades_riesgo >= 0))`
- `ck_alerta_accion`: `CHECK (((accion) IN ('retiro', 'rebaja', 'reubicacion', 'sin_accion')))`
- `ck_alerta_atencion`: `CHECK ((((estado) = 'atendida') OR ((accion IS NULL) AND (unidades_accion IS NULL) AND (comentario_atencion IS NULL))))`
- `ck_alerta_atendida_en`: `CHECK ((((estado) = 'atendida') = (atendida_en IS NOT NULL)))`
- `ck_alerta_envio`: `CHECK ((((instruccion IS NULL) = (enviada_en IS NULL)) AND ((instruccion IS NULL) = (enviada_por IS NULL))))`
- `ck_alerta_instruccion`: `CHECK (((instruccion) IN ('retirar', 'rebajar', 'reubicar', 'revisar')))`
- `ck_alerta_jefatura`: `CHECK ((((origen) <> 'jefatura') OR (instruccion IS NOT NULL)))`
- `ck_alerta_lote`: `CHECK (((lote IS NULL) OR (instruccion IS NOT NULL)))`
- `ck_alerta_origen`: `CHECK (((origen) IN ('automatica', 'jefatura')))`
- `ck_alerta_sin_accion`: `CHECK ((((accion) IS DISTINCT FROM 'sin_accion') OR (COALESCE(unidades_accion, 0) = 0)))`
- `ck_alerta_unidades_accion`: `CHECK ((unidades_accion >= 0))`
- `ck_alerta_unidades_con_accion`: `CHECK (((unidades_accion IS NULL) OR (accion IS NOT NULL)))`

Índices:

- `ix_alerta_estado`: `(estado, fecha_key)`
- `ix_alerta_sin_atender`: `(producto_key) WHERE ((estado) <> 'atendida')`
- `uq_alerta_automatica` (único): `(producto_key, fecha_key) WHERE ((origen) = 'automatica')`

## `registro_acceso` · Registro de Acceso

Intentos de inicio de sesión en la API (exitosos y fallidos)

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `acceso_id` | Acceso | bigint (bigserial) | Número entero | No | PK |  | Llave sustituta del intento (autoincremental). |
| `fecha` | Fecha | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora del intento de inicio de sesión. |
| `username` | Nombre de Usuario | varchar(50) | Texto | No |  |  | Nombre de usuario ingresado, en minúsculas (aunque no exista). |
| `usuario_id` | Usuario | integer | Número entero | Sí | FK → usuario |  | Usuario al que corresponde el nombre ingresado. Vacío si no existe ningún usuario con ese nombre. |
| `exito` | Éxito | boolean | Sí/No | No |  |  | Verdadero si la contraseña era correcta y el usuario estaba activo. |
| `ip` | Dirección IP | varchar(45) | Texto | Sí |  |  | Dirección IP de origen de la solicitud, tal como la recibe la API (IPv4 o IPv6). |
| `agente` | Agente de Usuario | text | Texto | Sí |  |  | Encabezado User-Agent del cliente (app, navegador o herramienta), hasta 300 caracteres. |

Índices:

- `ix_registro_acceso_fecha`: `(fecha DESC)`

## `etl_ejecucion` · Ejecución ETL

Bitácora del ETL (RF-12): una fila por ejecución, con su estado y totales. Resumen en app.v_bitacora_etl.

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `ejecucion_id` | Ejecución ETL | integer (serial) | Número entero | No | PK |  | Llave sustituta de la ejecución (autoincremental). Los hechos del DW la guardan en ejecucion_id, sin llave foránea. |
| `inicio` | Inicio | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora de inicio. |
| `fin` | Fin | timestamp with time zone | Fecha y hora | Sí |  |  | Fecha y hora de término. Vacío mientras está en curso. |
| `origen` | Origen | varchar(12) · por defecto 'manual' | Texto | No |  | `etl_ejecucion_origen_check` | manual: la ejecutó una persona; programada: la ejecutó la carga diaria automática. |
| `estado` | Estado | varchar(15) · por defecto 'en_curso' | Texto | No |  | `etl_ejecucion_estado_check` | en_curso; exitoso: sin rechazos; con_rechazos: hubo registros rechazados; con_errores: algún archivo no se pudo leer; fallido: la ejecución se interrumpió y se deshizo. |
| `archivos_procesados` | Archivos Procesados | integer · por defecto 0 | Número entero | No |  |  | Archivos leídos y cargados en esta ejecución. |
| `archivos_omitidos` | Archivos Omitidos | integer · por defecto 0 | Número entero | No |  |  | Archivos que no se cargaron porque ya se habían procesado antes (mismo hash SHA-256, RF-13). |
| `registros_leidos` | Registros Leidos | integer · por defecto 0 | Número entero | No |  |  | Filas de datos leídas de los archivos procesados. |
| `registros_validos` | Registros Validos | integer · por defecto 0 | Número entero | No |  |  | Filas que pasaron la validación. |
| `registros_rechazados` | Registros Rechazados | integer · por defecto 0 | Número entero | No |  |  | Filas rechazadas por la validación (detalle en app.etl_rechazo). |
| `registros_insertados` | Registros Insertados | integer · por defecto 0 | Número entero | No |  |  | Filas válidas nuevas en la base (en productos y calendario de retiro, también las que cambiaron). |
| `registros_existentes` | Registros Existentes | integer · por defecto 0 | Número entero | No |  |  | Filas válidas que ya estaban en la base con la misma llave, por lo que no se agregaron. |
| `fecha_calculo` | Fecha de Cálculo | date | Fecha | Sí |  |  | Fecha de corte del índice de riesgo calculado en esta ejecución. |
| `productos_evaluados` | Productos Evaluados | integer · por defecto 0 | Número entero | No |  |  | Productos a los que se calculó el índice. |
| `alertas_generadas` | Alertas Generadas | integer · por defecto 0 | Número entero | No |  |  | Productos que quedaron en riesgo alto en el cálculo. |
| `mensaje` | Mensaje | text | Texto | Sí |  |  | Errores de archivo o causa de la falla. Vacío si no hubo. |

Reglas de validación:

- `etl_ejecucion_estado_check`: `CHECK (((estado) IN ('en_curso', 'exitoso', 'con_rechazos', 'con_errores', 'fallido')))`
- `etl_ejecucion_origen_check`: `CHECK (((origen) IN ('manual', 'programada')))`

## `etl_archivo` · Archivo Cargado

Archivos procesados por el ETL: una fila por archivo cargado, con su hash para no cargarlo dos veces (RF-13).

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `archivo_id` | Archivo | integer (serial) | Número entero | No | PK |  | Llave sustituta del archivo (autoincremental). |
| `ejecucion_id` | Ejecución ETL | integer | Número entero | No | FK → etl_ejecucion |  | Ejecución que procesó el archivo. |
| `nombre` | Nombre | varchar(255) | Texto | No |  |  | Nombre del archivo. |
| `tipo` | Tipo | varchar(20) | Texto | No |  |  | Tipo de archivo: calendario_retiro, productos, stock, ventas o merma. |
| `hash_sha256` | Hash SHA-256 | char(64) | Texto | No |  | `etl_archivo_hash_sha256_key` (única) | Hash SHA-256 del contenido (único): un archivo con el mismo contenido se omite. |
| `filas_leidas` | Filas Leidas | integer | Número entero | No |  |  | Filas de datos leídas del archivo. |
| `filas_validas` | Filas Validas | integer | Número entero | No |  |  | Filas que pasaron la validación. |
| `filas_rechazadas` | Filas Rechazadas | integer | Número entero | No |  |  | Filas rechazadas (detalle en app.etl_rechazo). |
| `filas_insertadas` | Filas Insertadas | integer | Número entero | No |  |  | Filas válidas nuevas en la base (en productos y calendario de retiro, también las que cambiaron). |
| `procesado_en` | Fecha de Proceso | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora en que se procesó. |

## `etl_rechazo` · Registro Rechazado

Registros rechazados por el ETL (RF-10, RF-11): una fila por registro con su motivo, o por archivo si no se pudo leer.

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `rechazo_id` | Rechazo | bigint (bigserial) | Número entero | No | PK |  | Llave sustituta del rechazo (autoincremental). |
| `ejecucion_id` | Ejecución ETL | integer | Número entero | No | FK → etl_ejecucion |  | Ejecución en que se produjo el rechazo. |
| `archivo` | Archivo | varchar(255) | Texto | No |  |  | Nombre del archivo de origen. |
| `tipo` | Tipo | varchar(20) | Texto | No |  |  | Tipo de archivo: calendario_retiro, productos, stock, ventas o merma. |
| `fila` | Fila | integer | Número entero | Sí |  |  | Número de fila en el archivo (1 = encabezado). Vacío si se rechazó el archivo completo. |
| `motivo` | Motivo | text | Texto | No |  |  | Motivo del rechazo (ej.: fecha futura, SKU que no existe en el maestro, registro duplicado). |
| `datos` | Datos | jsonb | Documento JSON | Sí |  |  | Valores originales de la fila rechazada, como documento JSON. Vacío si se rechazó el archivo completo. |

Índices:

- `ix_etl_rechazo_ejecucion`: `(ejecucion_id)`
