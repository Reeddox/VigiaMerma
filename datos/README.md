# VigiaMerma · Núcleo de datos

Proyecto de título INACAP: *Solución de inteligencia de negocios para la gestión preventiva de merma en productos perecibles: caso Tottus Los Carrera*.
Equipo: Oscar Acevedo y Sebastián Ojeda.

Esta carpeta contiene la primera pieza del sistema:

| Componente | Dónde | Requerimientos |
|---|---|---|
| Esquema PostgreSQL (`staging`, `dw`, `app`) | `sql/` | RF-09, RF-12, RF-14 a RF-19 |
| Generador de datos de prueba con errores a propósito | `merma_etl/generador.py` | — |
| Base mixta (productos y calendario reales, movimientos simulados) y modo diario | `merma_etl/generador_mixto.py` | RF-42 |
| Cumplimiento de alertas para Power BI | `sql/10_base_mixta.sql` (`app.v_cumplimiento_alertas`) | RF-41 |
| ETL: extracción, validación, estandarización, carga incremental, bitácora | `merma_etl/` | RF-06 a RF-13 |
| Índice de riesgo y alertas | `merma_etl/indice.py`, `merma_etl/carga.py` | RF-20 a RF-27, RF-36 |
| Pruebas automáticas (216) | `tests/` | — |

La API (FastAPI), la app (Flutter) y los reportes de Power BI leen de este núcleo y se construyen después.

```
datos/
├── sql/
│   ├── 01_esquemas.sql … 12_monitoreo.sql  # se aplican en orden; son idempotentes
│   └── opcional/rol_lectura_powerbi.sql  # usuario de solo lectura para Power BI
├── merma_etl/
│   ├── __main__.py      # línea de comandos
│   ├── generador.py     # datos de prueba
│   ├── generador_mixto.py # base mixta y modo diario
│   ├── programado.py    # carga diaria: días pendientes y cuándo notificar (RF-13)
│   ├── operacion.py     # respaldo, restauración (RNF-10), recarga de la base y disponibilidad (RNF-07)
│   ├── extraccion.py    # lectura de CSV / Excel
│   ├── normalizacion.py # estandarización de SKU, fechas, números, categorías, motivos
│   ├── validacion.py    # reglas de calidad (función pura, sin base de datos)
│   ├── indice.py        # fórmulas VPD, DHR, DC, UR, IR y clasificación
│   ├── carga.py         # staging, DW, bitácora, índice y alertas en PostgreSQL
│   └── pipeline.py      # orquesta una ejecución completa
└── tests/
```

---

## 1. Instalación local

**Requisitos:** Python 3.11 o superior y PostgreSQL 15 o superior (instalado o con Docker).

```bash
# 0) Todos los comandos se ejecutan dentro de la carpeta datos/
cd datos

# 1) Entorno de Python
python -m venv .venv
source .venv/bin/activate          # Windows PowerShell: .venv\Scripts\Activate.ps1
pip install -r requirements.txt

# 2) PostgreSQL con Docker (o use su instalación local)
docker run --name merma-pg -e POSTGRES_PASSWORD=postgres -p 5432:5432 -d postgres:16
docker exec -it merma-pg psql -U postgres -c "CREATE DATABASE merma;" -c "CREATE DATABASE merma_test;"

# 3) Variables de entorno
cp .env.example .env               # Windows: copy .env.example .env

# 4) Crear esquemas, generar datos y cargarlos
python -m merma_etl esquema
python -m merma_etl generar --fecha-fin 2026-10-26
python -m merma_etl -v cargar
python -m merma_etl resumen
```

Resultado esperado de `cargar` con los valores por defecto (semilla 42, 60 días):

```
Ejecución 1: con_rechazos
  archivos procesados 182, omitidos (ya cargados) 0
  registros leídos 5422, válidos 5405, rechazados 17, nuevos 5396, ya existentes 9
  índice al 2026-10-27: 36 productos, 7 en riesgo alto
  notificaciones push enviadas: 0
```

Los 17 rechazos son exactamente los errores inyectados por el generador. Los 9 "ya existentes" son las categorías del calendario, que ya venían en las semillas con los mismos valores. Si se vuelve a ejecutar `cargar`, todos los archivos aparecen como *omitidos* y no se duplica nada.

### Comandos disponibles

| Comando | Qué hace |
|---|---|
| `python -m merma_etl esquema` | Crea o actualiza los esquemas. Se puede repetir sin perder datos. |
| `python -m merma_etl generar [--fecha-fin AAAA-MM-DD] [--dias 60] [--semilla 42] [--formato csv\|xlsx] [--sin-errores] [--salida carpeta]` | Genera archivos de prueba. |
| `python -m merma_etl generar-mixto --seleccion archivo.xlsx --salida carpeta [--desde 2026-09-01] [--hasta 2026-11-30] [--semilla 2026] [--sin-cajas]` | Genera la base mixta (ver sección 5.1). |
| `python -m merma_etl generar-dia [--carpeta carpeta] [--salida carpeta] [--fecha AAAA-MM-DD]` | Genera los archivos de un día desde el último cierre cargado, aplicando las alertas atendidas ese día (ver sección 5.2). Sin `--carpeta`, lee los parámetros del esquema `simulacion` y exige `--salida`. |
| `python -m merma_etl registrar-simulacion --carpeta carpeta` | Guarda en el esquema `simulacion` la semilla y los parámetros por producto de una base mixta generada (ver sección 5.3). |
| `python -m merma_etl disponibilidad --desde AAAA-MM-DD [--hasta AAAA-MM-DD] [--informe archivo.md]` | Informe de disponibilidad de la API en horario de atención (RNF-07) a partir del esquema `monitoreo`: porcentaje sobre las verificaciones hechas, caídas y huecos del monitor (ver sección 5.3). |
| `python -m merma_etl ponerse-al-dia [--origen manual\|programada] [--sin-notificaciones]` | Genera y carga cada día pendiente hasta ayer (hora de Chile). Solo el día de ayer notifica (ver sección 5.3). |
| `python -m merma_etl cargar [--entrada carpeta] [--origen manual\|programada] [--fecha-calculo AAAA-MM-DD] [--sin-notificaciones]` | Ejecuta el ETL completo y calcula el índice. |
| `python -m merma_etl indice [--fecha-calculo AAAA-MM-DD]` | Solo recalcula el índice (p. ej. tras cambiar umbrales o el período n). |
| `python -m merma_etl resumen` | Muestra la última ejecución y los 15 productos de mayor riesgo. |
| `python -m merma_etl exportar-modelo [--salida carpeta]` | Genera desde la base, en una transacción de solo lectura, los DDL para erwin (`dw_erwin.sql`, `app_erwin.sql` y `auxiliares_erwin.sql`) los diccionarios de datos del DW y de la aplicación y, en `erwin73/`, la variante en SQL estándar para erwin 7.3 con ODBC/Generic (por defecto en `docs/modelo-datos`). |
| `python -m merma_etl reiniciar-dw --confirmar` | Borra y recrea el DW, las alertas y la bitácora; conserva usuarios, categorías y umbrales. Después hay que volver a ejecutar `cargar`. |

Agregue `-v` antes del comando para ver el detalle por archivo.

### Notificaciones push (RF-40)

Después de calcular el índice, `cargar` (e `indice`) envían **una sola notificación por área** que tenga alertas automáticas **nuevas**, por ejemplo «3 productos en riesgo alto en Lácteos». La notificación va al tema `area_<código>` de Firebase Cloud Messaging, al que la app suscribe a los usuarios operativos de esa área. Al tocarla, la app abre la pestaña Alertas.

- Una alerta es *nueva* si la creó este cálculo. Si se repite la carga del mismo día, las alertas solo se actualizan y no se vuelve a notificar.
- El envío se hace **después** de guardar la carga y cerrar la bitácora. Si Firebase falla, el error queda en el log y la carga no falla.
- Sin la variable `FIREBASE_CREDENCIALES`, no se envía nada (`notificaciones push enviadas: 0`).

Para activarlas, agreguen en `datos\.env` la ruta de la clave de la cuenta de servicio de Firebase, guardada **fuera del repositorio**:

```
FIREBASE_CREDENCIALES=C:\Users\<usuario>\Documents\VigiaMerma_secretos\firebase.json
```

En la carga diaria de GitHub Actions, la clave está en el secreto `FIREBASE_CREDENCIALES_JSON`: el flujo la escribe en un archivo temporal, define `FIREBASE_CREDENCIALES` con esa ruta y lo borra al terminar (ver sección 5.3).

---

## 2. Instalación en Supabase

1. Cree un proyecto en [supabase.com](https://supabase.com) y guarde la contraseña de la base.
2. En el panel del proyecto, botón **Connect** → copie la cadena del **Session pooler** (puerto 5432).
   Se usa el *pooler* porque la conexión directa es solo IPv6 en el plan gratuito, y muchas redes y servicios (incluido Render) salen por IPv4.
3. En `.env`, reemplace `DATABASE_URL` por esa cadena con la contraseña y agregue `?sslmode=require` al final:
   ```
   DATABASE_URL=postgresql://postgres.<REF>:<CLAVE>@aws-<N>-<REGION>.pooler.supabase.com:5432/postgres?sslmode=require
   ```
   Si la contraseña tiene caracteres como `@`, `#` o `/`, escríbalos codificados (`%40`, `%23`, `%2F`).
4. Cree los esquemas, de una de estas dos formas:
   - Desde su computador: `python -m merma_etl esquema`
   - Desde el **SQL Editor** de Supabase: pegue y ejecute `sql/01_…` a `sql/11_…`, **en orden**.
5. Cargue los datos: la base mixta se carga con el procedimiento de `../docs/operacion/recarga_supabase.md`, que también activa la carga diaria y el respaldo.
6. (Opcional) Usuario de solo lectura para Power BI: edite la contraseña en `sql/opcional/rol_lectura_powerbi.sql` y ejecútelo una vez en el SQL Editor.

**Seguridad.** Los esquemas `staging`, `dw` y `app` no se exponen en la API REST automática de Supabase (solo se exponen los esquemas listados en *Exposed schemas*, por defecto `public`); no los agregue en *Settings → API → Exposed schemas*. Según la arquitectura del informe, solo el ETL, el backend y Power BI se conectan a la base. No use la base de Supabase para las pruebas automáticas: las pruebas borran los esquemas.

---

## 3. Pruebas automáticas

```bash
python -m pytest                    # pruebas unitarias; las de integración se omiten
```

Para incluir las pruebas de integración (necesitan PostgreSQL), defina `TEST_DATABASE_URL` en `.env` apuntando a una base **cuyo nombre contenga `test`** (p. ej. `merma_test`). Las pruebas borran y recrean los esquemas de esa base; la regla del nombre evita ejecutarlas por error sobre la base de trabajo.

```bash
python -m pytest                    # con TEST_DATABASE_URL definida: todas (el número está en docs/trazabilidad/matriz_trazabilidad.md)
python -m pytest -m "not integracion"   # solo unitarias
```

| Archivo | Qué verifica |
|---|---|
| `test_indice.py` | Fórmulas, ejemplo del informe (120, 15, 5 → 45 y 0,375), casos límite, clasificación y cambio de umbral (RF-26), ventana de n días (RF-25) |
| `test_validacion.py` | Nulos, duplicados exactos y con valores distintos, fechas inválidas y futuras, negativos, SKU inexistente, estandarización |
| `test_normalizacion.py` | Formatos de SKU, fechas, números con coma decimal, categorías y motivos |
| `test_extraccion.py` | Lectura de CSV (`;` y `,`, UTF-8 y Latin-1) y Excel, columnas faltantes, archivo vacío |
| `test_generador.py` | Archivos generados, determinismo, manifiesto de errores, producto de control |
| `test_generador_mixto.py` | Base mixta (RF-42): lectura de la selección con ceros iniciales, relleno de áreas, controles con sus días, calendario por producto, cajas completas de UT, venta ponderada, determinismo, retiro, rebaja y reubicación en el modo diario |
| `test_base_mixta.py` | Carga de la base mixta, controles, calendario por producto (RF-20), estado del cálculo y días de historial (RF-21), sin alerta sin historial (RF-36), acciones según el día de atención y cumplimiento de alertas (RF-41) |
| `test_programado.py` | Carga diaria (RF-13): días pendientes hasta ayer, solo el último día notifica, parámetros en el esquema `simulacion`, el día generado desde la base es igual al generado desde la carpeta, independiente del orden de los lotes, controles con los resultados del informe cada día |
| `test_no_funcionales.py` | Cálculos de la medición de tiempos (percentiles, criterio de 3 s, RNF-06), disponibilidad sobre las verificaciones hechas con los huecos del monitor aparte (RNF-07), flujo `disponibilidad.yml` (sin `schedule`, solo en horario de atención si llega sin inputs) y esquema `monitoreo` |
| `test_operacion.py` | Flujos de GitHub Actions (solo `workflow_dispatch`, sin `schedule` ni inputs obligatorios, porque los dispara cron-job.org; sin artefactos en el ETL, respaldo cifrado por 7 días con los cuatro esquemas), restauración de un respaldo cifrado con los mismos conteos (RNF-10), pasos de la recarga sin notificaciones, solo localhost |
| `test_notificaciones.py` | Notificaciones push (RF-40): tema por área, una notificación por área con alertas nuevas, sin reenvío al repetir la carga, sin credenciales no se envía nada, un error de envío no hace fallar la carga. Nunca llama a Firebase |
| `test_integracion.py` | Carga completa: rechazos = errores inyectados, staging = filas de origen (RF-06), bitácora (RF-12), recarga sin duplicar (RF-13), dimensión tiempo (RF-16), índice del producto de control, alertas, cambio de umbral y de n |

---

## 4. Archivos de entrada

El ETL procesa todos los `.csv`, `.xlsx` y `.xls` de la carpeta de entrada. El tipo se reconoce por el **inicio del nombre** y se cargan en este orden:

| Prefijo del archivo | Tipo | Columnas (obligatorias en **negrita**) | Clave para duplicados |
|---|---|---|---|
| `calendario…` | calendario de retiro | **categoria**, **dias_anticipacion** | categoria |
| `productos…` / `maestro…` | maestro de productos | **sku**, **descripcion**, **categoria**, marca, unidad_medida (UN/KG), costo_unitario, ean, dias_anticipacion, tipo_retiro, origen_dias (tabla/respaldo), origen (real/simulado) | sku |
| `stock…` / `inventario…` | stock al cierre | **fecha**, **sku**, **stock**, fecha_vencimiento (obligatoria si stock > 0) | fecha + sku |
| `ventas…` | ventas del día | **fecha**, **sku**, **unidades** | fecha + sku |
| `merma…` | registros de merma | **folio**, **fecha**, **sku**, **cantidad**, motivo (si falta: `otro`) | folio |

- Los encabezados se aceptan con tildes, mayúsculas y algunos alias (`Código` → `sku`, `Vencimiento` → `fecha_vencimiento`, `Unidades vendidas` → `unidades`, etc.).
- **Calendario por producto (opcional).** Si el maestro trae `dias_anticipacion` (0 a 60), el producto usa esos días en vez de los de su categoría, y un cambio posterior del calendario de la categoría no los pisa. `origen_dias` dice si vienen de la tabla de retiro (`tabla`) o de un valor de respaldo (`respaldo`), y no se acepta sin `dias_anticipacion`. El EAN se guarda como texto de 8 a 14 dígitos, conservando los ceros iniciales.
- CSV con `;` o `,`, en UTF-8 o Latin-1. Fechas `AAAA-MM-DD`, `DD/MM/AAAA`, `DD-MM-AAAA` o celdas de fecha de Excel. Números con punto o coma decimal (`12,5`, `1.234,5`).

> **Supuesto por validar:** la estructura real de las exportaciones de Tottus no se conoce aún. Cuando se tengan, basta con ajustar los alias de `normalizacion.py`; el resto del sistema no cambia.

### Reglas de validación (RF-10)

Una fila se **rechaza** (queda en `app.etl_rechazo` con archivo, número de fila, motivo y datos originales, y no entra al DW) si:

- falta un campo obligatorio;
- una fecha no existe o no se entiende, o es posterior a hoy;
- un número no se entiende, es negativo, o la merma es 0;
- el SKU no está en el maestro, la categoría no existe o el motivo no se reconoce;
- el stock es mayor a 0 sin fecha de vencimiento, o el vencimiento está fuera de rango (más de 1 año antes o 2 años después de la fecha);
- es un **duplicado exacto** de otra fila (se conserva la primera);
- comparte la clave con otra fila pero con **valores distintos** (se rechazan todas, porque no se sabe cuál es la correcta).

Un archivo sin las columnas obligatorias o ilegible se registra como error del archivo y la ejecución queda `con_errores`; el resto de los archivos se procesa igual.

### Solo datos nuevos (RF-13)

1. Cada archivo procesado se registra con su huella SHA-256 en `app.etl_archivo`; si vuelve a aparecer igual, se omite.
2. Si llega un archivo distinto con filas ya cargadas, esas filas se descartan en el DW (`ON CONFLICT DO NOTHING`) y se cuentan como *ya existentes*.
3. El maestro de productos y el calendario de retiro sí **actualizan** los valores existentes (por ejemplo, un cambio en los días de anticipación).

Cada archivo es una transacción: si uno falla, los anteriores quedan cargados. Cada ejecución queda en `app.etl_ejecucion` (consulte `app.v_bitacora_etl`) con su estado: `exitoso`, `con_rechazos`, `con_errores` o `fallido`.

---

## 5. Datos de prueba

`generar` simula día a día, por lotes y con salida FEFO, las ventas, reposiciones, retiros por calendario y mermas de 34 productos de 9 categorías, más un **producto de control**. Todo es determinista: la misma semilla produce los mismos archivos.

Además escribe `errores_inyectados.json`, con cada error, su archivo, su fila y cuántos rechazos debe producir. Las pruebas de integración comparan ese manifiesto con lo que rechazó el ETL.

| Errores que deben **rechazarse** | Errores que deben **estandarizarse** (no se rechazan) |
|---|---|
| SKU vacío (stock y maestro) | SKU con espacios |
| Stock negativo | SKU con `.0` (exportado como número desde Excel) |
| Fecha inexistente (`31/09/2026`) | Fecha en formato `dd/mm/aaaa` |
| Stock no numérico (`doce`) | Motivo con sinónimo y mayúsculas (`VENCIDO`) |
| Fila de stock duplicada exacta | Categoría en mayúsculas y con espacios (`LÁCTEOS`) |
| Ventas con misma fecha y SKU, pero otro valor (2 rechazos) | Categoría del calendario en mayúsculas |
| Venta con fecha futura | |
| Unidades vacías | |
| SKU inexistente en el maestro | |
| Motivo de merma desconocido | |
| Merma con cantidad 0 | |
| Folio de merma repetido | |
| Producto con categoría inexistente | |
| Producto duplicado | |
| Días de anticipación no numéricos | |

**Producto de control** `20999999` *Yogur control (caso de prueba)*: en la fecha de cálculo tiene stock 120, vende 15 diarias y le quedan 5 días hasta el retiro, así que debe dar **UR = 45, IR = 0,375, DC = 8, nivel medio**. Es el ejemplo del informe y sirve para comprobar el cálculo de punta a punta.

Los días de anticipación por categoría y los umbrales (medio 0,25; alto 0,50) son **valores de prueba**: deben reemplazarse por el calendario real de Tottus y los umbrales que se validen con la jefatura.

### 5.1 Base mixta (RF-42)

`generar-mixto` arma una base para validar el sistema con **productos reales y movimientos simulados**.

| Real (de la selección de productos) | Simulado |
|---|---|
| SKU, EAN, descripción y área | Stock por lote, ventas, reposición y merma día a día |
| Unidades vendidas en el período de referencia (solo como **peso** para repartir la venta del área) | Volumen de venta del área (promedio de la categoría en el generador de prueba) |
| Unidad de transporte (UT, unidades por caja) | Costo unitario (dentro del rango del área) y vida útil |
| Días de anticipación y tipo de retiro de la tabla de retiro (`origen_dias`: `tabla` o `respaldo`) | Productos de relleno de pescados (`9007…`) y congelados (`9009…`), hasta 15 por área |
| | Los 2 productos de control (`20999999` y `20999998`), con sus 3 días explícitos |

**Los datos reales no entran al repositorio.** La selección (`seleccion_productos.xlsx`, filas con `seleccionado = si`), el script que la arma y los archivos generados quedan en una carpeta fuera del repo. Las pruebas usan una selección inventada (`tests/conftest.py`).

```powershell
python -m merma_etl esquema
python -m merma_etl generar-mixto --seleccion C:\ruta\seleccion_productos.xlsx --salida C:\ruta\entrada_mixta
python -m merma_etl cargar --entrada C:\ruta\entrada_mixta
```

Por defecto simula del 01-09-2026 al 30-11-2026 (91 días) con la semilla 2026; la fecha de cálculo queda en el 01-12-2026. Reglas:

- **Reposición en cajas completas:** cada pedido se redondea hacia arriba a un múltiplo de la UT. Con `--sin-cajas` se repone la cantidad exacta.
- **Venta ponderada:** la venta del área se reparte entre sus productos según sus unidades reales.
- **Vida útil:** se sortea en el rango del área, pero siempre deja entre la recepción y el retiro los días necesarios para vender una caja con la demanda media, más uno (y al menos 3).
- **Calendario por área** (cuando el producto no trae días propios): lácteos 10, quesos 10, panadería 2, pastelería 3, platos preparados 5, carnes 2, pescados 2, frutas y verduras 2, congelados 20.
- **Reproducible:** la misma selección y la misma semilla generan los mismos archivos.

Además de los archivos de entrada, escribe dos archivos de apoyo, que el ETL no carga:
- `simulacion_productos.csv`: demanda, vida útil, UT y sobrepedido de cada producto; lo usa el modo diario.
- `parametros_generacion.json`: semilla, período, días por área, huella SHA-256 de la selección, productos por área y origen, y los resultados esperados de los controles.

**Selección actual (v2, 200 productos reales).** `seleccion_productos.xlsx` parte de la propuesta inicial, con las correcciones que validó la tienda:
- los postres tipo gelatina, las jaleas y los postres de leche de proveedor van a lácteos, fila «Postres» (5 días); el mote con huesillos queda en platos preparados (3 días);
- las tortas de marca propia elaboradas por un proveedor usan «Productos refrigerados proveedor» (2 días);
- el pan pre horneado que se termina en la tienda sigue fuera del cálculo por fecha («Pan horneado en tienda», 4 horas de exhibición);
- corrección del equipo: el taco crunchy y la tortilla de arroz usan la fila «Tostaditas, pan rallado, tortillas y burritos» (10 días), como las tortillas de maíz, y no el respaldo de panadería;
- quedan como supuestos no confirmados la vida útil menor a 90 días del cerdo al vacío (3 días) y los 10 días de barquillos, galletas, waffles y pan de pascua.

Reglas de la selección:
- carnes, panadería y platos preparados aportan **todos** sus productos utilizables;
- los demás hasta completar 200 se reparten entre lácteos, quesos, pastelería y frutas y verduras en proporción a sus utilizables, priorizando por unidades vendidas;
- los 70 productos de la primera selección (v1, revisada con la tienda) se mantienen, y los 130 nuevos quedan marcados «Agregado sin revisión»;
- pescados y congelados no están en el archivo de la sucursal: tienen 15 productos simulados cada uno.

La v1 (70 reales y 18 simulados) queda guardada como `seleccion_productos_v1.xlsx` en la carpeta privada.

Resultado en la base local (232 productos: 200 reales, 30 simulados y 2 de control), con 0 rechazos en la carga histórica (49.564 registros) y en la puesta al día hasta el 08-12. Niveles del último cálculo (09-12-2026):

| Área | Reales | Simulados | Alto | Medio | Bajo |
|---|---|---|---|---|---|
| Lácteos | 35 | 2 (controles) | 0 | 1 | 36 |
| Quesos | 32 | — | 3 | 2 | 27 |
| Panadería | 26 | — | 7 | 8 | 11 |
| Pastelería | 30 | — | 5 | 8 | 17 |
| Platos preparados | 24 | — | 13 | 4 | 7 |
| Carnes | 15 | — | 3 | 5 | 7 |
| Pescados | — | 15 | 4 | 6 | 5 |
| Frutas y verduras | 38 | — | 13 | 10 | 15 |
| Congelados | — | 15 | 0 | 0 | 15 |
| **Total** | **200** | **32** | **48** | **44** | **140** |

Los controles siguen dando los resultados del informe en cada cálculo: `20999999` UR 45, IR 0,375, medio; `20999998` UR 10, IR 0,111, bajo.

### 5.2 Modo diario

`generar-dia` simula el día siguiente al último cierre cargado. Parte del stock por lote de la base, aplica las **alertas atendidas ese día** y deja los tres archivos del día en la misma carpeta, listos para `cargar`:

```powershell
python -m merma_etl generar-dia --carpeta C:\ruta\entrada_mixta --fecha 2026-12-01
python -m merma_etl cargar --entrada C:\ruta\entrada_mixta
```

- **Qué alertas aplica:** las atendidas ese día, según la fecha de `atendida_en` en hora de Chile (America/Santiago), no según la fecha de la alerta. Una alerta antigua atendida hoy afecta el día de hoy.
- **Cómo aplica cada acción:**
  - `retiro` baja las unidades indicadas, primero del lote de la alerta y después en orden FEFO, y las registra como merma `retiro_calendario`;
  - `rebaja` aumenta la venta del día;
  - `reubicacion` y `sin_accion` no cambian el stock.
- **Fecha:** solo acepta el día siguiente al último cierre cargado. Así no se generan días salteados ni repetidos.

**Ejemplo de la validación local** (hecho con la selección propuesta, antes de las correcciones; con la selección definitiva la simulación es otra y los números cambian). La alerta del 01-12 de un producto real de Carnes se atendió a las 10:30 con un retiro de 33 unidades:

| Fecha | Stock al cierre | Merma | Cálculo del día siguiente |
|---|---|---|---|
| 30-11 | 65 (9 del lote que vence el 03-12, 56 del que vence el 04-12) | 0 | 01-12: UR 33, IR 0,51, **alto** (genera la alerta) |
| 01-12 | 48 (un lote nuevo) | 33 (el retiro) | 02-12: UR 0, IR 0, bajo |
| 02-12 | 69 | 0 | 03-12: UR 2,4, IR 0,04, bajo |
| 03-12 | 85 | 0 | 04-12: UR 12,1, IR 0,14, bajo |

Sin el retiro, el 01-12 habría cerrado con 17 unidades del lote que vence el 04-12, además de las 48 del lote nuevo.

Los **productos de control** no se simulan: cada día se renuevan respecto del cálculo siguiente, igual que en la carga histórica, así que todos los cálculos dan los resultados del informe (`20999999` UR 45 e IR 0,375; `20999998` UR 10).

### 5.3 Carga diaria programada (RF-13) y respaldo (RNF-10)

Mientras no existan exportaciones reales de Tottus, la carga diaria **genera** el día con la simulación y lo carga. Los parámetros de la simulación (semilla y datos por producto) quedan en el esquema propio `simulacion`, separado del modelo operacional, para que el flujo no necesite la planilla privada. Cuando haya exportaciones reales, se borra con `DROP SCHEMA simulacion CASCADE` sin tocar `dw`, `app` ni `staging`.

```powershell
python -m merma_etl registrar-simulacion --carpeta C:\ruta\entrada_mixta   # una vez, después de cargar la base mixta
python -m merma_etl ponerse-al-dia                                          # genera y carga los días que falten
```

`ponerse-al-dia`:
- carga cada día entre el último cierre y **ayer** (hora de Chile), en orden. Si el flujo no corrió algún día, al siguiente se pone al día solo;
- envía notificaciones solo por el día de ayer: los días atrasados no avisan de alertas que ya pasaron;
- genera los archivos en una carpeta temporal que borra al terminar, y muestra solo conteos (sin SKU ni descripciones);
- si la base ya está al día, no hace nada.

**GitHub Actions** (`.github/workflows/`). Los `schedule` de GitHub no se activan en este repositorio, así que los flujos solo tienen `workflow_dispatch`. Los dispara **cron-job.org** con la API de GitHub, sin inputs y en hora de Chile (ver `../docs/operacion/programador_externo.md`). También se pueden ejecutar a mano con **Run workflow**.

| Flujo | Cuándo (hora de Chile) | Qué hace |
|---|---|---|
| `etl_diario.yml` | 06:23 todos los días | `ponerse-al-dia --origen programada`. A mano se puede ejecutar sin notificaciones. No sube archivos. |
| `respaldo.yml` | 07:47 todos los días, después del ETL | `pg_dump` de `staging`, `dw`, `app`, `simulacion` y `monitoreo`, cifrado con gpg, guardado 7 días como artefacto. |
| `disponibilidad.yml` | Cada 10 minutos de 09:00 a 21:50 | Consulta `GET /salud` y guarda el resultado en `monitoreo.verificacion_salud` (RNF-07). Mantiene despierto a Render en ese horario. |

Los secretos (`DATABASE_URL` con el **pooler de Supabase en modo sesión, puerto 5432**; `FIREBASE_CREDENCIALES_JSON`; `RESPALDO_CLAVE`), la recarga de Supabase y la restauración de un respaldo están en `../docs/operacion/recarga_supabase.md` y `../docs/operacion/respaldo_restauracion.md`. Las pruebas no funcionales (tiempos, carga, disponibilidad y CORS), en `../docs/operacion/pruebas_no_funcionales.md`.

---

## 6. Índice de riesgo

| Indicador | Fórmula |
|---|---|
| VPD (venta promedio diaria) | ventas de los últimos n días / n |
| DHR (días hasta retiro) | fecha de vencimiento − días de anticipación (del producto si los tiene; si no, de su categoría) − fecha actual |
| DC (días de cobertura) | stock / VPD |
| UR (unidades en riesgo) | máx(0; stock − VPD × DHR) |
| IR (índice de riesgo) | UR / stock |

Clasificación por categoría (`app.umbral_riesgo`): IR < umbral medio → **bajo**; umbral medio ≤ IR < umbral alto → **medio**; IR ≥ umbral alto → **alto**. Cada producto en riesgo alto genera una alerta en `app.alerta`.

**Convenciones adoptadas** (conviene declararlas en el informe):

- **Fecha actual = fecha de cálculo.** En la operación diaria, el ETL corre a las 06:23 con los archivos del cierre anterior, así que la fecha de cálculo es el día siguiente al último stock cargado. Se puede fijar otra con `--fecha-calculo`.
- **Ventana de la VPD.** Son los n días cerrados anteriores a la fecha de cálculo. El valor de n se configura por categoría en `app.categoria.dias_vpd` (RF-25).
- **Días con historial.** Solo cuentan los días de la ventana en que el producto tuvo inventario cargado; en esos días, uno sin registro de ventas cuenta como 0. La VPD es la venta de esos días dividida por su número, y `hechos_riesgo` guarda `dias_historial` y `estado_calculo`:
  - `completo`: los n días tienen inventario;
  - `parcial`: entre 1 y n − 1 días (por ejemplo, un producto nuevo); el índice se calcula igual con esos días;
  - `sin_historial`: ningún día. VPD, DC, UR, IR y nivel quedan vacíos (una regla `CHECK` lo exige), el producto no genera alerta y no aparece en `dw.v_riesgo`, que solo muestra filas con nivel.
- **DHR negativo.** Si ya pasó la fecha de retiro, en UR se usa DHR = 0: todo el stock queda en riesgo e IR = 1. Así IR siempre está entre 0 y 1, como exige RF-24.
- **VPD = 0.** Sin ventas, DC no está definido (se guarda vacío) y todo el stock queda en riesgo.
- **Stock = 0.** UR = 0, IR = 0 y nivel bajo.
- **Muchos productos en riesgo alto en los datos de prueba.** Varios perecibles de vida corta llegan a la fecha de cálculo con DHR 0 o 1. Es esperable con estos umbrales de prueba; con datos reales hay que calibrar los umbrales.
- **Grano del stock: por lote.** Un producto puede tener en sala varios lotes con distinto vencimiento. El inventario se guarda por producto, día y lote. Si el archivo no trae la columna `lote`, cada fecha de vencimiento distinta se trata como un lote (`V` + AAAAMMDD).
- **Reparto FEFO entre lotes.** Los lotes se ordenan por vencimiento y la venta esperada se asigna primero al que vence antes:
  - demanda hasta el retiro del lote *i* = VPD × máx(DHR*i*; 0);
  - vendible*i* = mín(stock*i*; demanda*i* − lo ya vendido de lotes anteriores);
  - UR*i* = stock*i* − vendible*i*.

  Del producto se informa UR = Σ UR*i*, IR = UR / stock total y el DHR del lote que vence primero. Con un solo lote, el resultado es idéntico a la fórmula del informe.
- **Por qué importa.** El producto de control `20999998` tiene 30 unidades que se retiran en 1 día y 60 que se retiran en 4, y vende 20 diarias. Por lote, solo hay que retirar 10 unidades (IR 0,11, bajo). Si se usara solo el vencimiento más próximo, el cálculo diría 70 unidades (IR 0,78, alto). Con los datos de prueba, el número de productos en riesgo alto baja de 16 a 7 al separar los lotes.

Los indicadores se guardan precalculados en `dw.hechos_riesgo` (una fila por producto y fecha de cálculo) y su detalle en `dw.hechos_riesgo_lote` (unidades vendibles y a retirar de cada lote), para que la API y Power BI solo consulten. La vista `dw.v_riesgo_actual` entrega el último cálculo ordenado de mayor a menor riesgo, lista para el listado priorizado de la app.

---

## 7. Modelo de datos

**`dw` (data warehouse en estrella, autocontenido).** El detalle completo, con tipos, reglas, relaciones y diagrama, está en [`docs/modelo-datos`](../docs/modelo-datos/), que también incluye el material para erwin.

| Tabla | Tipo | Grano / contenido | Llave primaria |
|---|---|---|---|
| `dim_tiempo` | Dimensión | Un día calendario (2024–2030 precargado; el ETL agrega los que falten). Cumple dos roles: fecha del hecho y fecha de vencimiento | `fecha_key` (AAAAMMDD) |
| `dim_producto` | Dimensión (SCD 1) | Un SKU, con categoría, criterio de retiro, días de anticipación propios (si los tiene), EAN y origen real o simulado | `producto_key` |
| `dim_motivo` | Dimensión | Motivo de merma | `motivo_key` |
| `hechos_inventario` | Hechos (snapshot) | Stock por producto, día y lote, con el vencimiento de cada lote | `fecha_key, producto_key, lote` |
| `hechos_ventas` | Hechos | Unidades vendidas por producto y día | `fecha_key, producto_key` |
| `hechos_merma` | Hechos (transacción) | Un registro de merma (folio) | `merma_key` (+ `folio` único) |
| `hechos_riesgo` | Hechos (snapshot) | Indicadores del índice por producto y fecha de cálculo | `fecha_key, producto_key` |
| `hechos_riesgo_lote` | Hechos (snapshot) | Unidades vendibles y a retirar de cada lote (FEFO) | `fecha_key, producto_key, lote` |

**Integración entre hechos.** Los hechos tienen granos distintos, así que no se deben unir directamente: unir ventas con inventario por lote repetiría cada venta tantas veces como lotes haya. La vista `dw.v_producto_dia` agrega cada hecho por separado al grano producto × día y recién después los une (*drill-across*). Las pruebas verifican que sus totales coinciden con los de cada tabla de hechos. Sobre ella se calcula `dw.v_tasa_merma_mensual` (RF-23): merma / (ventas + merma) por producto y mes.

Las reglas del modelo se verifican con pruebas automáticas (`tests/test_modelo_dw.py`):
- ninguna llave foránea sale del esquema `dw`;
- todas las restricciones tienen nombre estándar (`pk_`, `fk_`, `uq_`, `ck_`);
- todas las tablas y columnas tienen descripción;
- las reglas de dominio y de coherencia del índice rechazan datos inválidos (por ejemplo, un nivel que no corresponde al IR, o UR mayor que el stock).

**`app` (3FN):** `rol`, `usuario` (con `password_hash` para bcrypt), `categoria` (días de anticipación y n de la VPD), `umbral_riesgo`, `alerta`, `registro_acceso`, y la bitácora en `etl_ejecucion`, `etl_archivo` y `etl_rechazo`. Las vistas `dw.v_producto` y `dw.v_riesgo` unen el DW con esta configuración mediante `categoria_codigo`.

**Cumplimiento de alertas (RF-41).** `app.alerta` guarda `atendida_en`, que un trigger completa al pasar la alerta a atendida y conserva después. La vista `app.v_cumplimiento_alertas` entrega una fila por alerta con su área, origen, instrucción, acción, unidades y minutos de respuesta, y su `resultado`:
- `atendida`: si es automática, se atendió antes del cálculo siguiente;
- `no_atendida`: es automática y llegó el cálculo siguiente sin atenderla;
- `abierta`: todavía no hay un cálculo siguiente, o es una instrucción de la jefatura pendiente.

El usuario de Power BI tiene permiso de lectura sobre ella (`sql/opcional/rol_lectura_powerbi.sql`).

**`staging`:** una tabla por tipo de archivo, todo como texto, con ejecución, archivo y número de fila. Guarda solo la última ejecución.

**`simulacion`:** parámetros de la base mixta (`parametro`, una sola fila con la semilla y el período; `producto`, uno por producto simulado). Lo usa solo la carga diaria mientras no haya exportaciones reales; `reiniciar-dw` lo conserva y se puede borrar sin afectar los demás esquemas.

**`monitoreo`:** verificaciones de disponibilidad de la API (`verificacion_salud`: hora, código HTTP, milisegundos y si estuvo operativa) y la vista `v_disponibilidad_diaria`. Las escribe el flujo `disponibilidad.yml`; `reiniciar-dw` las conserva y el respaldo las incluye.

---

## 8. Próximos pasos

- **Recarga de Supabase y activación de los flujos:** preparada en `../docs/operacion/recarga_supabase.md`; se ejecuta cuando el equipo lo decida.
- **Programador externo:** renovar el token de cron-job.org antes del 31-01-2027 y cambiar la versión de la API de GitHub antes del 10-03-2028 (ver `../docs/operacion/programador_externo.md`). El cambio de horario lo maneja cron-job.org.
- **Origen de los archivos en la nube:** definir dónde deja la sucursal los archivos (por ejemplo, un *bucket* de Supabase Storage), y que el ETL los descargue antes de procesarlos.
- **Tasa histórica de merma (RF-23):** se puede construir como vista sobre `hechos_merma` y `hechos_ventas`.
- **API FastAPI:** JWT y bcrypt sobre `app.usuario`; endpoints de listado (`dw.v_riesgo_actual`), detalle, alertas y umbrales.
