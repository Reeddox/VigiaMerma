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
| RF-40 | Recibir **notificaciones push** de las alertas de sus áreas (solo el rol operativo) y abrir la pestaña *Alertas* al tocarlas. |
| Copia local | Guardar el **último listado** y mostrarlo sin conexión, indicando de cuándo es. |
| RNF-04 | Ser comprensible: un usuario nuevo debe consultar un producto y el listado sin ayuda, en menos de 2 minutos. |
| RNF-06 | Las consultas habituales deben responder en menos de 3 segundos. Excepción: la primera solicitud, si el servidor de Render estaba dormido. |

## Pantallas

1. **Inicio de sesión.**
   - Usuario, contraseña (con botón para mostrarla) y botón *Ingresar*.
   - Si la espera supera unos 6 segundos, mostrar el aviso: *"El servidor se está activando; la primera vez puede tardar hasta un minuto"*.
   - Mostrar el error de la API (por ejemplo, *"Usuario o contraseña incorrectos"*).
**Criterios de diseño** (todas las pantallas):

- **Lenguaje simple, sin siglas.** Los indicadores se dicen en palabras:
  - VPD → *"Se venden unas 15 u. al día"*;
  - DHR → *"Quedan 5 días para retirarlo"*;
  - DC → *"El stock alcanza para 8 días"*;
  - UR → *"45 u. no alcanzarían a venderse"*.
  - El IR nunca aparece como sigla. Su porcentaje es un dato secundario (*"38 % del stock"*).
  - Las siglas y fórmulas solo están en el plegable *¿Cómo se calcula?* del detalle.
- **Colores.**
  - Rojo, ámbar y verde se usan solo para el nivel de riesgo, y siempre con la palabra (*"Riesgo alto"*).
  - Las alertas por hacer van en el color principal de la app; las hechas, en gris con ✓.
- **Uso con una mano.** Los textos importantes tienen al menos 14 sp y los botones al menos 48 dp de alto.

2. **Listado priorizado** (pantalla principal).
   - **Barra superior:** título, ícono de información y menú de usuario.
     - El ícono de información abre la fecha y hora del cálculo, cómo se ordena la lista, los niveles y qué significa el % del stock.
   - **Filtros:**
     - buscador por SKU o nombre, que no distingue tildes ni mayúsculas;
     - en una sola fila: *chips* alto, medio y bajo con su conteo, y el filtro de área.
   - **Secciones por cuándo hay que actuar** (según los días hasta el retiro):
     - *Atrasados*, *Hoy*, *Mañana*, *Esta semana* (2 a 6 días), *Más adelante* (7 días o más) y *Sin stock*.
     - Cada título lleva el conteo. Las secciones vacías no se muestran.
     - *Sin stock* empieza plegada; se abre sola si hay una búsqueda o un filtro.
     - Dentro de cada sección van primero los productos con más unidades en riesgo.
   - **Cada tarjeta:**
     - franja del color del nivel y nombre;
     - la acción en grande, por ejemplo:
       - *"Retirar 10 u. hoy"*;
       - *"Retirar 8 u. hoy (debió ser el 11-11)"*;
       - *"45 u. no se venderían antes del retiro (13-11)"*;
       - *"Se vendería todo antes del retiro (20-11)"*;
       - *"Sin stock"*;
     - nivel con color y palabra, área y, si hay unidades en riesgo, *"38 % del stock"*.
   - **Actualizar:** deslizar hacia abajo para recargar.
   - **Sin conexión:** si no hay conexión, mostrar la copia local con el aviso *"Sin conexión. Mostrando el listado guardado el dd-mm-aaaa hh:mm"*.
3. **Detalle de producto.** El orden es el siguiente.
   1. **Encabezado:** nombre, nivel (color y palabra), área, SKU y marca.
   2. **Qué hacer:**
      - Una frase de riesgo, por ejemplo:
        - *"10 u. no se venderían antes del retiro (13-11). Retíralas ese día o rebájalas antes."*;
        - *"Hay que retirar 10 u. hoy."*;
        - *"Con la venta actual, todo se vende antes del retiro (13-11)."*
      - Los lotes como tarjetas, sin tabla con desplazamiento lateral: *"Lote L261105 · Vence 16-11 · retirar el 13-11 · 10 u. a retirar"*.
      - Los lotes con unidades a retirar van resaltados y dicen cuántas se venderían.
   3. **¿Por qué está en riesgo?** En frases:
      - el stock;
      - cuánto se vende al día;
      - cuándo vence el primer lote;
      - los días para el retiro;
      - para cuántos días alcanza el stock;
      - cuántas unidades no alcanzarían a venderse, con el % del stock como dato secundario.
   4. **Últimos 30 días:** merma en unidades y en $.
   5. **Botones:** *Ver historial* y, para la jefatura y el administrador, *Enviar alerta al área*.
   6. **¿Cómo se calcula?** (plegado): siglas, fórmulas, umbrales de nivel, fecha del cálculo y el **criterio de retiro** con su origen, por ejemplo *"Criterio de retiro: Retiro por fecha, 5 días antes del vencimiento (tabla de retiro de Tottus)"* o *"(respaldo del área)"*.
   - **Historial incompleto (RF-21):** si el cálculo es `parcial`, el encabezado muestra la nota *"Historial de X días"* y la venta diaria se explica con esos días. Si es `sin_historial`, en vez del nivel va la etiqueta gris *"Sin historial"* y la frase de riesgo dice que todavía no hay ventas suficientes para calcularlo.
4. **Historial.** Gráfico simple de barras de ventas y merma por día (dibujado con `CustomPaint`, sin librerías de gráficos) y lista de días con stock, ventas y merma.
5. **Alertas** (lista de tareas).
   - **Por hacer:** alertas pendientes y vistas.
     - Primero van las instrucciones de la jefatura, con la más reciente arriba.
     - Después, las automáticas, según los días para el retiro (las atrasadas primero).
   - **Hechas:** las atendidas, en una sección plegable al final, en gris con ✓ y con lo que se hizo.
   - **Cada alerta dice qué hacer en una frase.**
     - Si es de la jefatura, la instrucción va primero (*"Retirar el lote LC-1"*), con su comentario y quién la envió.
     - Las automáticas usan los datos actuales del listado (nivel, unidades y fecha de retiro), cruzados por SKU.
     - Si el producto no está en el listado, se muestran los datos de la alerta, sin fecha.
   - **Botón grande *Listo*:** abre el formulario de atención prellenado.
     - *Revisar*: sin acción marcada y sin unidades.
     - Instrucción de la jefatura: la acción que corresponde. Las unidades son las del lote (se lee `GET /productos/{sku}`); si no se puede, las del producto.
     - Automática: *Retiro* marcado solo si el retiro es hoy o está atrasado; si no, ninguna acción marcada, pero con las unidades.
     - Con *Sin acción*, el campo de unidades se oculta: la API no acepta unidades con esa acción.
     - Todo se puede cambiar antes de confirmar.
   - **Vista automática:** cuando un usuario operativo abre el detalle desde una alerta pendiente, esta queda como *vista*. Si falla, no se avisa. La jefatura y el administrador no la marcan.
   - Para la jefatura y el administrador, hay un filtro por área.
6. **Menú de usuario.** Nombre, rol y *Cerrar sesión*. Al cerrar sesión se borran el token y la copia local.

**Navegación:**
- Barra inferior con *Riesgo* y *Alertas*.
- *Alertas* lleva un número con las alertas por hacer, contando las de todas las áreas.
- Ese número se actualiza al abrir la app, al volver a la pestaña, después de *Listo* y al llegar una notificación.

**Notificaciones push (RF-40):**
- Al iniciar sesión, un usuario **operativo** queda suscrito al tema `area_<código>` de cada una de sus áreas (por ejemplo `area_carnes`). Se desuscribe al cerrar sesión, cuando la sesión vence o se cierra por un 401, y cuando le cambian las áreas (se detecta al abrir la app, con `GET /auth/yo`). La jefatura y el administrador no se suscriben.
- Al entrar un operativo, la app pide el permiso de notificaciones (Android 13 o superior). Si lo rechaza, la app funciona igual, sin notificaciones.
- Llegan tres tipos: instrucción de la jefatura («Nueva instrucción: Retirar» / «Yogur control · Lácteos»), riesgo alto nuevo del ETL («3 productos en riesgo alto en Lácteos») y avisos generales de la jefatura (`POST /notificaciones`).
- **Al tocar la notificación** se abre la pestaña *Alertas*, recargada. Si había un detalle abierto, se cierra. También funciona si la app estaba cerrada.
- **Con la app abierta**, Android no muestra la notificación. Por eso la app muestra un aviso abajo con el título y el texto, y un botón **Ver** que abre *Alertas*. Además recarga las alertas y el número de la barra, sin cambiar de pestaña.
- Canal de Android «Alertas», con importancia alta.

## Decisiones técnicas

- Flutter con Material 3. Color base verde azulado (`0xFF00796B`). Sin marcas ni logos de Tottus.
- **Dependencias mínimas:**
  - `http`;
  - `shared_preferences`, para la copia local;
  - `flutter_secure_storage`, para el token;
  - `firebase_core` y `firebase_messaging`, para las notificaciones push (RF-40).

  No agregar otras sin una buena razón: gestores de estado, gráficos o `intl` no hacen falta.
- **Estado:** `ChangeNotifier` y `ListenableBuilder` del propio Flutter. Una clase `Sesion` con el usuario y el token.
- **Dirección de la API:** se lee de `String.fromEnvironment('API_URL', defaultValue: 'https://vigiamerma-api.onrender.com')`.
- **Tiempo de espera:** 75 segundos, porque Render duerme el servicio gratuito.
- **Respuestas de la API:** se decodifican con `utf8.decode(response.bodyBytes)`, porque la API no declara el *charset* y si no las tildes salen mal.
- **Errores:** separar *sin conexión* (timeout o error de red), *no autorizado* (401) y *error del servidor* (4xx/5xx con el `detail` de la respuesta).
- **Formato chileno:** fechas `dd-mm-aaaa`, coma decimal y punto de miles. Los productos `KG` muestran 1 decimal y `kg`; los `UN` muestran entero y `u.`.
- **Firebase (RF-40):** se configura con `android/app/google-services.json`, que **sí se versiona**: no es una clave privada, y sin él el equipo no puede compilar. La clave privada de la cuenta de servicio la usan solo la API y el ETL, y nunca va en el repositorio. Si Firebase no inicia (por ejemplo, un teléfono sin Google Play Services), la app funciona igual. Toda la lógica de los temas está en `lib/servicios/notificaciones.dart`; `notificaciones_firebase.dart` solo conecta con Firebase. Las pruebas usan un servicio falso y nunca llaman a Firebase.
- **Pruebas** en `test/`, usando `MockClient` de `package:http/testing.dart` para simular la API:
  - parseo de modelos;
  - cliente de la API (inicio de sesión, encabezado `Bearer`, 401 y timeout);
  - formatos;
  - widgets de inicio de sesión, listado (orden, filtros y copia local) y detalle con lotes.
- **Ícono** (paso 6d): un ojo con una hoja como pupila, diseño propio del proyecto (no usa marcas de Tottus), sobre el color base de la app (#00796B).
  - Las imágenes de `assets/icono/` y el vector de la notificación (`android/app/src/main/res/drawable/ic_notificacion.xml`) salen de `herramientas/generar_icono.py`.
  - Los íconos de Android (incluidos el adaptativo y el monocromo de Android 13) se regeneran con `dart run flutter_launcher_icons`.
  - Las notificaciones push usan la silueta monocroma, declarada en el manifest (`default_notification_icon`).
- **APK de release** (versión 1.0.0, código 1):

  ```powershell
  flutter build apk --release
  ```

  - Queda en `build\app\outputs\flutter-apk\app-release.apk`.
  - Se firma con el keystore del proyecto. `android\key.properties` (ignorado por git) solo dice dónde está el archivo con el keystore y sus claves, en `VigiaMerma_secretos\`, fuera del repositorio.
  - Sin ese archivo, el APK se firma con la clave de debug: compila en cualquier PC, pero no es el oficial.
  - Para cambiar de una versión de debug a la firmada hay que **desinstalar** la app antes, porque Android no permite actualizar una app firmada con otra clave. Se pierden la sesión y el listado guardado.

## Contrato de la API

Todas las rutas, salvo `/auth/login` y `/salud`, requieren el encabezado `Authorization: Bearer <token>`. Los errores llegan como `{"detail": "mensaje"}`. La documentación interactiva está en `/docs`.

**Áreas (RF-37, RF-38).** Cada usuario tiene una o más áreas, que son las categorías de productos. El rol `operativo` solo recibe los productos y las alertas de sus áreas en `GET /riesgo`, `GET /alertas` y `GET /productos?q=`; si no tiene áreas, esas listas vienen vacías. La jefatura y el administrador ven todo. El detalle y el historial de un producto (`GET /productos/{sku}` y `/historial`) no se filtran.

### `POST /auth/login`

Formulario `application/x-www-form-urlencoded` con `username` y `password`. Respuesta:

```json
{"access_token": "eyJ...", "token_type": "bearer", "expira_en": 28800,
 "usuario": {"usuario_id": 3, "username": "repositor1", "nombre": "Repositor Uno", "email": null,
             "rol": "operativo", "activo": true,
             "areas": [{"codigo": "lacteos", "nombre": "Lácteos"}, {"codigo": "quesos", "nombre": "Quesos"}]}}
```

Con credenciales incorrectas responde 401 y `{"detail": "Usuario o contraseña incorrectos"}`.

### `GET /auth/yo`

Devuelve el mismo objeto `usuario` del inicio de sesión, con sus `areas`.

### `GET /areas`

Las áreas (categorías activas), ordenadas por nombre. Para cualquier usuario con sesión.

```json
[{"codigo": "carnes", "nombre": "Carnes"}, {"codigo": "congelados", "nombre": "Congelados"}]
```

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

Desde la base mixta (paso 6c), cada producto trae además `estado_calculo` (`completo` o `parcial`) y `dias_historial`, y `resumen` trae `sin_historial`: los productos sin historial **no** aparecen en `productos` ni en `total` (`total = alto + medio + bajo`). Si hay alguno, el listado muestra el aviso *"N productos sin historial no aparecen en la lista: todavía no tienen días de venta para calcular su riesgo."*. Si la API no trae estos campos, la app asume `completo` y 0.

Para el rol `operativo`, `productos`, `total` y `resumen` cuentan solo los productos de sus áreas. Sin áreas, `productos` viene vacío y el resumen en cero; `fecha_calculo` viene igual.

### `GET /productos?q=yogur&categoria=lacteos`

Para el rol `operativo`, solo encuentra productos de sus áreas.

```json
[{"sku": "20999999", "descripcion": "Yogur control (caso de prueba)", "categoria": "Lácteos",
  "marca": "Control", "unidad_medida": "UN", "stock": 120.0, "nivel": "medio"}]
```

### `GET /productos/{sku}`

Responde 404 si el producto no existe, y 403 («El producto no es de sus áreas») si el usuario es operativo y el producto es de otra área (también `/historial`). La app muestra ese texto.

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

También trae, todos opcionales: `estado_calculo` (`completo`, `parcial` o `sin_historial`; en este último caso `nivel` viene en `null`), `dias_historial`, `ean`, `tipo_retiro`, `origen_dias` (`tabla`, `respaldo` o `area`) y `origen` (`real` o `simulado`). `dias_anticipacion` son los días propios del producto si los tiene.

### `GET /productos/{sku}/historial?desde=AAAA-MM-DD&hasta=AAAA-MM-DD`

Por defecto devuelve los últimos 30 días.

```json
{"sku": "20999998", "desde": "2026-10-13", "hasta": "2026-11-11",
 "dias": [{"fecha": "2026-10-13", "stock": 90.0, "ventas": 20.0, "merma": 0.0}]}
```

### `GET /alertas?estado=pendiente&area=carnes`

Por defecto devuelve las alertas del último cálculo **más** las que tienen una instrucción de la jefatura y siguen sin atender, aunque sean de días anteriores. Con `solo_ultimo_calculo=false` devuelve todas. El rol `operativo` recibe solo las de sus áreas; `area` filtra por el código de un área.

```json
[{"alerta_id": 7, "fecha": "2026-11-12", "sku": "20080004", "descripcion": "Lechuga costina",
  "categoria": "Frutas y verduras", "area": "frutas_verduras", "unidad_medida": "UN",
  "indice_riesgo": 1.0, "unidades_riesgo": 22.0, "estado": "pendiente", "origen": "automatica",
  "instruccion": "retirar", "comentario": "Retirar antes de abrir", "lote": "L-1102",
  "enviada_por": "Jefa de Departamento", "enviada_en": "2026-11-12T08:15:00-03:00",
  "atendida_por": null, "accion": null, "unidades_accion": null, "comentario_atencion": null,
  "actualizada_en": "2026-11-12T08:15:00-03:00"}]
```

- `origen`: `automatica` (la crea el ETL por riesgo alto) o `jefatura` (la envió la jefatura).
- `instruccion`: `retirar`, `rebajar`, `reubicar` o `revisar`, o `null` si la jefatura no ha enviado ninguna. `comentario`, `lote`, `enviada_por` y `enviada_en` acompañan a la instrucción.
- `accion`: `retiro`, `rebaja`, `reubicacion` o `sin_accion`; con `unidades_accion` y `comentario_atencion`, solo vienen en una alerta atendida.
- `atendida_por`: quien la marcó como revisada o atendida.

### `POST /alertas` (jefatura y administrador)

Envía una alerta con una instrucción (RF-39). Si el producto ya tiene una alerta sin atender, la instrucción se agrega a esa alerta (no se duplica) y vuelve a quedar pendiente, sin `atendida_por`; si no, se crea una alerta con `origen: "jefatura"`. La instrucción nueva reemplaza a la anterior. Responde 200 con la alerta.

```json
{"sku": "20080004", "instruccion": "retirar", "comentario": "Retirar antes de abrir", "lote": "L-1102"}
```

`comentario` y `lote` son opcionales. Errores: 403 si el rol no es jefatura ni administrador; 404 si el producto no existe o no tiene cálculo de riesgo; 422 si el lote no existe para ese producto o la instrucción no es válida.

### `PATCH /alertas/{alerta_id}`

```json
{"estado": "atendida", "accion": "retiro", "unidades": 12, "comentario": "Retirado de la góndola"}
```

- `estado`: `revisada` o `atendida`.
- Para `atendida`, `accion` es obligatoria (`retiro`, `rebaja`, `reubicacion` o `sin_accion`); sin ella responde 422 con `{"detail": "Indique la acción realizada"}`. `unidades` (≥ 0) y `comentario` son opcionales; con `sin_accion`, las unidades deben ser 0.
- Con `revisada`, la acción, las unidades y el comentario de atención quedan vacíos: `{"estado": "revisada"}` basta.
- El rol `operativo` solo puede cambiar alertas de sus áreas (403). Responde 404 si la alerta no existe.

Devuelve la alerta actualizada.

Después de responder, la API envía una notificación push al tema del área del producto (RF-40).

### `POST /notificaciones` (jefatura y administrador)

Aviso general por notificación push (RF-40), pensado para la página web; la app no lo usa. `{"area": "lacteos" | "todas", "titulo", "mensaje"}`. Ver `api/README.md`.

### `GET /usuarios` (jefatura y administrador)

Lista los usuarios con sus `areas`, con el mismo formato del objeto `usuario` del inicio de sesión. Crear (`POST /usuarios`) y modificar (`PATCH /usuarios/{id}`) usuarios es solo del administrador.

### `PUT /usuarios/{usuario_id}/areas` (jefatura y administrador)

Reemplaza las áreas del usuario por las indicadas y registra quién las asignó. Una lista vacía le quita todas. Responde con el usuario actualizado; 422 si un código no existe (`{"detail": "No existe el área: flores"}`) y 404 si el usuario no existe.

```json
{"areas": ["carnes", "lacteos"]}
```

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

*Actualizado el 07-12-2026.*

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
| Áreas del usuario en el menú; *Áreas del personal* (jefatura y administrador): lista de usuarios con sus áreas y casillas con "Todas" para asignarlas (`PUT /usuarios/{id}/areas`) | RF-37 | `test/pantallas/pantalla_areas_personal_test.dart`, `test/estado/sesion_test.dart` |
| Operativo sin áreas: aviso "No tienes áreas asignadas. Pídeselas a tu jefatura." en el listado y en *Alertas*; filtro por área en *Alertas* para la jefatura y el administrador | RF-38 | `test/pantallas/pantalla_alertas_test.dart` |
| Alertas con área, origen (automática o de la jefatura, con quién y cuándo), instrucción, lote y comentario; *Atendida* abre un formulario con acción obligatoria, unidades opcionales (con coma decimal en productos por kilo) y comentario, y la alerta muestra lo que se hizo | RF-39 | `test/pantallas/pantalla_alertas_test.dart`, `test/servicios/cliente_api_test.dart` |
| *Enviar alerta al área* en el detalle (jefatura y administrador): instrucción, lote opcional de los lotes del producto y comentario; la pestaña *Alertas* se recarga al volver a ella | RF-39 | `test/pantallas/pantalla_detalle_test.dart`, `test/pantallas/pantalla_alertas_test.dart` |
| Notificaciones push con Firebase Cloud Messaging: suscripción del operativo a los temas de sus áreas (y desuscripción al cerrar sesión, al vencer la sesión o al cambiar las áreas), permiso de Android 13, apertura de *Alertas* al tocar la notificación y aviso con *Ver* cuando llega con la app abierta | RF-40 | `test/servicios/notificaciones_test.dart`, `test/estado/sesion_notificaciones_test.dart`, `test/pantallas/notificaciones_push_test.dart` |
| Rediseño para el personal de sala. Reemplaza lo anterior donde no coincide. Incluye: lenguaje sin siglas; listado por secciones según cuándo actuar y tarjetas con la acción; información del cálculo tras un ícono; detalle con *Qué hacer* (lotes como tarjetas), *¿Por qué está en riesgo?* y *¿Cómo se calcula?*; alertas como tareas (*Por hacer*/*Hechas*, botón *Listo* con el formulario prellenado, vista automática del operativo y número en la barra inferior); textos de 14 sp o más y botones de 48 dp | RF-03, RF-27, RF-29, RF-34, RF-36, RF-39 | `test/utilidades/lenguaje_test.dart`, `test/pantallas/pantalla_listado_test.dart`, `test/pantallas/pantalla_detalle_test.dart`, `test/pantallas/pantalla_alertas_test.dart` |
| Base mixta: criterio de retiro con su origen en *¿Cómo se calcula?*; nota *Historial de X días* con cálculo parcial; etiqueta gris *Sin historial* en el detalle; aviso en el listado con la cantidad de productos sin historial; compatible con la API anterior | RF-20, RF-21, RF-36 | `test/pantallas/base_mixta_test.dart` |
| Ícono propio (ojo con una hoja como pupila), ícono monocromo para las notificaciones, versión 1.0.0 y APK de release firmado con el keystore del proyecto | RNF-09 | `docs/evidencias/no_funcionales/compatibilidad.md` (lista por completar con el APK) |

### Pendiente

- **Verificación en el emulador** contra la API de Render, incluido el modo avión.
- **Notificación del ETL en un teléfono real.** El 07-12-2026 se probaron en un Redmi 15, contra la API de Render, la instrucción de la jefatura y el aviso general: con la app abierta, en segundo plano, cerrada y con la sesión cerrada (ver `docs/estado_implementacion.md`). Falta ver la de riesgo alto del ETL en operación.
- **Prueba con un usuario nuevo** (RNF-04). Los tiempos de la API (RNF-06) se midieron el 09-12-2026 (`docs/evidencias/no_funcionales/`).
- **Lista de compatibilidad** (RNF-09) con el APK de release en el Redmi 15 y el emulador.
- **Capturas** de cada pantalla en `docs/evidencias/`.
