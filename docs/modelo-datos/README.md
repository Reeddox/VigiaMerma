# Modelo de datos del DW en erwin

Esta carpeta tiene el modelo del data warehouse (esquema `dw`) listo para erwin Data Modeler:

| Archivo | Para qué sirve |
|---|---|
| `dw_erwin.sql` | DDL de PostgreSQL con las 8 tablas, sus llaves, 47 reglas `CHECK`, 14 relaciones, índices y la descripción de cada tabla y columna. Se importa en erwin con *Reverse Engineer*. |
| `diccionario_dw.md` | Diccionario de datos: entidades, nombre lógico de cada atributo, tipos, nulos, llaves, reglas y relaciones, con un diagrama que GitHub muestra como imagen. |
| `VigiaMerma_DW.erwin` | El modelo de erwin, una vez creado (guárdenlo aquí). |

Los dos primeros archivos **se generan desde la base real**, así que siempre coinciden con ella. Si cambia el esquema, se regeneran desde la carpeta `datos`:

```powershell
python -m merma_etl exportar-modelo
```

---

## Decisiones de diseño (para el informe)

1. **Constelación de hechos.** Cinco tablas de hechos comparten las dimensiones conformadas de tiempo y producto. El grano de cada una está declarado en su descripción:
   - `hechos_inventario`: *snapshot* periódico, producto × día × **lote**;
   - `hechos_ventas`: producto × día;
   - `hechos_merma`: transaccional, un folio;
   - `hechos_riesgo`: *snapshot* periódico, producto × fecha de cálculo;
   - `hechos_riesgo_lote`: detalle del riesgo, producto × lote × fecha de cálculo.
2. **PK compuesta en los hechos periódicos.** La llave primaria es la combinación de sus dimensiones, más el lote donde corresponde: `(fecha_key, producto_key)` o `(fecha_key, producto_key, lote)`. Así, las relaciones con sus dimensiones son **identificantes**. El lote es una **dimensión degenerada**: un código sin más atributos que su vencimiento, que ya es un rol de `dim_tiempo`. `hechos_merma` usa una llave sustituta (`merma_key`) y el folio como dimensión degenerada única, porque un mismo producto puede tener varias mermas el mismo día y con el mismo motivo.
3. **Dimensión de rol (*role-playing*).** `dim_tiempo` se relaciona dos veces con `hechos_inventario`, `hechos_riesgo` y `hechos_riesgo_lote`: como fecha del hecho y como fecha de vencimiento (`fecha_vencimiento_key`, opcional porque un producto sin stock no tiene vencimiento).
4. **SCD tipo 1 en `dim_producto`.** Los cambios de descripción, costo o criterio de retiro sobrescriben el valor anterior. El histórico de interés (stock, ventas, merma, riesgo) queda en los hechos.
5. **Grano por lote y reparto FEFO.** Un producto perecible puede tener en sala lotes con distinto vencimiento. Por eso el inventario se guarda por lote, y el índice reparte la venta esperada primero al lote que vence antes. Así calcula cuántas unidades de **cada lote** habrá que retirar (`hechos_riesgo_lote`). Si la fuente no informa el lote, cada fecha de vencimiento distinta se trata como un lote.
6. **Integración entre hechos (*drill-across*).** Los hechos tienen granos distintos, así que no se unen directamente: unir ventas (producto × día) con inventario (producto × día × lote) repetiría cada venta tantas veces como lotes haya. La vista `dw.v_producto_dia` agrega cada hecho por separado al grano común y recién después los une. Las pruebas verifican que los totales no cambian.
7. **Calendario por producto y estado del cálculo (base mixta).** `dim_producto` guarda los días de anticipación propios del producto según la tabla de retiro (`dias_anticipacion_producto`, con su `tipo_retiro` y `origen_dias`), el EAN y si el producto es real o simulado (`origen`). Si no tiene días propios, usa los de su categoría. `hechos_riesgo` registra `estado_calculo` y `dias_historial`: la VPD solo considera los días en que el producto tuvo inventario dentro de la ventana; sin ninguno, el producto queda sin índice y no genera alerta.
8. **DW autocontenido.** No hay llaves foráneas hacia otros esquemas. La configuración que cambia (umbrales y n de la VPD) vive en el esquema `app` y se une por la llave de negocio `categoria_codigo`. Los valores usados en cada cálculo quedan registrados en `hechos_riesgo`, para que el histórico sea reproducible.
9. **Tipos.**
   - Llaves enteras.
   - Cantidades `numeric(12,3)`, porque frutas, verduras y carnes se venden por kilo.
   - Montos en pesos chilenos como enteros (`integer`, `bigint`), porque el peso no tiene decimales.
   - Índice `numeric(5,4)` entre 0 y 1.
   - Fechas de auditoría `timestamp with time zone`.
10. **Reglas de dominio y de negocio como `CHECK`.**
   - Rangos de calendario y coherencia de `fecha_key` con la fecha.
   - Formato del SKU, de los códigos y de las unidades.
   - Cantidades no negativas y stock con vencimiento.
   - Coherencia del índice: UR ≤ stock, DC vacío solo si la VPD es 0, y nivel calculado desde el IR y los umbrales.
   - Cuadre por lote: unidades vendibles + UR = stock del lote; un producto con stock tiene al menos un lote.
   - Estado del cálculo: los días de historial definen si el cálculo es completo, parcial o sin historial, y solo un producto sin historial puede dejar vacíos VPD, DC, UR, IR y nivel.
   - Calendario por producto: si el producto tiene días propios, son los vigentes.
11. **Nombres estándar.** Tablas `dim_` y `hechos_`, llaves `_key`, restricciones `pk_`, `fk_`, `uq_`, `ck_` e índices `ix_`.

---

## Paso a paso en erwin Data Modeler

Los nombres exactos de los menús pueden variar un poco según la versión de erwin.

### 1. Importar el modelo

1. Abran erwin → **Actions → Reverse Engineer**. En versiones antiguas está en **Tools → Reverse Engineer**.
2. En *New Model Type*, elijan **Logical/Physical**. En *Database*, elijan **PostgreSQL** con la versión más alta que ofrezca. Luego **Next**.
3. En *Reverse Engineer From*, elijan **Script File** y seleccionen `dw_erwin.sql`.
4. En las opciones de lo que se incluye, dejen marcados **Tables**, **Primary keys**, **Foreign keys** o **Relationships**, **Check constraints**, **Indexes** y **Comments**. Si aparece una opción para cargar los comentarios en *Definition*, actívenla.
5. **Finish**. Debe crear **8 tablas** y **14 relaciones**.

**Si erwin marca error en alguna línea del script**, lo más probable es que sea una regla `CHECK` con expresión regular (`~`) o con `CASE`. Hay dos alternativas:
- **Conectarse directo a Supabase:** *Reverse Engineer From* → **Database**. Usen el driver ODBC de PostgreSQL con el host `aws-1-sa-east-1.pooler.supabase.com`, el puerto `5432`, la base `postgres`, el usuario `postgres.rsvcbvugxnrnhhpsumie` y SSL en *require*. Filtren por el esquema **dw**. Así erwin lee las reglas directamente del catálogo.
- **Seguir sin esas reglas:** comenten esas líneas con `--`, importen el script y agreguen las reglas a mano en erwin (Table Properties → *Check Constraint*), copiándolas de `diccionario_dw.md`.

### 2. Revisar el modelo físico (vista *Physical*)

- `hechos_inventario`, `hechos_ventas`, `hechos_riesgo` y `hechos_riesgo_lote` deben mostrar `fecha_key` y `producto_key` como **PK y FK**. En inventario y en riesgo por lote, `lote` también es parte de la PK. Sus relaciones con `dim_tiempo` y `dim_producto` son **identificantes** (línea continua).
- `hechos_merma` tiene relaciones **no identificantes** (línea punteada) con sus tres dimensiones.
- `dim_tiempo` tiene **dos relaciones** con `hechos_inventario`, con `hechos_riesgo` y con `hechos_riesgo_lote`. La segunda debe mostrar el **rol** `fecha_vencimiento_key` y ser **opcional** (acepta nulos).
- En cada tabla, revisen la pestaña de *Check Constraints* y la de *Comment* o *Definition*.

### 3. Armar el modelo lógico (vista *Logical*)

erwin copia los nombres físicos como nombres lógicos. Para el modelo lógico, usen los **nombres de negocio** del diccionario:

| Tabla física | Entidad lógica |
|---|---|
| `dim_tiempo` | Tiempo |
| `dim_producto` | Producto |
| `dim_motivo` | Motivo de Merma |
| `hechos_inventario` | Inventario Diario |
| `hechos_ventas` | Venta Diaria |
| `hechos_merma` | Registro de Merma |
| `hechos_riesgo` | Indicador de Riesgo |
| `hechos_riesgo_lote` | Riesgo por Lote |

Los nombres lógicos de cada atributo están en la columna *Atributo lógico* de `diccionario_dw.md` (por ejemplo, `vpd` → *Venta Promedio Diaria* y `dhr` → *Días Hasta Retiro*).

Al cambiar un nombre lógico, revisen en la vista *Physical* que el nombre de la tabla o columna **no haya cambiado**. Si cambió, fijen los nombres físicos con la opción **Harden Physical Names**, o escriban de nuevo el nombre físico en sus propiedades.

### 4. Dominios (opcional, recomendado)

En erwin, los **dominios** aseguran que los campos del mismo tipo de dato usen el mismo tipo físico y la misma regla. Si los piden, creen estos en *Domains* y asígnenlos a los atributos:

| Dominio | Tipo | Regla | Se usa en |
|---|---|---|---|
| Llave Fecha | integer | formato AAAAMMDD | `fecha_key`, `fecha_vencimiento_key` |
| Llave Sustituta | integer · smallint · bigint | autoincremental | `producto_key`, `motivo_key`, `merma_key` |
| Cantidad | numeric(12,3) | ≥ 0 | `stock`, `unidades`, `cantidad`, `vpd`, `ur`, `unidades_vendibles` |
| Monto CLP | integer · bigint | ≥ 0 | `costo_unitario`, `costo_total` |
| Índice | numeric(5,4) | entre 0 y 1 | `ir` |
| Umbral | numeric(4,3) | entre 0 y 1 | `umbral_medio`, `umbral_alto` |
| Días | smallint · integer | según la columna | `dias_anticipacion`, `dias_vpd`, `dhr`, `dias_hasta_vencimiento` |
| Código | varchar | minúsculas y guion bajo | `categoria_codigo`, `codigo` |
| Lote | varchar(30) | mayúsculas, dígitos y `. _ / -` | `lote` |
| Indicador Sí/No | boolean | — | `activo`, `es_prevenible`, `es_fin_de_semana` |
| Auditoría | timestamp with time zone | por defecto `now()` | `fecha_carga`, `fecha_calculo`, `fecha_alta`, `fecha_actualizacion` |

### 5. Presentación del diagrama

- **Notación IE** (pata de gallo), que es la más usada para modelos dimensionales.
- **Distribución en estrella:** las tablas de hechos al centro y las dimensiones alrededor. Si la imagen queda muy cargada, usen dos *Subject Areas*: una con inventario, ventas y merma, y otra con riesgo.
- **Opciones de visualización:**
  - en *Physical*: tipos de dato, nulos, PK y FK;
  - en *Logical*: nombres de atributos y llaves.
- **Para el informe:** exporten una imagen o PDF de cada vista y, si se pide, el reporte de diccionario de datos de erwin (*Reports*).

### 6. Guardar

Guarden el modelo como `docs/modelo-datos/VigiaMerma_DW.erwin` y súbanlo a GitHub junto con las imágenes exportadas.
