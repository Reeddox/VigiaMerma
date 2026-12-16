# Importación de Excel: contrato entre la API y el portal web

Este documento es para quien desarrolla el portal. Describe las rutas de la API para importar un Excel con productos, stock y ventas, qué responde cada una y cómo conviene mostrarlo.

**Cómo funciona por dentro:**
1. El portal sube el archivo a la API.
2. La API lo guarda en un almacenamiento privado y activa un proceso en GitHub Actions.
3. Ese proceso lo pasa por el mismo ETL de la carga diaria y deja el resultado.
4. El portal consulta el avance cada 3 segundos hasta que termina.

El portal nunca habla con el almacenamiento ni con GitHub: solo con la API.

## Acceso

- **API:** `https://vigiamerma-api.onrender.com`.
- **Roles:** solo **jefatura** y **administrador**. Un usuario operativo recibe `403`.
- **Token:** cada solicitud lleva el token de `POST /auth/login` (formulario `username` y `password`):
  ```
  Authorization: Bearer <access_token>
  ```
  Sin token o con un token vencido, la respuesta es `401`.
- **CORS:** el origen `https://vigiamerma.vercel.app` ya está permitido, con los métodos `GET` y `POST` y los encabezados `Authorization` y `Content-Type`.
- **Primera solicitud lenta:** la API está en el plan gratuito de Render. Fuera de horario, la primera solicitud puede tardar cerca de un minuto en responder.

## Rutas

### `GET /importaciones/cierre`

Devuelve el último cierre cargado y la fecha del índice que se recalcula. Una importación acepta fechas de Stock y Ventas **hasta el último cierre**, inclusive.

```json
{ "ultimo_cierre": "2026-12-16", "fecha_calculo": "2026-12-17" }
```

### `GET /importaciones/plantilla`

- **Qué devuelve:** la plantilla en blanco, `plantilla_importacion_vigiamerma.xlsx`, con tipo `application/vnd.openxmlformats-officedocument.spreadsheetml.sheet`.
- **Hojas:** Instrucciones, Productos, Stock y Ventas.
- **Sin filas de datos:** el ejemplo está en la hoja Instrucciones, porque una fila de ejemplo en las otras hojas se importaría.

| Hoja | Columnas (fila 1) |
|---|---|
| Productos | SKU, Descripción, Categoría (lista), Unidad (UN o KG, lista), Costo unitario, Marca |
| Stock | Fecha, SKU, Lote, Stock, Fecha vencimiento |
| Ventas | Fecha, SKU, Unidades |

**La plantilla requiere el token.**
- Como cualquier ruta de importaciones, `GET /importaciones/plantilla` exige el encabezado `Authorization: Bearer <token>` de un usuario de jefatura o administrador.
- **Un enlace simple no sirve.** Un `<a href="…/importaciones/plantilla">` o un `window.open` no envían ese encabezado, así que la API responde `401`.
- El portal debe descargarla con `fetch` y el encabezado, recibir el archivo como `blob` y ofrecerlo para guardar:

```js
const r = await fetch(`${API}/importaciones/plantilla`, {
  headers: { Authorization: `Bearer ${token}` },
});
if (!r.ok) throw new Error((await r.json()).detail);   // 401, 403 o 503, con su mensaje
const url = URL.createObjectURL(await r.blob());
const a = Object.assign(document.createElement("a"), {
  href: url, download: "plantilla_importacion_vigiamerma.xlsx",
});
a.click();
URL.revokeObjectURL(url);
```

### `POST /importaciones`

- **Formato:** `multipart/form-data`, con el campo **`archivo`**.
- **Archivo aceptado:** solo `.xlsx`, de hasta **5 MB**. La API revisa la extensión y que el contenido sea un `.xlsx` (un ZIP).

Respuesta `202 Accepted`:
```json
{ "id": "20261217-110312-ab12", "estado": "en_cola" }
```

Después, el portal consulta `GET /importaciones/{id}`.

**Una importación a la vez:**
- Si hay otra en cola o procesando, la respuesta es `409`.
- Una que lleva más de 15 minutos sin avanzar se da por fallida y ya no bloquea.

### `GET /importaciones/{id}`

Devuelve el estado y, al terminar, el resultado. Ejemplo de una importación terminada con rechazos:

```json
{
  "id": "20261217-110312-ab12",
  "estado": "terminado_con_rechazos",
  "etapa": "terminado",
  "usuario": "jefa",
  "archivo": "carga_diciembre.xlsx",
  "creado_en": "2026-12-17T11:03:12-03:00",
  "actualizado_en": "2026-12-17T11:04:40-03:00",
  "mensaje": "Importación terminada con rechazos: 60 filas cargadas y 4 rechazadas. Revisa los rechazos, corrígelos en el Excel y vuelve a subir solo esas filas. Se recalculó el índice del 17-12-2026. Se generaron 2 alertas nuevas de riesgo alto.",
  "avisos": [
    "Ventas: 7 filas ya existían para esa fecha y no se modificaron (el inventario y las ventas de un día no se sobrescriben)."
  ],
  "ejecucion_id": 21,
  "ultimo_cierre": "2026-12-16",
  "fecha_calculo": "2026-12-17",
  "hojas": {
    "productos": { "recibidas": 6, "cargadas": 4, "rechazadas": 2, "nuevas": 4 },
    "stock":     { "recibidas": 30, "cargadas": 28, "rechazadas": 2, "nuevas": 28 },
    "ventas":    { "recibidas": 28, "cargadas": 28, "rechazadas": 0, "nuevas": 21 }
  },
  "rechazos": [
    { "hoja": "Productos", "fila": 6, "motivo": "unidad_medida: unidad de medida desconocida: 'gr'" },
    { "hoja": "Productos", "fila": 7, "motivo": "categoría desconocida: jugueteria" },
    { "hoja": "Stock", "fila": 30, "motivo": "stock negativo" },
    { "hoja": "Stock", "fila": 31, "motivo": "fecha_vencimiento vacía con stock mayor a 0" }
  ],
  "rechazos_total": 4,
  "alertas": [
    { "sku": "DEMO-001", "descripcion": "Producto de prueba DEMO 1", "area": "Lácteos",
      "indice_riesgo": 0.58, "unidades_riesgo": 58.0 },
    { "sku": "DEMO-002", "descripcion": "Producto de prueba DEMO 2", "area": "Pescados y mariscos",
      "indice_riesgo": 0.58, "unidades_riesgo": 58.0 }
  ]
}
```

**Campos que pueden faltar mientras está en curso, o si se rechazó antes de cargar:** `ejecucion_id`, `ultimo_cierre`, `fecha_calculo`, `hojas`, `rechazos`, `rechazos_total` y `alertas`. El portal debe tolerar que no vengan.

**Detalle de algunos campos:**

- **`hojas`:** trae solo las hojas que se cargaron.
- **`fila` de cada rechazo:** es la **fila del Excel**, contando el encabezado como fila 1. Puede venir `null` si el error afecta a toda la hoja.
- **`rechazos`:** trae hasta 500; `rechazos_total` dice cuántos hubo.
- **`alertas`:** son las alertas de riesgo alto **creadas por esta importación**, ordenadas por índice. Las que ya existían no se repiten.
- **`indice_riesgo`:** va de 0 a 1; se puede mostrar como porcentaje.

### `GET /importaciones?limite=20`

Historial resumido, de la más reciente a la más antigua. `limite` va de 1 a 100.

```json
[
  {
    "id": "20261217-110312-ab12", "estado": "terminado", "etapa": "terminado",
    "usuario": "jefa", "archivo": "carga_diciembre.xlsx",
    "creado_en": "2026-12-17T11:03:12-03:00", "actualizado_en": "2026-12-17T11:04:40-03:00",
    "mensaje": "Importación terminada: …", "ejecucion_id": 21, "fecha_calculo": "2026-12-17",
    "totales": { "recibidas": 60, "cargadas": 60, "rechazadas": 0, "nuevas": 60 },
    "alertas": 2
  }
]
```

- **`totales`:** suma de las hojas. Vale `null` si no se cargó nada.
- **`alertas`:** cantidad de alertas creadas.

## Qué significa cada conteo

| Conteo | Significado |
|---|---|
| `recibidas` | Filas con datos que se leyeron de la hoja. No cuenta las filas vacías. |
| `cargadas` | Filas válidas: pasaron la validación y quedaron en el sistema, sean nuevas o ya existentes. |
| `rechazadas` | Filas con errores. Están en `rechazos`, con su fila y motivo, y no entraron. |
| `nuevas` | Filas que de verdad se insertaron o cambiaron. |

Siempre se cumple que `recibidas = cargadas + rechazadas`.

**Cuando `nuevas` es menor que `cargadas`:**
- **Stock y Ventas:** la diferencia son filas que ya existían para ese producto, día (y lote, en Stock). No se modifican, porque el inventario y las ventas de un día no se sobrescriben. Llega el aviso «N filas ya existían para esa fecha y no se modificaron (…)».
- **Productos:** la diferencia son productos que ya existían con los mismos datos. Llega el aviso «N productos sin cambios». Si un producto existía con datos distintos, se actualiza y cuenta como nuevo.

## Estados y etapas

**`estado`:**

| Estado | Final | Texto sugerido |
|---|---|---|
| `en_cola` | no | En cola: empezará en unos segundos |
| `procesando` | no | Procesando (ver la etapa) |
| `terminado` | sí | ✅ Importación terminada |
| `terminado_con_rechazos` | sí | ⚠️ Terminada con filas rechazadas |
| `rechazado` | sí | ❌ Archivo rechazado: no se cargó nada |
| `ya_procesado` | sí | ℹ️ Este archivo ya se había importado: no había nada nuevo |
| `fallido` | sí | ❌ La importación falló |

**`etapa`:**

| Etapa | Texto sugerido |
|---|---|
| `recibido` | Archivo recibido |
| `preparando` | Leyendo las hojas del archivo |
| `revisando_archivo` | Revisando columnas y fechas |
| `procesando` | Cargando los datos y recalculando el índice |
| `terminado` | Listo |

**Qué mostrar en cada caso:**
- **`mensaje`:** siempre trae un texto breve para el usuario; conviene mostrarlo tal cual.
- **`avisos`:** son informativos, no errores. Por ejemplo, «Los productos con stock anterior al DD-MM-AAAA no entran en el cálculo de hoy».

**Motivos de `rechazado`.** En todos estos casos **no se carga nada**:
- «El archivo no trae datos.»
- «La hoja Stock no tiene la columna 'Fecha'. Usa la plantilla oficial.» Nombra la hoja y la columna que falta.
- «La fecha más reciente permitida es DD-MM-AAAA (último cierre cargado).»
- «El archivo no se pudo leer como Excel (.xlsx). Usa la plantilla oficial.»
- «No se encontró el archivo subido. Vuelve a subirlo.»

## Errores de la API

Todos vienen como `{"detail": "<mensaje>"}`. El mensaje se puede mostrar tal cual.

| Código | Cuándo | `detail` |
|---|---|---|
| 400 | El archivo no termina en `.xlsx` | Solo se aceptan archivos Excel .xlsx |
| 400 | El contenido no es un `.xlsx` | El archivo no es un Excel .xlsx válido |
| 401 | Sin token o token vencido | Sesión no válida o expirada. Inicie sesión nuevamente. |
| 403 | Usuario operativo | Su rol no tiene permiso para esta acción |
| 404 | El id no existe | No existe la importación |
| 409 | Hay otra importación en cola o procesando | Hay una importación en curso; espera a que termine |
| 413 | Más de 5 MB | El archivo supera el máximo de 5 MB |
| 422 | Falta el campo `archivo`, o `limite` está fuera de 1 a 100 | (detalle de validación de FastAPI) |
| 503 | La importación no está configurada en el servidor | Importación no configurada |
| 503 | No se pudo guardar el archivo o activar el proceso | No se pudo iniciar la importación: … Intenta de nuevo en unos minutos. |

**El 409 es normal:** basta con mostrar el mensaje y, si se quiere, la importación en curso del historial. No se debe reintentar en bucle. Existe porque GitHub deja una sola ejecución esperando; una tercera podría cancelar la que espera, que puede ser la carga diaria.

## Consulta del avance

1. Tras el `202`, consultar `GET /importaciones/{id}` **cada 3 segundos**.
2. Detener la consulta cuando `estado` sea final: `terminado`, `terminado_con_rechazos`, `rechazado`, `ya_procesado` o `fallido`.
3. Una importación normal tarda de 1 a 3 minutos; los primeros 20 a 40 segundos son el arranque del proceso. Si la API responde con un error de red, seguir consultando.
4. Si el usuario sale de la página, al volver puede retomar la consulta desde el historial con el `id`.

## Secciones sugeridas de la página

1. **Último cierre cargado:**
   - mostrar la fecha de `GET /importaciones/cierre`, por ejemplo «Último cierre cargado: 16-12-2026»;
   - explicar que se aceptan fechas hasta ese día.
2. **Descargar plantilla:** botón que descarga `GET /importaciones/plantilla` con `fetch` y el encabezado `Authorization`, como en el ejemplo de esa ruta. No con un enlace simple, porque respondería `401`.
3. **Subir archivo:**
   - selector limitado a `.xlsx`;
   - revisar el tamaño (5 MB) antes de enviar;
   - botón «Importar», desactivado mientras haya una importación en curso.
4. **Avance por etapas:** pasos Recibido → Preparando → Revisando archivo → Procesando → Listo, con la etapa actual destacada y el `mensaje`.
5. **Resultado:**
   - el estado con su texto, el `mensaje` y los `avisos`;
   - una tabla de conteos por hoja (recibidas, cargadas, nuevas, rechazadas);
   - una tabla de **rechazos** (hoja, fila, motivo), para corregir el Excel;
   - una tabla de **alertas generadas** (SKU, descripción, área, índice en %, unidades en riesgo).
6. **Historial:** tabla de `GET /importaciones` con fecha, usuario, archivo, estado y totales. Al hacer clic en una fila se abre su resultado con `GET /importaciones/{id}`.
