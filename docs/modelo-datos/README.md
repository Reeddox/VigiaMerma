# Modelo de datos en erwin

Esta carpeta tiene los modelos de la base, listos para erwin Data Modeler:

| Archivo | Para qué sirve |
|---|---|
| `dw_erwin.sql` | DDL del data warehouse (esquema `dw`): 8 tablas, sus llaves, 4 llaves únicas, 47 reglas `CHECK`, 14 relaciones, 8 índices y la descripción de cada tabla y columna. |
| `diccionario_dw.md` | Diccionario de datos del DW: entidades, nombre lógico de cada atributo, tipos, nulos, llaves, reglas, índices y relaciones, con un diagrama que GitHub muestra como imagen. |
| `app_erwin.sql` | DDL de la aplicación (esquema `app`, 3FN): 10 tablas, 5 llaves únicas, 19 reglas `CHECK`, 13 relaciones y 6 índices. Incluye `dw.dim_producto` y `dw.dim_tiempo` **solo con su llave**, para que erwin dibuje las dos relaciones de `app.alerta` hacia el DW. |
| `diccionario_app.md` | Diccionario de datos de la aplicación, con el mismo formato que el del DW. |
| `auxiliares_erwin.sql` | DDL de los componentes auxiliares, para mostrarlos aparte: `staging` (5 tablas de carga), `simulacion` (2 tablas de la base mixta) y `monitoreo` (1 tabla, RNF-07). No tienen llaves foráneas. |
| `erwin73/` | Variante en SQL estándar de los tres DDL para **CA ERwin 7.3**, que no tiene PostgreSQL como destino (ver [erwin 7.3 con ODBC/Generic](#erwin-73-con-odbcgeneric)). Cada DDL viene en dos versiones: con el esquema como prefijo (`dw_generico.sql`, `app_generico.sql` y `auxiliares_generico.sql`) y sin él (`…_sin_esquema.sql`). |
| `VigiaMerma_DW.er1`, `VigiaMerma_App.er1`, `VigiaMerma_Auxiliares.er1` | Los modelos de erwin 7.3, una vez creados (guárdenlos aquí; ver el paso 7). En erwin r8 o posterior la extensión es `.erwin`. |

Los archivos `.sql` y `.md` **se generan desde la base real**, en una transacción de solo lectura, así que siempre coinciden con ella y la exportación nunca escribe en la base. Si cambia el esquema, se regeneran desde la carpeta `datos`:

```powershell
python -m merma_etl exportar-modelo
```

Los DDL incluyen tablas, llaves, reglas, índices y comentarios. Las vistas (`v_…`), las funciones (`app.enviar_alerta`, `app.registrar_atendida_en`, `dw.asegurar_dim_tiempo`, `dw.sin_tildes`) y el trigger `tg_alerta_atendida_en` no forman parte del modelo de erwin; están en los scripts de `datos/sql`.

Las descripciones de las tablas y columnas de `app` vienen de `datos/sql/13_comentarios_app.sql`.

**Verificación del 09-12-2026** (repetida después de aplicar `13_comentarios_app.sql` en Supabase). Los cinco archivos se generaron desde Supabase y se compararon con los que salen de una base local nueva creada solo con los scripts de `datos/sql` (`python -m merma_etl esquema`): son idénticos, y también coinciden las vistas, funciones y triggers de los cinco esquemas. En `dw` hay 14 llaves foráneas, todas hacia `dw.dim_tiempo`, `dw.dim_producto` o `dw.dim_motivo`; `ejecucion_id`, que está en los cinco hechos, **no** es llave foránea hacia `app` (ver la decisión 8).

---

## Del diseño inicial al modelo implementado

El modelo implementado se apartó del diseño inicial del informe en estos puntos. Cada uno está verificado contra los scripts de `datos/sql` y el código del ETL y la API:

1. **`indicador_riesgo` pasó a `hechos_riesgo`, y se agregó `hechos_riesgo_lote`.** No existe una tabla `indicador_riesgo`. El índice de cada producto y fecha de cálculo quedó como una tabla de hechos del DW (`dw.hechos_riesgo`, *snapshot* periódico con PK `(fecha_key, producto_key)`), con los indicadores VPD, DHR, DC, UR e IR, el nivel y los umbrales y n usados en el cálculo. Su entidad lógica en erwin conserva el nombre *Indicador de Riesgo*. El detalle por lote, que no estaba en el diseño inicial, es `dw.hechos_riesgo_lote` (PK `(fecha_key, producto_key, lote)`): cuántas unidades de cada lote habría que retirar según el reparto FEFO (`03_dw.sql`; lo calcula `datos/merma_etl/carga.py`).
2. **El inventario es por lote, y `dim_tiempo` tiene el rol de vencimiento.** La PK de `dw.hechos_inventario` es `(fecha_key, producto_key, lote)`, y el lote es una dimensión degenerada. La fecha de vencimiento del lote es una segunda relación con `dw.dim_tiempo` (`fecha_vencimiento_key`, opcional). Ese rol aparece en `hechos_inventario`, `hechos_riesgo` y `hechos_riesgo_lote` (llaves `fk_inventario_vencimiento`, `fk_riesgo_vencimiento` y `fk_riesgo_lote_vencimiento`). El ETL verifica que las dos fechas existan en `dim_tiempo` antes de cargar (`carga.py`).
3. **`bitacora_etl` se dividió en `etl_ejecucion`, `etl_archivo` y `etl_rechazo`** (`02_app.sql`, normalizado en 3FN):
   - `app.etl_ejecucion`: una fila por ejecución, con su origen (manual o programada), estado y totales;
   - `app.etl_archivo`: una fila por archivo procesado, con su hash SHA-256 único, que evita cargar dos veces el mismo archivo (RF-13);
   - `app.etl_rechazo`: una fila por registro rechazado, con el archivo, la fila, el motivo y los datos originales (`jsonb`).

   El resumen que habría dado `bitacora_etl` es la vista `app.v_bitacora_etl` (`07_vistas.sql`).
4. **`registro_vencimiento` no se implementó.** No hay tabla, pantalla ni endpoint para registrar vencimientos a mano: la API solo escribe alertas, usuarios, áreas, notificaciones y el registro de accesos. El vencimiento llega en el archivo de stock de la sucursal, por lote (`fecha_vencimiento`), y queda en `dw.hechos_inventario.fecha_vencimiento_key`.
5. **Se agregaron `usuario_area` y `registro_acceso`:**
   - `app.usuario_area` (`09_areas_alertas.sql`, RF-37): las áreas (categorías) de cada usuario. Su PK es `(usuario_id, categoria_id)`, así que las dos relaciones son identificantes. `asignada_por` es una segunda relación, opcional, con `app.usuario`: quién asignó el área; si ese usuario se elimina, queda vacía (`ON DELETE SET NULL`).
   - `app.registro_acceso` (`08_api.sql`): cada intento de inicio de sesión, exitoso o fallido, con usuario, IP y agente. `usuario_id` es opcional porque un intento con un nombre de usuario que no existe no tiene a quién apuntar. Lo escribe `api/app/rutas/auth.py`.

Además, `app.alerta` creció con la instrucción de la jefatura y la atención (RF-39 y RF-41), y se agregaron los esquemas auxiliares `simulacion` y `monitoreo`, que se muestran aparte (`auxiliares_erwin.sql`).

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
11. **Nombres estándar.** Tablas `dim_` y `hechos_`, llaves `_key`, restricciones `pk_`, `fk_`, `uq_`, `ck_` e índices `ix_`. En `app`, las restricciones declaradas junto a la columna en `02_app.sql` conservan el nombre automático de PostgreSQL (`rol_pkey`, `usuario_rol_id_fkey`, `etl_ejecucion_estado_check`); las agregadas después siguen el estándar.

---

## erwin 7.3 con ODBC/Generic

La versión del equipo es **CA ERwin Data Modeler 7.3** (2008), que no tiene PostgreSQL como base de destino. Para ella están los DDL de `erwin73/`, en SQL estándar para el destino **ODBC/Generic**. También los genera `exportar-modelo`, desde la misma lectura del catálogo, así que tienen las mismas tablas, columnas, largos, nulos, llaves y relaciones que los DDL de PostgreSQL.

| Archivo | Tablas | Únicas | CHECK incluidos | Relaciones |
|---|---|---|---|---|
| `dw_generico.sql` | 8 | 4 | 34 de 47 | 14 |
| `app_generico.sql` | 12: las 10 de `app` y las 2 dimensiones de referencia del DW | 5 | 16 de 19 | 13 |
| `auxiliares_generico.sql` | 8 | 0 | 8 de 8 | 0 |

**Qué contienen:** solo sentencias `CREATE TABLE`, una por tabla, con:
- las columnas, con tipos estándar y `NULL` / `NOT NULL`;
- al final de la lista de columnas, como restricciones de tabla, `PRIMARY KEY (…)`, `UNIQUE (…)`, los `CHECK (…)` simples y `FOREIGN KEY (…) REFERENCES tabla (…)`.

Las tablas van en orden de dependencia: cada tabla referenciada se crea antes de la que la referencia, por ejemplo `dim_tiempo` antes de `hechos_inventario` y `etl_ejecucion` antes de `etl_archivo`.

No hay ningún `ALTER TABLE`. La primera versión ponía las restricciones con `ALTER TABLE … ADD CONSTRAINT`, y erwin 7.3 la rechazó con *Unable to parse PRIMARY*. Por compatibilidad con ese *parser*, las restricciones tampoco llevan nombre (`CONSTRAINT nombre`) ni `ON DELETE`. Sus nombres originales y las reglas al borrar están más abajo, en [Nombres originales de las restricciones y reglas ON DELETE](#nombres-originales-de-las-restricciones-y-reglas-on-delete).

**Qué no contienen**, porque erwin 7.3 con ODBC/Generic no los interpreta:
- nombres de restricción ni `ON DELETE` (ver la sección indicada arriba);
- `CREATE SCHEMA` ni `COMMENT ON`: la descripción de cada tabla va como comentario `--` sobre su `CREATE TABLE`, y las de las columnas están en los diccionarios;
- valores por defecto (`DEFAULT now()`, `DEFAULT 'pendiente'`, …), que están en los diccionarios;
- índices: los 8 del DW, los 6 de `app`, incluidos el índice único parcial `uq_alerta_automatica` y el parcial `ix_alerta_sin_atender`, y el de `monitoreo`;
- columnas calculadas: `monitoreo.verificacion_salud.operativo` queda como `boolean NULL`;
- tildes y símbolos: los archivos son ASCII, porque erwin 7.3 lee los scripts como texto ANSI.

**Con o sin el esquema como prefijo.** Usen primero los archivos con prefijo (`dw.dim_producto`). Si erwin 7.3 no acepta el punto en el nombre, usen los `…_sin_esquema.sql`: las tablas se llaman igual, pero sin el esquema. Sus nombres no se repiten entre esquemas, y `exportar-modelo` lo verifica. En el modelo sin prefijo, el esquema de cada tabla se puede anotar en su *Owner* o *Schema* (Table Properties) para que no se pierda.

### Equivalencias de tipos

Los largos y las precisiones se conservan exactos: `numeric(12,3)`, `numeric(5,4)`, `numeric(4,3)`, `varchar(150)`, `char(64)`, etc.

| Tipo en PostgreSQL (base real) | Tipo en erwin 7.3 | Dónde se usa | Qué se pierde |
|---|---|---|---|
| `timestamp with time zone` (`timestamptz`) | `timestamp` | Fechas de auditoría y de eventos (`fecha_carga`, `creada_en`, `verificado_en`, …) | La zona horaria. La base guarda el instante en UTC y lo muestra en hora de Chile. |
| `text` | `varchar(4000)` | Textos sin largo fijo: `descripcion`, `comentario`, `mensaje`, `motivo`, `agente`, `error` y las columnas de `staging` | El largo ilimitado: en la base, `text` no tiene largo máximo. `4000` es solo el largo que se muestra en el modelo. |
| `jsonb` | `varchar(4000)` | `app.etl_rechazo.datos` y `simulacion.parametro.parametros` | El tipo JSON, su validación y el largo ilimitado: en la base es un documento JSON, y `parametros` guarda el archivo de parámetros completo. |
| `serial`, `smallserial`, `bigserial` | `integer`, `smallint`, `bigint` | Llaves sustitutas de `app` (`usuario_id`, `rol_id`, `acceso_id`, …) | El autoincremento. Anótenlo en la *Definition* o en el informe. |
| `integer` o `bigint` `GENERATED … AS IDENTITY` | `integer`, `bigint` | Llaves sustitutas del DW (`producto_key`, `merma_key`, …) y `verificacion_id` | El autoincremento, como en la fila anterior. |
| `boolean GENERATED ALWAYS AS (…) STORED` | `boolean` (acepta nulos) | `monitoreo.verificacion_salud.operativo` | El cálculo: `coalesce(codigo_http = 200, false)`. |
| `varchar(n)`, `char(n)`, `numeric(p,s)`, `integer`, `smallint`, `bigint`, `date`, `boolean` | Sin cambio | Todo el resto | Nada. |

Si erwin 7.3 no reconoce `boolean` en ODBC/Generic, reemplácenlo por `char(1)` en el script y anótenlo en el informe. Si rechaza `varchar(4000)`, usen el mayor largo que acepte y anótenlo igual.

### Reglas CHECK que quedaron fuera

En los DDL genéricos solo van los `CHECK` simples: comparaciones, `BETWEEN`, `IN`, `IS [NOT] NULL`, `AND`, `OR` y aritmética.

Quedan fuera los que usan:
- expresiones regulares (`~`);
- `CASE`;
- `IS DISTINCT FROM` o funciones (`COALESCE`);
- una igualdad entre dos condiciones, como `(a IS NULL) = (b IS NULL)`.

Siguen vigentes en la base y hay que documentarlas en el informe como reglas implementadas en PostgreSQL:

**DW (13 de 47):**

| Tabla | Regla | Qué exige |
|---|---|---|
| `dim_tiempo` | `ck_dim_tiempo_anio_mes` | `anio_mes` con formato `AAAA-MM` (expresión regular). |
| `dim_tiempo` | `ck_dim_tiempo_fin_semana` | `es_fin_de_semana` es verdadero si y solo si `dia_semana` es 6 o 7. |
| `dim_producto` | `ck_dim_producto_categoria` | `categoria_codigo` solo con minúsculas, dígitos y guion bajo. |
| `dim_producto` | `ck_dim_producto_ean` | `ean` de 8 a 14 dígitos. |
| `dim_producto` | `ck_dim_producto_sku` | `sku` de 3 a 20 caracteres: mayúsculas, dígitos y guion. |
| `dim_motivo` | `ck_dim_motivo_codigo` | `codigo` solo con minúsculas y guion bajo. |
| `hechos_inventario` | `ck_inventario_lote` | `lote` de 1 a 30 caracteres: mayúsculas, dígitos y `. _ / -`. |
| `hechos_riesgo` | `ck_riesgo_dhr` | `dhr` está vacío si y solo si no hay fecha de vencimiento. |
| `hechos_riesgo` | `ck_riesgo_historial` | `dias_historial` entre 0 y `dias_vpd`, y `estado_calculo` coherente: 0 días → `sin_historial`, menos que `dias_vpd` → `parcial`, el resto → `completo`. |
| `hechos_riesgo` | `ck_riesgo_lotes` | `lotes` ≥ 0, y el stock es 0 si y solo si no hay lotes. |
| `hechos_riesgo` | `ck_riesgo_nivel` | `nivel` calculado desde el IR y los umbrales: alto si IR ≥ umbral alto, medio si IR ≥ umbral medio, bajo en otro caso. |
| `hechos_riesgo` | `ck_riesgo_sin_historial` | Sin historial, VPD, DC, UR, IR y nivel van vacíos; con historial, VPD, UR, IR y nivel son obligatorios. |
| `hechos_riesgo_lote` | `ck_riesgo_lote_codigo` | `lote` con el mismo formato que en el inventario. |

**Aplicación (3 de 19):**

| Tabla | Regla | Qué exige |
|---|---|---|
| `alerta` | `ck_alerta_atendida_en` | `atendida_en` tiene valor si y solo si la alerta está atendida. |
| `alerta` | `ck_alerta_envio` | La instrucción, `enviada_en` y `enviada_por` van juntas: o están las tres o ninguna. |
| `alerta` | `ck_alerta_sin_accion` | Con la acción `sin_accion`, las unidades de la acción son 0 o vacías. |

**Auxiliares:** ninguna; los 8 `CHECK` van en el DDL genérico.

La definición exacta de cada una está en la sección *Reglas de validación* de cada tabla en `diccionario_dw.md` y `diccionario_app.md`. En erwin 7.3 se pueden agregar a mano en Table Properties → *Check Constraint* (o *Validation Rule*), como texto, si quieren que aparezcan en el modelo.

### Nombres originales de las restricciones y reglas ON DELETE

En los DDL genéricos las restricciones no tienen nombre ni regla al borrar. Estos son sus nombres en la base, en el mismo orden en que aparecen dentro de cada `CREATE TABLE`, y la regla `ON DELETE` de cada llave foránea, para el informe:

- **`NO ACTION`**: la base no deja borrar el padre mientras tenga hijos. Es lo que PostgreSQL aplica cuando no se declara otra regla, y en erwin es *Restrict* o *No Action*.
- **`CASCADE`**: al borrar el padre se borran sus hijos.
- **`SET NULL`**: al borrar el padre, la columna del hijo queda vacía.

Las 6 relaciones con `CASCADE` o `SET NULL` están todas en `app`:
- `usuario_area` → `usuario` y → `categoria`;
- `asignada_por` → `usuario`;
- `umbral_riesgo` → `categoria`;
- `etl_archivo` → `etl_ejecucion`;
- `etl_rechazo` → `etl_ejecucion`.

Las 14 del DW son `NO ACTION`.

**DW:**

| Tabla | PK | Únicas | CHECK (en el DDL genérico) | Llaves foráneas → padre (ON DELETE) |
|---|---|---|---|---|
| `dw.dim_tiempo` | `pk_dim_tiempo` | `uq_dim_tiempo_fecha` (fecha) | `ck_dim_tiempo_anio`, `ck_dim_tiempo_dia`, `ck_dim_tiempo_dia_semana`, `ck_dim_tiempo_key`, `ck_dim_tiempo_mes`, `ck_dim_tiempo_semana`, `ck_dim_tiempo_trimestre` | — |
| `dw.dim_producto` | `pk_dim_producto` | `uq_dim_producto_sku` (sku) | `ck_dim_producto_anticipacion`, `ck_dim_producto_costo`, `ck_dim_producto_dias_propios`, `ck_dim_producto_dias_vigentes`, `ck_dim_producto_fechas`, `ck_dim_producto_origen`, `ck_dim_producto_origen_dias`, `ck_dim_producto_origen_dias_con_dias`, `ck_dim_producto_unidad` | — |
| `dw.dim_motivo` | `pk_dim_motivo` | `uq_dim_motivo_codigo` (codigo) | — | — |
| `dw.hechos_inventario` | `pk_hechos_inventario` | — | `ck_inventario_stock`, `ck_inventario_vencimiento` | `fk_inventario_producto` (producto_key) → dw.dim_producto (NO ACTION)<br>`fk_inventario_tiempo` (fecha_key) → dw.dim_tiempo (NO ACTION)<br>`fk_inventario_vencimiento` (fecha_vencimiento_key) → dw.dim_tiempo (NO ACTION) |
| `dw.hechos_ventas` | `pk_hechos_ventas` | — | `ck_ventas_unidades` | `fk_ventas_producto` (producto_key) → dw.dim_producto (NO ACTION)<br>`fk_ventas_tiempo` (fecha_key) → dw.dim_tiempo (NO ACTION) |
| `dw.hechos_merma` | `pk_hechos_merma` | `uq_hechos_merma_folio` (folio) | `ck_merma_cantidad`, `ck_merma_costo` | `fk_merma_motivo` (motivo_key) → dw.dim_motivo (NO ACTION)<br>`fk_merma_producto` (producto_key) → dw.dim_producto (NO ACTION)<br>`fk_merma_tiempo` (fecha_key) → dw.dim_tiempo (NO ACTION) |
| `dw.hechos_riesgo` | `pk_hechos_riesgo` | — | `ck_riesgo_anticipacion`, `ck_riesgo_dc`, `ck_riesgo_dias_vpd`, `ck_riesgo_estado`, `ck_riesgo_ir`, `ck_riesgo_stock`, `ck_riesgo_umbrales`, `ck_riesgo_ur`, `ck_riesgo_vpd` | `fk_riesgo_producto` (producto_key) → dw.dim_producto (NO ACTION)<br>`fk_riesgo_tiempo` (fecha_key) → dw.dim_tiempo (NO ACTION)<br>`fk_riesgo_vencimiento` (fecha_vencimiento_key) → dw.dim_tiempo (NO ACTION) |
| `dw.hechos_riesgo_lote` | `pk_hechos_riesgo_lote` | — | `ck_riesgo_lote_cuadre`, `ck_riesgo_lote_stock`, `ck_riesgo_lote_ur`, `ck_riesgo_lote_vendibles` | `fk_riesgo_lote_producto` (producto_key) → dw.dim_producto (NO ACTION)<br>`fk_riesgo_lote_tiempo` (fecha_key) → dw.dim_tiempo (NO ACTION)<br>`fk_riesgo_lote_vencimiento` (fecha_vencimiento_key) → dw.dim_tiempo (NO ACTION) |

**Aplicación:**

| Tabla | PK | Únicas | CHECK (en el DDL genérico) | Llaves foráneas → padre (ON DELETE) |
|---|---|---|---|---|
| `app.rol` | `rol_pkey` | `rol_nombre_key` (nombre) | — | — |
| `app.usuario` | `usuario_pkey` | `usuario_email_key` (email), `usuario_username_key` (username) | — | `usuario_rol_id_fkey` (rol_id) → app.rol (NO ACTION) |
| `app.categoria` | `categoria_pkey` | `categoria_codigo_key` (codigo) | `categoria_dias_anticipacion_check`, `categoria_dias_vpd_check` | — |
| `app.usuario_area` | `pk_usuario_area` | — | — | `usuario_area_asignada_por_fkey` (asignada_por) → app.usuario (SET NULL)<br>`usuario_area_categoria_id_fkey` (categoria_id) → app.categoria (CASCADE)<br>`usuario_area_usuario_id_fkey` (usuario_id) → app.usuario (CASCADE) |
| `app.umbral_riesgo` | `umbral_riesgo_pkey` | — | `umbral_orden` | `umbral_riesgo_actualizado_por_fkey` (actualizado_por) → app.usuario (NO ACTION)<br>`umbral_riesgo_categoria_id_fkey` (categoria_id) → app.categoria (CASCADE) |
| `app.alerta` | `alerta_pkey` | — | `alerta_estado_check`, `alerta_indice_riesgo_check`, `alerta_unidades_riesgo_check`, `ck_alerta_accion`, `ck_alerta_atencion`, `ck_alerta_instruccion`, `ck_alerta_jefatura`, `ck_alerta_lote`, `ck_alerta_origen`, `ck_alerta_unidades_accion`, `ck_alerta_unidades_con_accion` | `alerta_usuario_id_fkey` (usuario_id) → app.usuario (NO ACTION)<br>`fk_alerta_enviada_por` (enviada_por) → app.usuario (NO ACTION)<br>`fk_alerta_producto` (producto_key) → dw.dim_producto (NO ACTION)<br>`fk_alerta_tiempo` (fecha_key) → dw.dim_tiempo (NO ACTION) |
| `app.registro_acceso` | `registro_acceso_pkey` | — | — | `registro_acceso_usuario_id_fkey` (usuario_id) → app.usuario (NO ACTION) |
| `app.etl_ejecucion` | `etl_ejecucion_pkey` | — | `etl_ejecucion_estado_check`, `etl_ejecucion_origen_check` | — |
| `app.etl_archivo` | `etl_archivo_pkey` | `etl_archivo_hash_sha256_key` (hash_sha256) | — | `etl_archivo_ejecucion_id_fkey` (ejecucion_id) → app.etl_ejecucion (CASCADE) |
| `app.etl_rechazo` | `etl_rechazo_pkey` | — | — | `etl_rechazo_ejecucion_id_fkey` (ejecucion_id) → app.etl_ejecucion (CASCADE) |

**Auxiliares:**

| Tabla | PK | Únicas | CHECK (en el DDL genérico) | Llaves foráneas → padre (ON DELETE) |
|---|---|---|---|---|
| `staging.calendario_retiro` | — | — | — | — |
| `staging.productos` | — | — | — | — |
| `staging.stock` | — | — | — | — |
| `staging.ventas` | — | — | — | — |
| `staging.merma` | — | — | — | — |
| `simulacion.parametro` | `pk_simulacion_parametro` | — | `ck_simulacion_parametro_fechas`, `ck_simulacion_parametro_unico` | — |
| `simulacion.producto` | `pk_simulacion_producto` | — | `ck_simulacion_producto_demanda`, `ck_simulacion_producto_origen`, `ck_simulacion_producto_ut`, `ck_simulacion_producto_vida` | — |
| `monitoreo.verificacion_salud` | `pk_verificacion_salud` | — | `ck_verificacion_salud_codigo`, `ck_verificacion_salud_ms` | — |

### Importar en erwin 7.3 (ODBC/Generic)

Repitan estos pasos tres veces, con `erwin73\dw_generico.sql`, `erwin73\app_generico.sql` y `erwin73\auxiliares_generico.sql`:

1. Abran erwin 7.3, cierren cualquier modelo abierto y vayan a **Tools → Reverse Engineer**.
2. En *Reverse Engineer – Select Template*:
   - *New Model Type*: **Logical/Physical**;
   - *Target Database*: **ODBC/Generic**, con la versión más alta que ofrezca.

   Luego **Next**.
3. En *Reverse Engineer – Set Options*:
   - en *Reverse Engineer From*, elijan **Script File** y, con **Browse**, seleccionen el archivo `.sql`;
   - en *Items to Reverse Engineer*, dejen marcados **Tables**, **Primary Keys**, **Foreign Keys** (o *Relationships*), **Alternate Keys** (las llaves únicas) y **Check Constraints** (o *Validation Rules*);
   - en *Infer*, **desmarquen** *Primary Keys* y *Relations*: todo viene declarado en el script, y la inferencia agregaría relaciones que no existen (por ejemplo, desde `ejecucion_id`);
   - en *Case Conversion of Physical Names*, elijan **None**, para que los nombres queden en minúsculas.
4. **Next** o **Finish**. Al terminar, comprueben los totales de la tabla de arriba: tablas, relaciones y llaves únicas, que erwin muestra como *Alternate Keys*.
5. **Si erwin marca un error de sintaxis**, anoten la línea y, en este orden:
   - **con el punto del nombre** (`dw.dim_producto`): usen el archivo `…_sin_esquema.sql`;
   - **en `boolean` o `varchar(4000)`**: vean la nota después de la tabla de equivalencias;
   - **en un `CHECK`**: borren esa línea del `CREATE TABLE` (si era la última de la lista, borren también la coma de la línea anterior) y anoten la regla junto a las que quedaron fuera.
6. **Revisen las relaciones**, igual que en los pasos 2 a 4 de la sección siguiente. En `app`, las dos dimensiones del DW (`dim_producto` y `dim_tiempo`) aparecen solo con su llave: denles un color gris claro y una nota que diga que son del DW.
7. **Reglas al borrar.** En `app`, abran cada relación con regla `CASCADE` o `SET NULL` de la tabla de [nombres originales](#nombres-originales-de-las-restricciones-y-reglas-on-delete) (doble clic en la línea → *RI Actions*) y fijen *Parent Delete* en **Cascade** o **Set Null**. Son 6 relaciones; las demás quedan en *Restrict* / *No Action*, como en la base.
8. **Nombres de las restricciones (opcional).** erwin les pone nombres propios a las restricciones sin nombre. Si quieren que el modelo muestre los de la base, cámbienlos en las propiedades de cada llave (*Key Group*), relación o regla, según la tabla de nombres originales.

Después sigan con los pasos 5 a 8 de la sección siguiente, con estas diferencias en erwin 7.3:
- **Notación IE:** **Model → Model Properties → Notation**.
- **Qué se ve en las tablas:**
  - menú **Format → Entity Display** (en la vista física, *Table Display*), y marquen:
    - **Show Physical Datatype**: tipos con largo y precisión, por ejemplo `numeric(12,3)`;
    - **Show Null Option**;
    - **Show Primary Key Designator**, **Show Foreign Key Designator (FK)** y **Show Alternate Key Designator (AK)**: la unicidad;
  - si no está ahí, usen clic derecho en el diagrama → *Display Options*.
- **Qué se ve en las relaciones:** **Format → Relationship Display**, y marquen **Cardinality** y **Verb Phrase**.
- **Nivel de detalle:** **Format → Display Level → Physical Order** o **Attribute**, para que se vean todas las columnas.
- **Guardar:** **File → Save As**. erwin 7.3 guarda en formato `.er1`: `VigiaMerma_DW.er1`, `VigiaMerma_App.er1` y `VigiaMerma_Auxiliares.er1` en `docs\modelo-datos\`.
- **Exportar con fondo blanco:**
  - En **Format → Default Fonts & Colors** (o *Diagram Properties*), dejen el fondo en blanco y el relleno de las tablas en blanco.
  - Quiten la cuadrícula y los saltos de página en **View**.
  - Seleccionen todo y usen **Edit → Copy Bitmap**, o **Copy Picture** si lo ofrece, y péguenlo en Word como imagen (metarchivo mejorado). El metarchivo es vectorial y no pierde nitidez; el *bitmap* sí.
  - Para un archivo aparte, impriman con **File → Print** en **Microsoft Print to PDF**: queda vectorial.

---

## Paso a paso en erwin Data Modeler (r8 o posterior, con PostgreSQL)

Esta sección es para versiones de erwin que tienen PostgreSQL como destino; con erwin 7.3, importen con la sección anterior y sigan desde el paso 2. Se arman **tres modelos**, uno por cada DDL: el DW, la aplicación y los auxiliares. Los nombres exactos de los menús pueden variar un poco según la versión de erwin; si alguno no aparece donde se indica, búsquenlo con el mismo nombre en la cinta de opciones o en el menú contextual del diagrama.

### 1. Importar cada DDL (Reverse Engineer desde archivo de script)

Repitan estos pasos tres veces, con `dw_erwin.sql`, `app_erwin.sql` y `auxiliares_erwin.sql`:

1. Abran erwin y cierren cualquier modelo abierto. Vayan a **Actions → Reverse Engineer** (en versiones antiguas, **Tools → Reverse Engineer**).
2. En la primera página del asistente:
   - *New Model Type*: **Logical/Physical**;
   - *Target Database*: **PostgreSQL**, con la versión más alta que ofrezca.

   Luego **Next**.
3. En *Reverse Engineer From*, elijan **Script File** y, con **Browse**, seleccionen el archivo `.sql` de `docs\modelo-datos\`.
4. En las opciones:
   - dejen marcados **Tables**, **Primary Keys**, **Foreign Keys** o **Relationships**, **Check Constraints**, **Indexes** y **Comments**; si aparece una opción para cargar los comentarios en *Definition*, actívenla;
   - en *Case Conversion of Physical Names*, elijan **None**, para que los nombres físicos queden en minúsculas, igual que en PostgreSQL;
   - no marquen *Infer Primary Keys* ni *Infer Relations*: las llaves y relaciones vienen declaradas en el script, y la inferencia agregaría relaciones que no existen (por ejemplo, desde `ejecucion_id`).
5. **Finish**. Al terminar, comprueben los totales:

   | Archivo | Tablas | Relaciones |
   |---|---|---|
   | `dw_erwin.sql` | 8 | 14 |
   | `app_erwin.sql` | 12: las 10 de `app` y las 2 dimensiones de referencia del DW | 13 |
   | `auxiliares_erwin.sql` | 8 | 0 |

**Si erwin marca error en alguna línea del script:**
- **Si es una regla `CHECK`** con expresión regular (`~`), con `CASE` o con `IS DISTINCT FROM`: comenten la línea con `--`, importen el script y agreguen la regla a mano (Table Properties → *Check Constraint*), copiándola del diccionario.
- **Si es `GENERATED ALWAYS AS (…) STORED`** (`monitoreo.verificacion_salud.operativo`): dejen la columna como `boolean NULL` y anoten la expresión en su *Definition*.
- **Si es el índice único parcial** `uq_alerta_automatica` o el índice `ix_alerta_sin_atender`, que llevan `WHERE`: importen sin la cláusula `WHERE` y anótenla en la *Definition* del índice.
- **Alternativa: conectarse directo a Supabase.** *Reverse Engineer From* → **Database**. Usen el driver ODBC de PostgreSQL con:
  - host `aws-1-sa-east-1.pooler.supabase.com`, puerto `5432`, base `postgres`;
  - usuario `<usuario del pooler>` o, mejor, el del rol de solo lectura `powerbi_lectura`;
  - SSL en *require*.

  Filtren por el esquema que corresponda (**dw**, **app**, o **staging**, **simulacion** y **monitoreo**). Así erwin lee las reglas directamente del catálogo.

### 2. Revisar el modelo del DW (`VigiaMerma_DW`)

- `hechos_inventario`, `hechos_ventas`, `hechos_riesgo` y `hechos_riesgo_lote` deben mostrar `fecha_key` y `producto_key` como **PK y FK**. En inventario y en riesgo por lote, `lote` también es parte de la PK. Sus relaciones con `dim_tiempo` y `dim_producto` son **identificantes** (línea continua).
- `hechos_merma` tiene relaciones **no identificantes** (línea punteada) con sus tres dimensiones.
- `dim_tiempo` tiene **dos relaciones** con `hechos_inventario`, con `hechos_riesgo` y con `hechos_riesgo_lote`. La segunda debe mostrar el **rol** `fecha_vencimiento_key` y ser **opcional** (acepta nulos).
- `ejecucion_id` aparece en los cinco hechos como columna simple, **sin** relación.
- En cada tabla, revisen la pestaña de *Check Constraints* y la de *Comment* o *Definition*.

### 3. Revisar el modelo de la aplicación (`VigiaMerma_App`)

- **`dw.dim_producto` y `dw.dim_tiempo`** aparecen solo con su llave. Son las dimensiones del DW a las que apunta `app.alerta`.
  - En sus propiedades, comprueben que el *Schema* sea `dw`.
  - Para distinguirlas, denles un color de relleno gris claro (Format → *Fill Color*) y agreguen una nota de texto: «Entidades del DW, ver modelo VigiaMerma_DW».
- **`app.alerta`** tiene dos relaciones no identificantes y obligatorias hacia el DW: `producto_key` → `dw.dim_producto` y `fecha_key` → `dw.dim_tiempo`.
  - Tiene además dos relaciones opcionales con `app.usuario`: `usuario_id`, que es quien la revisó, y `enviada_por`, que es quien envió la instrucción.
  - erwin les dará nombres de rol; dejen los de la columna.
- **`app.usuario_area`** tiene dos relaciones identificantes, con `usuario` y con `categoria`, que forman su PK.
  - La tercera relación, `asignada_por` → `app.usuario`, es no identificante y opcional.
  - Como `usuario_id` y `asignada_por` apuntan a la misma tabla, erwin puede pedir un **rol** para la segunda: usen `asignada_por`.
- **`app.umbral_riesgo`** tiene como PK la misma `categoria_id`: es una relación identificante **1 a 0..1**, una fila de umbrales por categoría.
- **`app.etl_archivo` y `app.etl_rechazo`** dependen de `app.etl_ejecucion`.
- **`app.registro_acceso`** tiene una relación opcional con `app.usuario`.

### 4. Revisar el modelo auxiliar (`VigiaMerma_Auxiliares`)

- Son 8 tablas sin relaciones entre sí ni con el modelo operacional. Agrúpenlas por esquema, con una *Subject Area* o un recuadro por esquema: `staging`, `simulacion` y `monitoreo`.
- Las tablas de `staging` no tienen PK: son una copia fiel de los archivos. erwin las muestra sin llave; es lo esperado.
- Para el informe, este modelo va **aparte** del DW y de la aplicación, como componentes auxiliares.

### 5. Armar el modelo lógico (vista *Logical*)

erwin copia los nombres físicos como nombres lógicos. Para el modelo lógico, usen los **nombres de negocio** de la columna *Entidad lógica* de cada diccionario:

| Tabla física | Entidad lógica | Tabla física | Entidad lógica |
|---|---|---|---|
| `dim_tiempo` | Tiempo | `rol` | Rol |
| `dim_producto` | Producto | `usuario` | Usuario |
| `dim_motivo` | Motivo de Merma | `usuario_area` | Área del Usuario |
| `hechos_inventario` | Inventario Diario | `categoria` | Categoría |
| `hechos_ventas` | Venta Diaria | `umbral_riesgo` | Umbral de Riesgo |
| `hechos_merma` | Registro de Merma | `alerta` | Alerta |
| `hechos_riesgo` | Indicador de Riesgo | `registro_acceso` | Registro de Acceso |
| `hechos_riesgo_lote` | Riesgo por Lote | `etl_ejecucion` | Ejecución ETL |
| | | `etl_archivo` | Archivo Cargado |
| | | `etl_rechazo` | Registro Rechazado |

Los nombres lógicos de cada atributo están en la columna *Atributo lógico* de `diccionario_dw.md` y `diccionario_app.md`. Por ejemplo, `vpd` → *Venta Promedio Diaria* y `password_hash` → *Hash de Contraseña*.

Al cambiar un nombre lógico, revisen en la vista *Physical* que el nombre de la tabla o columna **no haya cambiado**. Si cambió, fijen los nombres físicos con la opción **Harden Physical Names**, o escriban de nuevo el nombre físico en sus propiedades.

### 6. Mostrar en el modelo físico los tipos, nulos, llaves, unicidad y cardinalidades

En la vista **Physical** de cada modelo:

1. **Notación.** Abran **Model → Model Properties** y, en la pestaña *Notation*, elijan **IE** (Information Engineering, «pata de gallo») para el modelo lógico y el físico.
2. **Nivel de detalle.** Hagan clic derecho en un espacio vacío del diagrama → **Display Level** → **Column** (o *Attribute* en la vista lógica), para que se vean todas las columnas y no solo las llaves.
3. **Opciones de la tabla.** Abran **Format → Diagram Properties** (o clic derecho en el diagrama → *Properties*) y, en la pestaña *Table* o *Entity*, marquen:
   - **Physical Datatype**: muestra el tipo con su largo y precisión, por ejemplo `numeric(12,3)`, `varchar(150)` o `numeric(5,4)`;
   - **Null Option**: `NULL` / `NOT NULL` junto a cada columna;
   - **Primary Key Designator** y **Foreign Key Designator (FK)**: las marcas `PK` y `FK`; la PK queda sobre la línea que divide la tabla;
   - **Alternate Key Designator (AK)**: la **unicidad**. Cada llave única aparece como `AK1`, `AK2`, …; por ejemplo, `username` y `email` en `usuario`, `codigo` en `categoria`, `hash_sha256` en `etl_archivo`; y en el DW, `fecha` en `dim_tiempo`, `sku` en `dim_producto`, `codigo` en `dim_motivo` y `folio` en `hechos_merma`;
   - **Inversion Entry (IE)**, si lo ofrece: marca las columnas con índice no único.
4. **Opciones de la relación.** En la pestaña *Relationship* de las mismas propiedades, marquen:
   - **Cardinality**: muestra la cardinalidad (`1`, `0..1`, `0..N` / `P`, `Z`, `N`) además de la pata de gallo;
   - **Verb Phrase** o **Relationship Name**, si quieren que se lea el nombre de la llave foránea;
   - **Role Name**: muestra los roles `fecha_vencimiento_key` y `asignada_por`.
5. **Cardinalidades.** Revisen en las propiedades de cada relación (doble clic sobre la línea) que *Cardinality* y *Nulls* coincidan con la tabla *Relaciones* del diccionario:
   - **identificante**: obligatoria, «uno a cero o más»;
   - **no identificante**: obligatoria (*No Nulls*) u opcional (*Nulls Allowed*), según si la columna acepta nulos;
   - `umbral_riesgo`: **cero o uno** (*Zero or One*).
6. **Distribución.**
   - **DW:** en estrella, con los hechos al centro y las dimensiones alrededor. Si queda muy cargado, usen dos *Subject Areas*: una con inventario, ventas y merma, y otra con riesgo.
   - **Aplicación:** con `usuario` y `categoria` al centro, las tablas del ETL a un lado y las dos dimensiones del DW junto a `alerta`.

   Usen **Layout → Auto Layout** como punto de partida y ajusten a mano.

### 7. Guardar los modelos

Guarden cada modelo con **File → Save As**, formato *erwin Model* (`.erwin`), en `docs\modelo-datos\`:

| Modelo | Archivo |
|---|---|
| Data warehouse | `docs\modelo-datos\VigiaMerma_DW.erwin` |
| Aplicación | `docs\modelo-datos\VigiaMerma_App.erwin` |
| Componentes auxiliares | `docs\modelo-datos\VigiaMerma_Auxiliares.erwin` |

Si después cambia el esquema, regeneren los `.sql` con `exportar-modelo` y actualicen cada modelo con **Actions → Complete Compare**, comparándolo contra el script nuevo. Así no se pierden la distribución, los colores ni los nombres lógicos.

### 8. Exportar las vistas lógica y física (fondo blanco, buena resolución)

Para cada modelo, exporten **dos imágenes**: la vista *Logical* y la vista *Physical*. Cambien de vista con la lista desplegable *Logical / Physical* de la barra de herramientas.

1. **Fondo blanco.**
   - En **Format → Diagram Properties** (o *Theme*), elijan el tema por defecto o uno claro, y fijen **Background** en blanco.
   - Quiten la cuadrícula y los saltos de página: clic derecho en el diagrama → desmarquen **Display Grid** y **Display Page Breaks**.
   - Si las tablas tienen relleno de color, cámbienlo a blanco o a un gris muy claro, salvo las dos dimensiones de referencia del DW en el modelo de la aplicación.
2. **Encuadre.**
   - Usen **View → Zoom → Fit Model** (o *Zoom to Fit*), para que todo el diagrama quepa.
   - Si usaron *Subject Areas*, exporten cada una por separado.
3. **Exportar como imagen vectorial, la mejor calidad:**
   - Seleccionen todo con **Ctrl+A**.
   - Usen **Edit → Copy as Picture**. En algunas versiones se llama *Copy Diagram as Picture* o *Copy Bitmap*; si da a elegir, usen *Metafile/EMF*.
   - Péguenlo en Word con **Pegado especial → Imagen (metarchivo mejorado)**. Al ser vectorial, no pierde nitidez al ampliarla en el informe.
4. **Exportar como archivo de imagen:**
   - Usen **File → Export → Diagram Image**, o **File → Save As** con tipo imagen, según la versión.
   - Elijan **PNG** y la mayor resolución que ofrezca, al menos **300 ppp**, o un tamaño de al menos 3000 px de ancho.
   - Si la versión no exporta imágenes, usen **File → Print** con la impresora **Microsoft Print to PDF**: queda vectorial y se recorta en el informe.
5. **Nombres sugeridos**, en `docs\modelo-datos\`:
   - `dw_logico.png`, `dw_fisico.png`;
   - `app_logico.png`, `app_fisico.png`;
   - `auxiliares_fisico.png`.
6. **Revisión antes de insertar en el informe.** Abran la imagen al 100 % y comprueben que:
   - se lean los tipos con su largo, por ejemplo `numeric(12,3)`;
   - se vean las marcas `PK`, `FK` y `AK` y los `NULL` / `NOT NULL`;
   - la pata de gallo se distinga en cada relación.

Si se pide, generen además el reporte de diccionario de datos de erwin (**Tools → Report Designer**), o usen `diccionario_dw.md` y `diccionario_app.md`.

Suban a GitHub los `.erwin` y las imágenes exportadas.
