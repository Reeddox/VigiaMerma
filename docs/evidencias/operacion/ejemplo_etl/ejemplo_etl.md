# Ejemplo del ETL para la defensa: de una fila del archivo al índice de riesgo

**Qué muestra:** cómo el ETL estandariza y valida un archivo de stock, y cómo queda la fila válida en el almacén de datos, con su índice de riesgo. Se usa el **producto de control `20999999`**, que es ficticio y se usa para comprobar los cálculos del informe. El archivo no tiene datos reales de la sucursal.

**Cómo se generó (10-12-2026):**
- Se usaron las mismas funciones del ETL, `leer_archivo` (`merma_etl/extraccion.py`) y `validar` (`merma_etl/validacion.py`), con `hoy = 10-12-2026` y los SKU de `dw.dim_producto`.
- **No se escribió en la base:** la lista de SKU y el almacén se leyeron de Supabase en una conexión de solo lectura.

## 1. Archivo de entrada

`stock_2026-12-09.csv`, con separador `;`, como lo exporta Excel en español:

```
Fecha;Código;Lote;Stock;Fecha vencimiento
09-12-2026;20999999.0; lc-001 ;120;18-12-2026
09-12-2026;12345678;L-77;30;15-12-2026
09-12-2026;20999998;LF-01;-5;20-12-2026
```

**Fecha del archivo:** es el inventario del **09-12-2026**, el último cargado en el almacén. La fila 2 coincide con lo cargado ese día para el producto de control (lote `LC-001`, 120 u., vence el 18-12-2026).

Cada fila muestra un caso:

| Fila | Qué prueba |
|---|---|
| 2 | Formatos "sucios" que el ETL corrige: SKU como número de Excel (`20999999.0`), lote con espacios y en minúsculas |
| 3 | SKU que no existe en el maestro de productos |
| 4 | Stock negativo |

## 2. Lectura (`leer_archivo`)

- Los encabezados se estandarizan (`Código` → `sku`, `Fecha vencimiento` → `fecha_vencimiento`).
- Todo se lee como texto, sin interpretar los valores.
- La columna `_fila` guarda el número de fila en el archivo; la fila 1 es el encabezado.

| _fila | fecha | sku | lote | stock | fecha_vencimiento |
|---|---|---|---|---|---|
| 2 | 09-12-2026 | 20999999.0 | ` lc-001 ` | 120 | 18-12-2026 |
| 3 | 09-12-2026 | 12345678 | L-77 | 30 | 15-12-2026 |
| 4 | 09-12-2026 | 20999998 | LF-01 | -5 | 20-12-2026 |

## 3. Validación (`validar`)

**Filas válidas (1):**

| _fila | fecha | sku | lote | stock | fecha_vencimiento |
|---|---|---|---|---|---|
| 2 | 2026-12-09 | 20999999 | LC-001 | 120.0 | 2026-12-18 |

En la fila 2:
- el SKU pierde el `.0` que agrega Excel;
- el lote queda sin espacios y en mayúsculas;
- las fechas pasan de `dd-mm-aaaa` a fecha;
- el stock pasa a número.

**Filas rechazadas (2):**

| Fila | Motivo | Datos originales |
|---|---|---|
| 3 | SKU no existe en el maestro de productos: 12345678 | fecha 09-12-2026 · sku 12345678 · lote L-77 · stock 30 · vencimiento 15-12-2026 |
| 4 | stock negativo | fecha 09-12-2026 · sku 20999998 · lote LF-01 · stock -5 · vencimiento 20-12-2026 |

En una carga real:
- los rechazos quedan en `app.etl_rechazo`, con su fila y su motivo, y el archivo sigue cargándose con las filas válidas;
- la fila 2 ya existe en `dw.hechos_inventario` con la misma llave (fecha, producto, lote). El ETL la contaría como existente y no la duplicaría (`ON CONFLICT … DO NOTHING`).

## 4. Fila cargada en el almacén y su riesgo

**`dw.hechos_inventario`**, último inventario cargado (09-12-2026), por la ejecución programada 10 del 10-12-2026 (ver `../etl_20261210.md`):

| Fecha | SKU | Lote | Stock | Vencimiento |
|---|---|---|---|---|
| 09-12-2026 | 20999999 | LC-001 | 120 | 18-12-2026 |

La fila válida del archivo coincide con la cargada.

**Índice de riesgo** (`dw.v_riesgo_actual`), calculado al **10-12-2026**, categoría Lácteos:

| Indicador | Valor | Cálculo |
|---|---|---|
| VPD | 15 u./día | ventas de los últimos 7 días / 7 |
| DHR | 5 días | vencimiento 18-12 − 3 días de anticipación de Lácteos − 10-12 |
| DC | 8 días | stock / VPD = 120 / 15 |
| UR | 45 u. | máx(0; 120 − 15 × 5) |
| IR | 0,375 | UR / stock = 45 / 120 |
| Nivel | **medio** | umbrales de Lácteos: medio desde 0,25, alto desde 0,50 |

**Por lote** (`dw.v_riesgo_lote`): `LC-001` tiene 120 u., de las cuales 75 se alcanzan a vender antes del retiro, así que la UR es 45. El producto tiene un solo lote, y la UR del producto es la de ese lote.

Son los mismos valores del ejemplo del informe (stock 120, VPD 15, DHR 5 → UR 45, IR 0,375).
