# Especificación de la app móvil VigiaMerma (Flutter, Android)

App para el **personal de sala** de la sucursal. Consume la API ya desplegada (`https://vigiamerma-api.onrender.com`). No se conecta a la base de datos directamente.

## Requerimientos que cubre (del informe)

| ID | La app debe… |
|---|---|
| RF-01, RNF-01 | Pedir usuario y contraseña, y no mostrar ningún dato sin sesión. Si la API responde 401, volver al inicio de sesión. |
| RF-29 | Mostrar el **listado de productos ordenado de mayor a menor IR**, con su nivel y los días hasta el retiro. |
| RF-02 | Permitir **buscar** un producto por SKU o nombre. |
| RF-03, RF-04, RF-27, RF-34 | Mostrar el **detalle** del producto: stock, vencimiento, días de vida útil, fecha de retiro, VPD, DHR, DC, UR, IR y nivel, y **cada lote** con las unidades vendibles y a retirar. |
| RF-05 | Mostrar el **historial** de stock, ventas y merma por día de un producto. |
| RF-36 | Mostrar las **alertas** de riesgo alto y permitir marcarlas como revisadas o atendidas. |
| Copia local | Guardar el **último listado** y mostrarlo sin conexión, indicando de cuándo es. |
| RNF-04 | Ser comprensible: un usuario nuevo debe consultar un producto y el listado sin ayuda, en menos de 2 minutos. |
| RNF-06 | Las consultas habituales deben responder en menos de 3 segundos. Excepción: la primera solicitud, si el servidor de Render estaba dormido. |

## Pantallas

1. **Inicio de sesión.**
   - Usuario, contraseña (con botón para mostrarla) y botón *Ingresar*.
   - Si la espera supera unos 6 segundos, mostrar el aviso: *"El servidor se está activando; la primera vez puede tardar hasta un minuto"*.
   - Mostrar el error de la API (por ejemplo, *"Usuario o contraseña incorrectos"*).
2. **Listado priorizado** (pantalla principal).
   - **Encabezado:** fecha de cálculo y hora de actualización.
   - **Filtros:** *chips* alto, medio y bajo con su conteo, filtro de categoría y buscador por SKU o nombre que no distinga tildes ni mayúsculas.
   - **Cada fila:**
     - nombre y SKU;
     - nivel con color (alto rojo, medio ámbar, bajo verde);
     - texto de retiro: *"Retirar hoy"*, *"Retirar mañana"*, *"Retiro en N días"* o *"Retiro atrasado N días"*;
     - unidades en riesgo;
     - cantidad de lotes;
     - IR en porcentaje.
   - **Actualizar:** deslizar hacia abajo para recargar.
   - **Sin conexión:** si no hay conexión, mostrar la copia local con el aviso *"Sin conexión. Mostrando el listado guardado el dd-mm-aaaa hh:mm"*.
3. **Detalle de producto.**
   - Nivel e IR destacados.
   - Una frase que explique el riesgo:
     - si UR > 0: *"Si no se actúa, X de Y unidades llegarán a la fecha de retiro sin venderse"*;
     - si no: *"Con la venta actual, el stock alcanza a venderse antes del retiro"*.
   - Tarjetas con los indicadores y una explicación corta de cada uno.
   - **Tabla de lotes:** lote, vencimiento, retiro, stock, vendibles y **a retirar** (resaltado si es mayor que 0).
   - Merma de los últimos 30 días, en unidades y en $.
   - Botón *Ver historial*.
4. **Historial.** Gráfico simple de barras de ventas y merma por día (dibujado con `CustomPaint`, sin librerías de gráficos) y lista de días con stock, ventas y merma.
5. **Alertas.**
   - Lista de alertas del último cálculo con su estado.
   - Botones *Revisada* y *Atendida*.
   - Al tocar una alerta, se abre el detalle del producto.
6. **Menú de usuario.** Nombre, rol y *Cerrar sesión*. Al cerrar sesión se borran el token y la copia local.

**Navegación:** barra inferior con *Riesgo* y *Alertas*.

## Decisiones técnicas

- Flutter con Material 3. Color base verde azulado (`0xFF00796B`). Sin marcas ni logos de Tottus.
- **Dependencias mínimas:**
  - `http`;
  - `shared_preferences`, para la copia local;
  - `flutter_secure_storage`, para el token.

  No agregar otras sin una buena razón: gestores de estado, gráficos o `intl` no hacen falta.
- **Estado:** `ChangeNotifier` y `ListenableBuilder` del propio Flutter. Una clase `Sesion` con el usuario y el token.
- **Dirección de la API:** se lee de `String.fromEnvironment('API_URL', defaultValue: 'https://vigiamerma-api.onrender.com')`.
- **Tiempo de espera:** 75 segundos, porque Render duerme el servicio gratuito.
- **Respuestas de la API:** se decodifican con `utf8.decode(response.bodyBytes)`, porque la API no declara el *charset* y si no las tildes salen mal.
- **Errores:** separar *sin conexión* (timeout o error de red), *no autorizado* (401) y *error del servidor* (4xx/5xx con el `detail` de la respuesta).
- **Formato chileno:** fechas `dd-mm-aaaa`, coma decimal y punto de miles. Los productos `KG` muestran 1 decimal y `kg`; los `UN` muestran entero y `u.`.
- **Pruebas** en `test/`, usando `MockClient` de `package:http/testing.dart` para simular la API:
  - parseo de modelos;
  - cliente de la API (inicio de sesión, encabezado `Bearer`, 401 y timeout);
  - formatos;
  - widgets de inicio de sesión, listado (orden, filtros y copia local) y detalle con lotes.

## Contrato de la API

Todas las rutas, salvo `/auth/login` y `/salud`, requieren el encabezado `Authorization: Bearer <token>`. Los errores llegan como `{"detail": "mensaje"}`. La documentación interactiva está en `/docs`.

### `POST /auth/login`

Formulario `application/x-www-form-urlencoded` con `username` y `password`. Respuesta:

```json
{"access_token": "eyJ...", "token_type": "bearer", "expira_en": 28800,
 "usuario": {"usuario_id": 1, "username": "oscar", "nombre": "Oscar Acevedo", "email": null,
             "rol": "administrador", "activo": true}}
```

Con credenciales incorrectas responde 401 y `{"detail": "Usuario o contraseña incorrectos"}`.

### `GET /riesgo`

Admite `?nivel=alto&nivel=medio`, `categoria=lacteos` y `limite=200`.

```json
{"fecha_calculo": "2026-11-12", "actualizado_en": "2026-11-12T02:05:10.123456-03:00", "total": 36,
 "resumen": {"alto": 4, "medio": 10, "bajo": 22},
 "productos": [
   {"sku": "20080004", "descripcion": "Lechuga costina", "categoria": "Frutas y verduras",
    "unidad_medida": "UN", "stock": 22.0, "lotes": 1, "fecha_vencimiento": "2026-11-13",
    "dhr": 0, "ur": 22.0, "ir": 1.0, "nivel": "alto"}]}
```

`dhr` y `fecha_vencimiento` pueden venir en `null` si no hay stock. La lista ya viene ordenada de mayor a menor `ir`.

### `GET /productos?q=yogur&categoria=lacteos`

```json
[{"sku": "20999999", "descripcion": "Yogur control (caso de prueba)", "categoria": "Lácteos",
  "marca": "Control", "unidad_medida": "UN", "stock": 120.0, "nivel": "medio"}]
```

### `GET /productos/{sku}`

Responde 404 si el producto no existe.

```json
{"sku": "20999998", "descripcion": "Yogur control FEFO (caso de prueba)", "categoria": "Lácteos",
 "marca": "Control", "unidad_medida": "UN", "costo_unitario": 300, "fecha_calculo": "2026-11-12",
 "stock": 90, "fecha_vencimiento": "2026-11-16", "dias_hasta_vencimiento": 4, "dias_anticipacion": 3,
 "fecha_retiro": "2026-11-13", "dhr": 1, "vpd": 20, "dias_vpd": 7, "dc": 4.5, "ur": 10, "ir": 0.1111,
 "nivel": "bajo", "umbral_medio": 0.25, "umbral_alto": 0.5, "merma_30_dias": 0, "merma_30_dias_costo": 0,
 "lotes": [
   {"lote": "LC-A", "fecha_vencimiento": "2026-11-16", "fecha_retiro": "2026-11-13", "dhr": 1,
    "stock": 30, "unidades_vendibles": 20, "ur": 10},
   {"lote": "LC-B", "fecha_vencimiento": "2026-11-19", "fecha_retiro": "2026-11-16", "dhr": 4,
    "stock": 60, "unidades_vendibles": 60, "ur": 0}]}
```

Los indicadores (`stock`, `vpd`, `dhr`, `dc`, `ur`, `ir`, `nivel`, las fechas) pueden venir en `null` si el producto no tiene cálculo. `dc` es `null` si la VPD es 0.

### `GET /productos/{sku}/historial?desde=AAAA-MM-DD&hasta=AAAA-MM-DD`

Por defecto devuelve los últimos 30 días.

```json
{"sku": "20999998", "desde": "2026-10-13", "hasta": "2026-11-11",
 "dias": [{"fecha": "2026-10-13", "stock": 90.0, "ventas": 20.0, "merma": 0.0}]}
```

### `GET /alertas?estado=pendiente`

```json
[{"alerta_id": 7, "fecha": "2026-11-12", "sku": "20080004", "descripcion": "Lechuga costina",
  "categoria": "Frutas y verduras", "indice_riesgo": 1.0, "unidades_riesgo": 22.0, "estado": "pendiente",
  "atendida_por": null, "actualizada_en": "2026-11-12T02:05:10.5-03:00"}]
```

### `PATCH /alertas/{alerta_id}`

Cuerpo JSON `{"estado": "revisada"}` o `{"estado": "atendida"}`. Devuelve la alerta actualizada.

### `GET /salud`

Sin autenticación: `{"estado": "ok", "base_datos": "ok", "ultima_carga": "..."}`.

**Datos de prueba útiles:** el SKU `20999999` debe dar UR 45, IR 0,375 y nivel medio. El `20999998` tiene dos lotes: LC-A con 10 unidades a retirar y LC-B con 0.

## Definición de terminado (Sprint 5)

- [x] `flutter analyze` sin errores y `flutter test` en verde (al 18-11-2026: 109 pruebas). Debe seguir cumpliéndose en cada paso.
- [ ] Inicio de sesión contra la API de Render en el emulador. *Implementado y probado con la API simulada; falta verificarlo en el emulador.*
- [ ] Listado ordenado con filtros, búsqueda y copia local funcionando en modo avión. *Implementado y probado con la API simulada; falta verificarlo en el emulador en modo avión.*
- [ ] Detalle del `20999998` con sus dos lotes, y del `20999999` con UR 45. *Implementado y probado con la API simulada; falta verificarlo en el emulador.*
- [ ] Historial y alertas funcionando. *Implementado y probado con la API simulada; falta verificarlo en el emulador.*
- [ ] Capturas de cada pantalla, guardadas en `docs/evidencias/` para el informe.

## Avance

*Actualizado el 18-11-2026.*

### Hecho

| Parte | Requerimientos | Pruebas |
|---|---|---|
| Proyecto Flutter (`cl.vigiamerma`, solo Android), estructura de carpetas, permiso de Internet y respaldo automático desactivado | — | — |
| Modelos de todas las respuestas de la API y `ClienteApi`: token `Bearer`, espera de 75 s, decodificación UTF-8 y errores separados (sin conexión, 401, servidor) | RF-01, RNF-01 | `test/modelos/`, `test/servicios/cliente_api_test.dart` |
| Sesión: token, usuario y vencimiento en `flutter_secure_storage`; restauración al abrir la app; cierre automático ante un 401 | RF-01, RNF-01 | `test/estado/sesion_test.dart` |
| Inicio de sesión: usuario, contraseña con botón para mostrarla, aviso de servidor lento a los 6 s y error de la API | RF-01 | `test/pantallas/pantalla_login_test.dart` |
| Listado priorizado: encabezado con fecha y hora del cálculo, chips por nivel con conteo, filtro de categoría, buscador sin tildes, filas con nivel en color, texto de retiro, unidades en riesgo, lotes y "% en riesgo" con leyenda, y deslizar para actualizar | RF-29, RF-02 | `test/pantallas/pantalla_listado_test.dart` |
| Copia local del último listado en `shared_preferences`, mostrada sin conexión con la fecha en que se guardó, y borrada al cerrar sesión, al expirar y al abrir la app sin sesión | Copia local, RNF-01 | `test/servicios/copia_local_test.dart`, `test/pantallas/pantalla_listado_test.dart` |
| Menú de usuario en la barra superior de *Riesgo* y *Alertas* (nombre, rol y *Cerrar sesión*, que borra el token y la copia local) | RF-01, RNF-01 | `test/pantallas/pantalla_listado_test.dart`, `test/pantallas/pantalla_alertas_test.dart` |
| Formatos chilenos: fechas, números, cantidades `kg`/`u.`, porcentaje, pesos, días y texto de retiro | — | `test/utilidades/formato_test.dart` |
| Detalle de producto (se abre al tocar una fila): nivel e IR destacados, frase de riesgo, tarjetas de indicadores con su explicación, tabla de lotes con *a retirar* resaltado, merma de 30 días en unidades y $, "—" en campos nulos, mensaje para 404 y sin conexión | RF-03, RF-04, RF-27, RF-34 | `test/pantallas/pantalla_detalle_test.dart` |
| Historial: gráfico de barras de ventas y merma con `CustomPaint` (tocar un día muestra sus valores), totales y lista de días | RF-05 | `test/pantallas/pantalla_historial_test.dart`, `test/widgets/grafico_historial_test.dart` |
| Alertas: lista del último cálculo con su estado, botones *Revisada* y *Atendida* (PATCH que actualiza solo esa fila), deslizar para recargar, mensaje si no hay alertas y apertura del detalle | RF-36 | `test/pantallas/pantalla_alertas_test.dart` |
| Barra inferior con *Riesgo* y *Alertas*; las pestañas conservan su estado | — | `test/pantallas/pantalla_alertas_test.dart` |

### Pendiente

- **Verificación en el emulador** contra la API de Render, incluido el modo avión.
- **Medición de tiempos** (RNF-06) y **prueba con un usuario nuevo** (RNF-04).
- **Capturas** de cada pantalla en `docs/evidencias/`.
