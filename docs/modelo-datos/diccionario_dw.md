# Diccionario de datos · Data warehouse (esquema `dw`)

Generado desde la base con `python -m merma_etl exportar-modelo`; no editar a mano.

## Diagrama

```mermaid
erDiagram
    dim_tiempo {
        integer fecha_key PK
        date fecha
        smallint dia
        smallint dia_semana
        varchar nombre_dia
        smallint semana_iso
        smallint anio_iso
        smallint mes
        varchar nombre_mes
        smallint trimestre
        smallint anio
        char anio_mes
        boolean es_fin_de_semana
    }
    dim_producto {
        integer producto_key PK
        varchar sku
        varchar descripcion
        varchar marca
        char unidad_medida
        integer costo_unitario
        varchar categoria_codigo
        varchar categoria_nombre
        smallint dias_anticipacion
        boolean activo
        timestamp fecha_alta
        timestamp fecha_actualizacion
        varchar ean
        smallint dias_anticipacion_producto
        varchar tipo_retiro
        varchar origen_dias
        varchar origen
    }
    dim_motivo {
        smallint motivo_key PK
        varchar codigo
        varchar descripcion
        boolean es_prevenible
    }
    hechos_inventario {
        integer fecha_key PK,FK
        integer producto_key PK,FK
        varchar lote PK
        integer fecha_vencimiento_key FK
        numeric stock
        integer ejecucion_id
        timestamp fecha_carga
    }
    hechos_ventas {
        integer fecha_key PK,FK
        integer producto_key PK,FK
        numeric unidades
        integer ejecucion_id
        timestamp fecha_carga
    }
    hechos_merma {
        bigint merma_key PK
        varchar folio
        integer fecha_key FK
        integer producto_key FK
        smallint motivo_key FK
        numeric cantidad
        bigint costo_total
        integer ejecucion_id
        timestamp fecha_carga
    }
    hechos_riesgo {
        integer fecha_key PK,FK
        integer producto_key PK,FK
        integer fecha_vencimiento_key FK
        numeric stock
        smallint lotes
        smallint dias_anticipacion
        smallint dias_vpd
        numeric vpd
        integer dias_hasta_vencimiento
        integer dhr
        numeric dc
        numeric ur
        numeric ir
        varchar nivel
        numeric umbral_medio
        numeric umbral_alto
        integer ejecucion_id
        timestamp fecha_calculo
        varchar estado_calculo
        smallint dias_historial
    }
    hechos_riesgo_lote {
        integer fecha_key PK,FK
        integer producto_key PK,FK
        varchar lote PK
        integer fecha_vencimiento_key FK
        numeric stock
        integer dhr
        numeric unidades_vendibles
        numeric ur
        integer ejecucion_id
        timestamp fecha_calculo
    }
    dim_producto ||--o{ hechos_inventario : "producto_key"
    dim_tiempo ||--o{ hechos_inventario : "fecha_key"
    dim_tiempo o|..o{ hechos_inventario : "fecha_vencimiento_key"
    dim_producto ||--o{ hechos_ventas : "producto_key"
    dim_tiempo ||--o{ hechos_ventas : "fecha_key"
    dim_motivo ||..o{ hechos_merma : "motivo_key"
    dim_producto ||..o{ hechos_merma : "producto_key"
    dim_tiempo ||..o{ hechos_merma : "fecha_key"
    dim_producto ||--o{ hechos_riesgo : "producto_key"
    dim_tiempo ||--o{ hechos_riesgo : "fecha_key"
    dim_tiempo o|..o{ hechos_riesgo : "fecha_vencimiento_key"
    dim_producto ||--o{ hechos_riesgo_lote : "producto_key"
    dim_tiempo ||--o{ hechos_riesgo_lote : "fecha_key"
    dim_tiempo ||..o{ hechos_riesgo_lote : "fecha_vencimiento_key"
```

Línea continua: relación identificante (la llave foránea forma parte de la PK). Línea punteada: no identificante.

## Entidades

| Tabla física | Entidad lógica (erwin) | Tipo | Llave primaria | Descripción |
|---|---|---|---|---|
| `dim_tiempo` | Tiempo | Dimensión | fecha_key | Dimensión tiempo: un registro por día calendario. Cumple dos roles: fecha del hecho y fecha de vencimiento. |
| `dim_producto` | Producto | Dimensión | producto_key | Dimensión producto: un registro por SKU perecible, con su categoría y criterio de retiro. SCD tipo 1 (se sobrescribe). |
| `dim_motivo` | Motivo de Merma | Dimensión | motivo_key | Dimensión motivo de merma (vencimiento, retiro por calendario, deterioro, etc.). |
| `hechos_inventario` | Inventario Diario | Hechos | fecha_key, producto_key, lote | Hechos de inventario: stock de cada lote de cada producto al cierre de cada día (snapshot periódico). |
| `hechos_ventas` | Venta Diaria | Hechos | fecha_key, producto_key | Hechos de ventas: unidades vendidas de cada producto en cada día. Un día sin registro equivale a 0. |
| `hechos_merma` | Registro de Merma | Hechos | merma_key | Hechos de merma: cada registro de merma informado por la sucursal (hecho transaccional). |
| `hechos_riesgo` | Indicador de Riesgo | Hechos | fecha_key, producto_key | Hechos de riesgo: indicadores del índice de riesgo de merma de cada producto en cada fecha de cálculo (snapshot periódico). |
| `hechos_riesgo_lote` | Riesgo por Lote | Hechos | fecha_key, producto_key, lote | Hechos de riesgo por lote: reparto FEFO de la venta esperada entre los lotes de cada producto y unidades de cada lote que habrá que retirar. |

## Relaciones

| Restricción | Padre (1) | Hijo (N) | Columnas | Tipo | Cardinalidad |
|---|---|---|---|---|---|
| `fk_inventario_producto` | dim_producto | hechos_inventario | producto_key | Identificante | 1 a 0..N |
| `fk_inventario_tiempo` | dim_tiempo | hechos_inventario | fecha_key | Identificante | 1 a 0..N |
| `fk_inventario_vencimiento` | dim_tiempo | hechos_inventario | fecha_vencimiento_key | No identificante | 0..1 a 0..N |
| `fk_ventas_producto` | dim_producto | hechos_ventas | producto_key | Identificante | 1 a 0..N |
| `fk_ventas_tiempo` | dim_tiempo | hechos_ventas | fecha_key | Identificante | 1 a 0..N |
| `fk_merma_motivo` | dim_motivo | hechos_merma | motivo_key | No identificante | 1 a 0..N |
| `fk_merma_producto` | dim_producto | hechos_merma | producto_key | No identificante | 1 a 0..N |
| `fk_merma_tiempo` | dim_tiempo | hechos_merma | fecha_key | No identificante | 1 a 0..N |
| `fk_riesgo_producto` | dim_producto | hechos_riesgo | producto_key | Identificante | 1 a 0..N |
| `fk_riesgo_tiempo` | dim_tiempo | hechos_riesgo | fecha_key | Identificante | 1 a 0..N |
| `fk_riesgo_vencimiento` | dim_tiempo | hechos_riesgo | fecha_vencimiento_key | No identificante | 0..1 a 0..N |
| `fk_riesgo_lote_producto` | dim_producto | hechos_riesgo_lote | producto_key | Identificante | 1 a 0..N |
| `fk_riesgo_lote_tiempo` | dim_tiempo | hechos_riesgo_lote | fecha_key | Identificante | 1 a 0..N |
| `fk_riesgo_lote_vencimiento` | dim_tiempo | hechos_riesgo_lote | fecha_vencimiento_key | No identificante | 1 a 0..N |

## `dim_tiempo` · Tiempo

Dimensión tiempo: un registro por día calendario. Cumple dos roles: fecha del hecho y fecha de vencimiento.

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `fecha_key` | Fecha | integer | Número entero | No | PK | `ck_dim_tiempo_key` | Llave de la fecha en formato AAAAMMDD (ej.: 20261027). |
| `fecha` | Fecha | date | Fecha | No |  | `uq_dim_tiempo_fecha` (única) | Fecha calendario. |
| `dia` | Día | smallint | Número entero | No |  | `ck_dim_tiempo_dia`, `ck_dim_tiempo_key` | Día del mes (1 a 31). |
| `dia_semana` | Día de la Semana | smallint | Número entero | No |  | `ck_dim_tiempo_dia_semana`, `ck_dim_tiempo_fin_semana` | Día de la semana ISO: 1 = lunes … 7 = domingo. |
| `nombre_dia` | Nombre del Día | varchar(10) | Texto | No |  |  | Nombre del día en español (lunes … domingo). |
| `semana_iso` | Semana ISO | smallint | Número entero | No |  | `ck_dim_tiempo_semana` | Número de semana ISO 8601 (1 a 53). |
| `anio_iso` | Año ISO | smallint | Número entero | No |  |  | Año al que pertenece la semana ISO (puede diferir del año calendario a fin o inicio de año). |
| `mes` | Mes | smallint | Número entero | No |  | `ck_dim_tiempo_key`, `ck_dim_tiempo_mes` | Mes del año (1 a 12). |
| `nombre_mes` | Nombre del Mes | varchar(10) | Texto | No |  |  | Nombre del mes en español. |
| `trimestre` | Trimestre | smallint | Número entero | No |  | `ck_dim_tiempo_trimestre` | Trimestre del año (1 a 4). |
| `anio` | Año | smallint | Número entero | No |  | `ck_dim_tiempo_anio`, `ck_dim_tiempo_key` | Año calendario. |
| `anio_mes` | Año Mes | char(7) | Texto | No |  | `ck_dim_tiempo_anio_mes` | Año y mes en formato AAAA-MM, para agrupar y ordenar por mes. |
| `es_fin_de_semana` | Es Fin de Semana | boolean | Sí/No | No |  | `ck_dim_tiempo_fin_semana` | Verdadero si es sábado o domingo. |

Reglas de validación:

- `ck_dim_tiempo_anio`: `CHECK ((anio BETWEEN 2000 AND 2100))`
- `ck_dim_tiempo_anio_mes`: `CHECK ((anio_mes ~ '^[0-9]{4}-(0[1-9]&#124;1[0-2])$'))`
- `ck_dim_tiempo_dia`: `CHECK ((dia BETWEEN 1 AND 31))`
- `ck_dim_tiempo_dia_semana`: `CHECK ((dia_semana BETWEEN 1 AND 7))`
- `ck_dim_tiempo_fin_semana`: `CHECK ((es_fin_de_semana = (dia_semana IN (6, 7))))`
- `ck_dim_tiempo_key`: `CHECK ((fecha_key = (((anio * 10000) + (mes * 100)) + dia)))`
- `ck_dim_tiempo_mes`: `CHECK ((mes BETWEEN 1 AND 12))`
- `ck_dim_tiempo_semana`: `CHECK ((semana_iso BETWEEN 1 AND 53))`
- `ck_dim_tiempo_trimestre`: `CHECK ((trimestre BETWEEN 1 AND 4))`

## `dim_producto` · Producto

Dimensión producto: un registro por SKU perecible, con su categoría y criterio de retiro. SCD tipo 1 (se sobrescribe).

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `producto_key` | Producto | integer (identidad) | Número entero | No | PK |  | Llave sustituta del producto (autoincremental). |
| `sku` | SKU | varchar(20) | Texto | No |  | `uq_dim_producto_sku` (única), `ck_dim_producto_sku` | Código del producto en la sucursal (llave de negocio). Mayúsculas, dígitos y guion. |
| `descripcion` | Descripción | varchar(150) | Texto | No |  |  | Nombre comercial del producto. |
| `marca` | Marca | varchar(80) | Texto | Sí |  |  | Marca del producto (opcional). |
| `unidad_medida` | Unidad de Medida | char(2) · por defecto 'UN' | Texto | No |  | `ck_dim_producto_unidad` | Unidad de venta: UN = unidades, KG = kilogramos. |
| `costo_unitario` | Costo Unitario | integer | Número entero | Sí |  | `ck_dim_producto_costo` | Costo por unidad de medida, en pesos chilenos (sin decimales). |
| `categoria_codigo` | Código de Categoría | varchar(40) | Texto | No |  | `ck_dim_producto_categoria` | Código de la categoría (ej.: lacteos). Llave de negocio para unir con la configuración de la aplicación. |
| `categoria_nombre` | Nombre de Categoría | varchar(80) | Texto | No |  |  | Nombre de la categoría para reportes (ej.: Lácteos). |
| `dias_anticipacion` | Días de Anticipación | smallint | Número entero | No |  | `ck_dim_producto_anticipacion`, `ck_dim_producto_dias_vigentes` | Criterio de retiro vigente: días antes del vencimiento en que el producto debe salir de sala. Son los días propios del producto si los tiene; si no, los de su categoría. |
| `activo` | Activo | boolean · por defecto true | Sí/No | No |  |  | Falso si el producto ya no se comercializa; se conserva por la historia. |
| `fecha_alta` | Fecha de Alta | timestamp with time zone · por defecto now() | Fecha y hora | No |  | `ck_dim_producto_fechas` | Fecha y hora en que el producto se incorporó al DW. |
| `fecha_actualizacion` | Fecha de Actualización | timestamp with time zone · por defecto now() | Fecha y hora | No |  | `ck_dim_producto_fechas` | Fecha y hora de la última modificación de sus atributos. |
| `ean` | Ean | varchar(14) | Texto | Sí |  | `ck_dim_producto_ean` | Código de barras EAN del producto (texto, conserva los ceros iniciales). Opcional. |
| `dias_anticipacion_producto` | Dias Anticipacion Producto | smallint | Número entero | Sí |  | `ck_dim_producto_dias_propios`, `ck_dim_producto_dias_vigentes`, `ck_dim_producto_origen_dias_con_dias` | Días de anticipación propios del producto según la tabla de retiro. Vacío: se usan los de su categoría. |
| `tipo_retiro` | Tipo Retiro | varchar(150) | Texto | Sí |  |  | Fila de la tabla de retiro que corresponde al producto (texto). Opcional. |
| `origen_dias` | Origen Dias | varchar(8) | Texto | Sí |  | `ck_dim_producto_origen_dias`, `ck_dim_producto_origen_dias_con_dias` | De dónde salen los días propios: tabla (fila de la tabla de retiro) o respaldo (fila de respaldo del área). |
| `origen` | Origen | varchar(8) | Texto | Sí |  | `ck_dim_producto_origen` | real: producto del surtido de la sucursal; simulado: producto creado para las pruebas. Vacío si no se informó. |

Reglas de validación:

- `ck_dim_producto_anticipacion`: `CHECK ((dias_anticipacion BETWEEN 0 AND 60))`
- `ck_dim_producto_categoria`: `CHECK (((categoria_codigo) ~ '^[a-z0-9_]+$'))`
- `ck_dim_producto_costo`: `CHECK ((costo_unitario >= 0))`
- `ck_dim_producto_dias_propios`: `CHECK ((dias_anticipacion_producto BETWEEN 0 AND 60))`
- `ck_dim_producto_dias_vigentes`: `CHECK (((dias_anticipacion_producto IS NULL) OR (dias_anticipacion = dias_anticipacion_producto)))`
- `ck_dim_producto_ean`: `CHECK (((ean) ~ '^[0-9]{8,14}$'))`
- `ck_dim_producto_fechas`: `CHECK ((fecha_actualizacion >= fecha_alta))`
- `ck_dim_producto_origen`: `CHECK (((origen) IN ('real', 'simulado')))`
- `ck_dim_producto_origen_dias`: `CHECK (((origen_dias) IN ('tabla', 'respaldo')))`
- `ck_dim_producto_origen_dias_con_dias`: `CHECK (((origen_dias IS NULL) OR (dias_anticipacion_producto IS NOT NULL)))`
- `ck_dim_producto_sku`: `CHECK (((sku) ~ '^[0-9A-Z-]{3,20}$'))`
- `ck_dim_producto_unidad`: `CHECK ((unidad_medida IN ('UN', 'KG')))`

Índices:

- `ix_dim_producto_categoria`: `(categoria_codigo)`

## `dim_motivo` · Motivo de Merma

Dimensión motivo de merma (vencimiento, retiro por calendario, deterioro, etc.).

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `motivo_key` | Motivo | smallint (identidad) | Número entero | No | PK |  | Llave sustituta del motivo (autoincremental). |
| `codigo` | Código | varchar(30) | Texto | No |  | `uq_dim_motivo_codigo` (única), `ck_dim_motivo_codigo` | Código del motivo (llave de negocio), en minúsculas. |
| `descripcion` | Descripción | varchar(100) | Texto | No |  |  | Descripción del motivo para reportes. |
| `es_prevenible` | Es Prevenible | boolean · por defecto true | Sí/No | No |  |  | Verdadero si la merma por este motivo se puede evitar con gestión preventiva. |

Reglas de validación:

- `ck_dim_motivo_codigo`: `CHECK (((codigo) ~ '^[a-z_]+$'))`

## `hechos_inventario` · Inventario Diario

Hechos de inventario: stock de cada lote de cada producto al cierre de cada día (snapshot periódico).

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `fecha_key` | Fecha | integer | Número entero | No | PK, FK → dim_tiempo |  | Día del cierre de inventario (rol: fecha del hecho). |
| `producto_key` | Producto | integer | Número entero | No | PK, FK → dim_producto |  | Producto inventariado. |
| `lote` | Lote | varchar(30) | Texto | No | PK | `ck_inventario_lote` | Lote (dimensión degenerada). Si la fuente no lo informa: V + fecha de vencimiento (AAAAMMDD); SIN-STOCK si el producto no tiene stock. |
| `fecha_vencimiento_key` | Fecha de Vencimiento | integer | Número entero | Sí | FK → dim_tiempo | `ck_inventario_vencimiento` | Vencimiento del lote (rol: fecha de vencimiento). Vacío solo si el stock es 0. |
| `stock` | Stock | numeric(12,3) | Número decimal | No |  | `ck_inventario_stock`, `ck_inventario_vencimiento` | Stock del lote al cierre, en la unidad de medida del producto. Semiaditivo: se suma entre lotes y productos, no entre días. |
| `ejecucion_id` | Ejecución ETL | integer | Número entero | Sí |  |  | Ejecución del ETL que cargó el registro (trazabilidad; ver app.etl_ejecucion). |
| `fecha_carga` | Fecha de Carga | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora de carga del registro. |

Reglas de validación:

- `ck_inventario_lote`: `CHECK (((lote) ~ '^[0-9A-Z._/-]{1,30}$'))`
- `ck_inventario_stock`: `CHECK ((stock >= 0))`
- `ck_inventario_vencimiento`: `CHECK (((stock = 0) OR (fecha_vencimiento_key IS NOT NULL)))`

Índices:

- `ix_inventario_producto`: `(producto_key, fecha_key)`

## `hechos_ventas` · Venta Diaria

Hechos de ventas: unidades vendidas de cada producto en cada día. Un día sin registro equivale a 0.

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `fecha_key` | Fecha | integer | Número entero | No | PK, FK → dim_tiempo |  | Día de la venta. |
| `producto_key` | Producto | integer | Número entero | No | PK, FK → dim_producto |  | Producto vendido. |
| `unidades` | Unidades | numeric(12,3) | Número decimal | No |  | `ck_ventas_unidades` | Unidades (o kilos) vendidas en el día. Aditivo. |
| `ejecucion_id` | Ejecución ETL | integer | Número entero | Sí |  |  | Ejecución del ETL que cargó el registro (trazabilidad; ver app.etl_ejecucion). |
| `fecha_carga` | Fecha de Carga | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora de carga del registro. |

Reglas de validación:

- `ck_ventas_unidades`: `CHECK ((unidades >= 0))`

Índices:

- `ix_ventas_producto`: `(producto_key, fecha_key)`

## `hechos_merma` · Registro de Merma

Hechos de merma: cada registro de merma informado por la sucursal (hecho transaccional).

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `merma_key` | Registro de Merma | bigint (identidad) | Número entero | No | PK |  | Llave sustituta del registro de merma (autoincremental). |
| `folio` | Folio | varchar(30) | Texto | No |  | `uq_hechos_merma_folio` (única) | Folio del registro en la sucursal (dimensión degenerada). Evita cargar dos veces la misma merma. |
| `fecha_key` | Fecha | integer | Número entero | No | FK → dim_tiempo |  | Día en que se registró la merma. |
| `producto_key` | Producto | integer | Número entero | No | FK → dim_producto |  | Producto mermado. |
| `motivo_key` | Motivo | smallint | Número entero | No | FK → dim_motivo |  | Motivo de la merma. |
| `cantidad` | Cantidad | numeric(12,3) | Número decimal | No |  | `ck_merma_cantidad` | Unidades (o kilos) mermadas. Aditivo. |
| `costo_total` | Costo Total | bigint | Número entero | Sí |  | `ck_merma_costo` | Costo de la merma en pesos chilenos: cantidad × costo unitario vigente al cargar. Aditivo. |
| `ejecucion_id` | Ejecución ETL | integer | Número entero | Sí |  |  | Ejecución del ETL que cargó el registro (trazabilidad; ver app.etl_ejecucion). |
| `fecha_carga` | Fecha de Carga | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora de carga del registro. |

Reglas de validación:

- `ck_merma_cantidad`: `CHECK ((cantidad > 0))`
- `ck_merma_costo`: `CHECK ((costo_total >= 0))`

Índices:

- `ix_merma_fecha`: `(fecha_key)`
- `ix_merma_producto`: `(producto_key, fecha_key)`

## `hechos_riesgo` · Indicador de Riesgo

Hechos de riesgo: indicadores del índice de riesgo de merma de cada producto en cada fecha de cálculo (snapshot periódico).

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `fecha_key` | Fecha | integer | Número entero | No | PK, FK → dim_tiempo |  | Fecha de cálculo ("fecha actual" de la fórmula): día en que se usa el listado. |
| `producto_key` | Producto | integer | Número entero | No | PK, FK → dim_producto |  | Producto evaluado. |
| `fecha_vencimiento_key` | Fecha de Vencimiento | integer | Número entero | Sí | FK → dim_tiempo | `ck_riesgo_dhr` | Vencimiento del lote que vence primero (rol: fecha de vencimiento). Vacío si no hay stock. |
| `stock` | Stock | numeric(12,3) | Número decimal | No |  | `ck_riesgo_lotes`, `ck_riesgo_stock`, `ck_riesgo_ur` | Stock total (suma de lotes) del último cierre anterior a la fecha de cálculo. |
| `lotes` | Cantidad de Lotes | smallint | Número entero | No |  | `ck_riesgo_lotes` | Cantidad de lotes con stock considerados en el cálculo. |
| `dias_anticipacion` | Días de Anticipación | smallint | Número entero | No |  | `ck_riesgo_anticipacion` | Días de anticipación de la categoría usados en el cálculo. |
| `dias_vpd` | Días para VPD | smallint | Número entero | No |  | `ck_riesgo_dias_vpd`, `ck_riesgo_historial` | n: cantidad de días usados para la venta promedio diaria. |
| `vpd` | Venta Promedio Diaria | numeric(12,3) | Número decimal | Sí |  | `ck_riesgo_dc`, `ck_riesgo_sin_historial`, `ck_riesgo_vpd` | VPD: ventas de los días con inventario dentro de los últimos n días cerrados / esos días. Vacío si no hay historial. |
| `dias_hasta_vencimiento` | Días Hasta Vencimiento | integer | Número entero | Sí |  |  | Días restantes de vida útil: vencimiento − fecha de cálculo. |
| `dhr` | Días Hasta Retiro | integer | Número entero | Sí |  | `ck_riesgo_dhr` | DHR del lote que vence primero: vencimiento − días de anticipación − fecha de cálculo. Negativo si ya pasó la fecha de retiro. |
| `dc` | Días de Cobertura | numeric(12,2) | Número decimal | Sí |  | `ck_riesgo_dc`, `ck_riesgo_sin_historial` | DC: stock / VPD. Vacío si la VPD es 0 o no hay historial. |
| `ur` | Unidades en Riesgo | numeric(12,3) | Número decimal | Sí |  | `ck_riesgo_sin_historial`, `ck_riesgo_ur` | UR: suma de las unidades en riesgo de sus lotes (reparto FEFO). Con un lote: máx(0; stock − VPD × máx(DHR; 0)). Vacío si no hay historial. |
| `ir` | Índice de Riesgo | numeric(5,4) | Número decimal | Sí |  | `ck_riesgo_ir`, `ck_riesgo_nivel`, `ck_riesgo_sin_historial` | IR: UR / stock, entre 0 y 1 (0 si no hay stock). Vacío si no hay historial. |
| `nivel` | Nivel | varchar(5) | Texto | Sí |  | `ck_riesgo_nivel`, `ck_riesgo_sin_historial` | Clasificación: bajo (IR < umbral medio), medio, alto (IR ≥ umbral alto). Vacío si no hay historial. |
| `umbral_medio` | Umbral Medio | numeric(4,3) | Número decimal | No |  | `ck_riesgo_nivel`, `ck_riesgo_umbrales` | Umbral medio de la categoría vigente al calcular. |
| `umbral_alto` | Umbral Alto | numeric(4,3) | Número decimal | No |  | `ck_riesgo_nivel`, `ck_riesgo_umbrales` | Umbral alto de la categoría vigente al calcular. |
| `ejecucion_id` | Ejecución ETL | integer | Número entero | Sí |  |  | Ejecución del ETL que hizo el cálculo (trazabilidad; ver app.etl_ejecucion). Vacío si se recalculó a mano. |
| `fecha_calculo` | Fecha de Cálculo | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora en que se calculó el registro. |
| `estado_calculo` | Estado Calculo | varchar(13) · por defecto 'completo' | Texto | No |  | `ck_riesgo_estado`, `ck_riesgo_historial`, `ck_riesgo_sin_historial` | completo: hubo inventario los n días de la ventana; parcial: menos de n (la VPD usa los días disponibles); sin_historial: ninguno (sin VPD, DC, UR, IR ni nivel, y sin alerta). |
| `dias_historial` | Dias Historial | smallint | Número entero | No |  | `ck_riesgo_historial` | Días de la ventana de la VPD en que el producto tiene registro de inventario (0 a n). |

Reglas de validación:

- `ck_riesgo_anticipacion`: `CHECK ((dias_anticipacion BETWEEN 0 AND 60))`
- `ck_riesgo_dc`: `CHECK ((((vpd = 0) AND (dc IS NULL)) OR ((vpd > 0) AND (dc >= 0))))`
- `ck_riesgo_dhr`: `CHECK (((fecha_vencimiento_key IS NULL) = (dhr IS NULL)))`
- `ck_riesgo_dias_vpd`: `CHECK ((dias_vpd BETWEEN 1 AND 90))`
- `ck_riesgo_estado`: `CHECK (((estado_calculo) IN ('completo', 'parcial', 'sin_historial')))`
- `ck_riesgo_historial`: `CHECK ((((dias_historial >= 0) AND (dias_historial <= dias_vpd)) AND ((estado_calculo) = CASE WHEN (dias_historial = 0) THEN 'sin_historial' WHEN (dias_historial < dias_vpd) THEN 'parcial' ELSE 'completo' END)))`
- `ck_riesgo_ir`: `CHECK ((ir BETWEEN 0 AND 1))`
- `ck_riesgo_lotes`: `CHECK (((lotes >= 0) AND ((stock = 0) = (lotes = 0))))`
- `ck_riesgo_nivel`: `CHECK (((nivel) = CASE WHEN (ir >= umbral_alto) THEN 'alto' WHEN (ir >= umbral_medio) THEN 'medio' ELSE 'bajo' END))`
- `ck_riesgo_sin_historial`: `CHECK ( CASE WHEN ((estado_calculo) = 'sin_historial') THEN ((vpd IS NULL) AND (dc IS NULL) AND (ur IS NULL) AND (ir IS NULL) AND (nivel IS NULL)) ELSE ((vpd IS NOT NULL) AND (ur IS NOT NULL) AND (ir IS NOT NULL) AND (nivel IS NOT NULL)) END)`
- `ck_riesgo_stock`: `CHECK ((stock >= 0))`
- `ck_riesgo_umbrales`: `CHECK (((umbral_medio > 0) AND (umbral_medio < umbral_alto) AND (umbral_alto <= 1)))`
- `ck_riesgo_ur`: `CHECK (((ur >= 0) AND (ur <= stock)))`
- `ck_riesgo_vpd`: `CHECK ((vpd >= 0))`

Índices:

- `ix_riesgo_nivel`: `(fecha_key, nivel, ir DESC)`
- `ix_riesgo_producto`: `(producto_key, fecha_key)`

## `hechos_riesgo_lote` · Riesgo por Lote

Hechos de riesgo por lote: reparto FEFO de la venta esperada entre los lotes de cada producto y unidades de cada lote que habrá que retirar.

| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |
|---|---|---|---|---|---|---|---|
| `fecha_key` | Fecha | integer | Número entero | No | PK, FK → dim_tiempo |  | Fecha de cálculo (misma que en hechos_riesgo). |
| `producto_key` | Producto | integer | Número entero | No | PK, FK → dim_producto |  | Producto al que pertenece el lote. |
| `lote` | Lote | varchar(30) | Texto | No | PK | `ck_riesgo_lote_codigo` | Lote evaluado (dimensión degenerada, igual que en hechos_inventario). |
| `fecha_vencimiento_key` | Fecha de Vencimiento | integer | Número entero | No | FK → dim_tiempo |  | Vencimiento del lote (rol: fecha de vencimiento). |
| `stock` | Stock | numeric(12,3) | Número decimal | No |  | `ck_riesgo_lote_cuadre`, `ck_riesgo_lote_stock` | Stock del lote en el último cierre. |
| `dhr` | Días Hasta Retiro | integer | Número entero | No |  |  | Días hasta el retiro del lote: vencimiento − días de anticipación − fecha de cálculo. |
| `unidades_vendibles` | Unidades Vendibles | numeric(12,3) | Número decimal | No |  | `ck_riesgo_lote_cuadre`, `ck_riesgo_lote_vendibles` | Unidades del lote que se alcanzan a vender antes de su retiro, asignando la demanda primero a los lotes que vencen antes (FEFO). |
| `ur` | Unidades en Riesgo | numeric(12,3) | Número decimal | No |  | `ck_riesgo_lote_cuadre`, `ck_riesgo_lote_ur` | Unidades del lote que habrá que retirar si no se actúa: stock − unidades vendibles. |
| `ejecucion_id` | Ejecución ETL | integer | Número entero | Sí |  |  | Ejecución del ETL que hizo el cálculo (trazabilidad; ver app.etl_ejecucion). |
| `fecha_calculo` | Fecha de Cálculo | timestamp with time zone · por defecto now() | Fecha y hora | No |  |  | Fecha y hora en que se calculó el registro. |

Reglas de validación:

- `ck_riesgo_lote_codigo`: `CHECK (((lote) ~ '^[0-9A-Z._/-]{1,30}$'))`
- `ck_riesgo_lote_cuadre`: `CHECK (((unidades_vendibles + ur) = stock))`
- `ck_riesgo_lote_stock`: `CHECK ((stock > 0))`
- `ck_riesgo_lote_ur`: `CHECK ((ur >= 0))`
- `ck_riesgo_lote_vendibles`: `CHECK ((unidades_vendibles >= 0))`

Índices:

- `ix_riesgo_lote_producto`: `(producto_key, fecha_key)`
