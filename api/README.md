# VigiaMerma · API

Backend en FastAPI que usan la app móvil y, más adelante, otros clientes. Lee el almacén de datos que carga el ETL (`../datos`) y **no calcula nada en línea**: el índice ya viene precalculado en `dw.hechos_riesgo` (RNF-06).

| Requerimiento | Implementación |
|---|---|
| RF-01, RNF-01 | `POST /auth/login` entrega un token JWT que dura 8 horas; todas las rutas, salvo `/salud`, lo exigen |
| RNF-02 | Contraseñas con hash bcrypt (12 rondas), nunca en texto plano |
| Roles | `operativo`, `jefatura`, `administrador`; solo el administrador crea y modifica usuarios |
| Trazabilidad | Cada intento de inicio de sesión queda en `app.registro_acceso` |
| RF-29 | `GET /riesgo`: listado priorizado, de mayor a menor índice |
| RF-02 | `GET /productos?q=`: búsqueda por SKU o nombre, sin distinguir tildes |
| RF-03, RF-04, RF-27, RF-34 | `GET /productos/{sku}`: stock, vencimiento, días restantes, fecha de retiro, VPD, DHR, DC, UR, IR y nivel, más el detalle de cada lote (unidades vendibles y a retirar) |
| RF-05 | `GET /productos/{sku}/historial`: stock, ventas y merma por día |
| RF-36 | `GET /alertas` y `PATCH /alertas/{id}` (marcar como revisada o atendida) |
| RF-37 | Áreas por usuario: `areas` en el inicio de sesión, `/auth/yo` y `/usuarios`; `GET /areas`; `PUT /usuarios/{id}/areas` (jefatura y administrador); comando `asignar-areas` |
| RF-38 | El rol `operativo` recibe solo lo de sus áreas en `GET /riesgo` (y su resumen), `GET /alertas` y `GET /productos?q=`; el detalle y el historial no se filtran |
| RF-39 | `POST /alertas`: la jefatura envía una instrucción (usa `app.enviar_alerta`); `PATCH /alertas/{id}` registra la acción, las unidades y un comentario al atender |
| RF-40 | Notificaciones push con Firebase Cloud Messaging: `POST /alertas` avisa al tema del área del producto, y `POST /notificaciones` envía avisos generales (ver [Notificaciones push](#notificaciones-push-rf-40)) |

## Endpoints

| Método | Ruta | Quién | Descripción |
|---|---|---|---|
| POST | `/auth/login` | todos | Formulario `username` y `password` → `access_token` |
| GET | `/auth/yo` | con sesión | Datos del usuario actual, con sus áreas |
| GET | `/areas` | con sesión | Áreas (categorías activas): `[{"codigo", "nombre"}]` |
| GET | `/riesgo?nivel=alto&categoria=lacteos&limite=200` | con sesión | Listado priorizado con conteo por nivel, fecha de cálculo y hora de actualización. Operativo: solo sus áreas |
| GET | `/productos?q=yogur&categoria=lacteos` | con sesión | Búsqueda. Operativo: solo sus áreas |
| GET | `/productos/{sku}` | con sesión | Detalle e indicadores |
| GET | `/productos/{sku}/historial?desde=&hasta=` | con sesión | Últimos 30 días por defecto (máximo un año) |
| GET | `/alertas?estado=pendiente&area=carnes` | con sesión | Alertas del último cálculo más las instrucciones de la jefatura sin atender. Operativo: solo sus áreas |
| POST | `/alertas` | jefatura, administrador | `{"sku", "instruccion", "comentario"?, "lote"?}`: envía una instrucción (403 sin permiso, 404 producto inexistente o sin cálculo, 422 lote inexistente) |
| PATCH | `/alertas/{id}` | con sesión | `{"estado": "revisada" \| "atendida", "accion"?, "unidades"?, "comentario"?}`; `atendida` exige `accion` (422 "Indique la acción realizada"). Operativo: solo sus áreas (403) |
| POST | `/notificaciones` | jefatura, administrador | `{"area", "titulo", "mensaje"}`: aviso push al tema del área, o a todas las áreas activas con `"area": "todas"` (404 área inexistente o inactiva, 422 texto vacío o largo) |
| GET | `/usuarios` | jefatura, administrador | Listar usuarios con sus áreas |
| POST | `/usuarios` | administrador | Crear usuario |
| PATCH | `/usuarios/{id}` | administrador | Cambiar nombre, rol o clave, o desactivar |
| PUT | `/usuarios/{id}/areas` | jefatura, administrador | `{"areas": ["carnes", "lacteos"]}`: reemplaza las áreas (422 si un código no existe) |
| GET | `/salud` | público | Estado del servicio y hora de la última carga |

La documentación interactiva está en `/docs`. Para probar ahí, aprieten **Authorize** e ingresen usuario y contraseña.

Para usar la API, una solicitud lleva el encabezado `Authorization: Bearer <access_token>`. Un `401` significa que la sesión no es válida o expiró, y la app debe volver a la pantalla de inicio de sesión. Un `403` significa que el rol no tiene permiso para esa acción.

### Cambios del contrato para el equipo web (base mixta, paso 6c)

Solo se **agregan** campos: ninguno existente cambia de nombre, de tipo ni pasa a `null`. Una página que ignore los campos nuevos sigue funcionando igual, salvo por el aviso del punto 3.

**`GET /riesgo`**

1. Cada producto trae dos campos nuevos:
   - `estado_calculo`: `"completo"` o `"parcial"`. Parcial significa que la VPD se calculó con menos de n días, por ejemplo en un producto nuevo. Conviene mostrar «Historial de X días».
   - `dias_historial`: entero, los días con inventario dentro de la ventana de la VPD.
2. Los productos **sin historial** (ningún día con inventario en la ventana) no tienen índice y **no aparecen en la lista**, igual que antes.
3. `resumen` trae una clave nueva, `sin_historial`: cuántos productos quedaron sin índice, con el mismo filtro por área. Por eso **`total` es `alto + medio + bajo`, no la suma de todas las claves de `resumen`**. Si la página suma `Object.values(resumen)`, hay que cambiarla.

```json
"resumen": {"alto": 14, "medio": 19, "bajo": 55, "sin_historial": 0}
```

**`GET /productos/{sku}`**

| Campo nuevo | Tipo | Significado |
|---|---|---|
| `estado_calculo` | `"completo"`, `"parcial"`, `"sin_historial"` o `null` | `null` si el producto aún no tiene cálculo |
| `dias_historial` | entero o `null` | Días con inventario dentro de la ventana de la VPD |
| `ean` | texto o `null` | Código de barras, con sus ceros iniciales (8 a 14 dígitos) |
| `tipo_retiro` | texto o `null` | Fila de la tabla de retiro de la tienda, por ejemplo «Lácteos: Yogurt, leche cultivada» |
| `origen_dias` | `"tabla"`, `"respaldo"`, `"area"` o `null` | De dónde salen los días de anticipación: `tabla`, de la tabla de retiro de la tienda; `respaldo`, del valor de respaldo de su área (el producto no tiene una fila clara en la tabla); `area`, el producto no tiene días propios y usa el calendario de su categoría |
| `origen` | `"real"`, `"simulado"` o `null` | Si el producto es de la sucursal o de relleno en la base mixta |

- **`dias_anticipacion`** ahora es el valor vigente del producto: sus días propios si los tiene; si no, los de su categoría. Antes siempre eran los de la categoría.
- **Un producto sin historial** responde `200`, con `estado_calculo = "sin_historial"`, `dias_historial = 0`, `vpd`, `dc`, `ur`, `ir` y `nivel` en `null` y `lotes` vacío. `fecha_calculo` y `stock` sí vienen. Conviene mostrar una etiqueta gris «Sin historial» en vez del nivel.

### Cambio del contrato para el equipo web (permisos por área, paso 6e)

**`GET /productos/{sku}` y `GET /productos/{sku}/historial`** ahora aplican el mismo filtro por área que el listado, la búsqueda y las alertas (RF-38):

| Usuario | Producto de sus áreas | Producto de otra área | SKU inexistente |
|---|---|---|---|
| Operativo | `200` | **`403`** `{"detail": "El producto no es de sus áreas"}` | `404` |
| Jefatura y administrador | `200` | `200` | `404` |

- Es la misma respuesta que ya da `PATCH /alertas/{id}` con una alerta de otra área (`403`, «La alerta no es de sus áreas»).
- Antes, un operativo podía abrir el detalle de cualquier producto si conocía su SKU.
- Para la jefatura y el administrador no cambia nada. Si la página web solo la usan esos roles, no hay que modificarla; si la usa un operativo, conviene mostrar el `detail` del `403` en vez de un error genérico.
- La app ya lo hace: muestra el texto que envía la API.

## Instalación local

Requiere que la base ya tenga el esquema (`python -m merma_etl esquema` en `../datos`).

```powershell
cd api
python -m venv .venv
.venv\Scripts\Activate.ps1           # Linux/Mac: source .venv/bin/activate
pip install -r requirements.txt
copy .env.example .env               # completar DATABASE_URL y JWT_SECRETO
python -c "import secrets; print(secrets.token_urlsafe(48))"   # copiar el resultado en JWT_SECRETO

# Primer usuario administrador (la contraseña se pide por teclado)
python -m app.cli crear-usuario --username oscar --nombre "Oscar Acevedo" --rol administrador

uvicorn app.main:app --reload        # http://localhost:8000/docs
```

Con el administrador creado, los demás usuarios se crean desde `/docs` con `POST /usuarios`, o con el mismo comando cambiando `--rol`.

Las contraseñas se guardan como hash bcrypt, así que **no se pueden ver ni recuperar**, solo reemplazar:

```powershell
python -m app.cli listar-usuarios                  # usuarios, rol, último acceso y áreas
python -m app.cli cambiar-clave --username oscar   # pide la contraseña nueva por teclado
```

Las áreas de un usuario (RF-37) se asignan desde `/docs` con `PUT /usuarios/{id}/areas`, o desde la terminal. El comando reemplaza las áreas que tenía:

```powershell
python -m app.cli asignar-areas --username repositor1 --areas lacteos,quesos
python -m app.cli asignar-areas --username omnicanal --areas todas
```

Un usuario operativo sin áreas no ve productos ni alertas en la app.

Para quitar el acceso a alguien sin borrar su historial (alertas atendidas, accesos):

```powershell
python -m app.cli desactivar-usuario --username repositor1   # no puede iniciar sesión; su token deja de valer al instante
python -m app.cli activar-usuario --username repositor1      # lo vuelve a habilitar
```

- No se puede desactivar al último administrador activo.
- El teléfono del usuario desactivado sigue suscrito a las notificaciones de sus áreas hasta que abra la app: la API rechaza su token, la app cierra la sesión y se desuscribe.
- Los usuarios de demostración (por ejemplo `jefa` y `lacteos1`) se conservan con claves que define el equipo al ejecutar `cambiar-clave`; nunca se escriben en el código ni en los documentos.

## CORS (página web)

La app Android no necesita CORS; la página web de la jefatura sí, porque el navegador solo deja que una página llame a la API si su **origen** está permitido. La lista va en la variable `CORS_ORIGENES` de Render (si está vacía, la API no habilita CORS y ningún navegador puede llamarla).

**Estado al 09-12-2026: verificado.** La web publicada en `https://vigiamerma.vercel.app` está permitida (el preflight responde 200 con `Access-Control-Allow-Origin` igual a ese origen), y un origen ajeno se rechaza (HTTP 400). Evidencia: `docs/evidencias/no_funcionales/cors_20261209.md`.

**Agregar el dominio definitivo de la web:**

1. En Render: servicio **vigiamerma-api → Environment → `CORS_ORIGENES` → Edit**.
2. Escriban los orígenes separados por coma, cada uno con esquema y host exactos (y puerto si no es el habitual), **sin `/` final** y sin rutas. Por ejemplo: `https://vigiamerma-web.vercel.app,https://www.dominio-definitivo.cl`. No usen `*`.
3. **Save Changes**: Render vuelve a desplegar el servicio con la variable nueva.
4. Verifiquen desde la raíz del repo, sin credenciales (debe decir «correcto» en las dos líneas):

   ```powershell
   api\.venv\Scripts\python.exe herramientas\verificar_cors.py --origen https://<dominio-de-la-web> --informe docs\evidencias\no_funcionales\cors_AAAAMMDD.md
   ```

   El script envía el preflight que haría el navegador antes de `GET /riesgo` con token, con el origen de la web (debe aceptarse) y con un origen ajeno (debe rechazarse).

## Notificaciones push (RF-40)

La API envía notificaciones con [Firebase Cloud Messaging](https://firebase.google.com/docs/cloud-messaging) (proyecto **VigiaMerma**, plan Spark gratuito) usando `firebase-admin`. No se guardan tokens de teléfonos: la app suscribe a cada usuario **operativo** a un *tema* por cada una de sus áreas, con el nombre `area_<código>` (por ejemplo `area_lacteos`). La jefatura y el administrador no se suscriben.

| Cuándo | Tema | Título / cuerpo |
|---|---|---|
| `POST /alertas` (instrucción de la jefatura) | `area_<área del producto>` | «Nueva instrucción: Retirar» / «Yogur control · Lácteos» |
| `POST /notificaciones` | `area_<area>`, o uno por cada área activa con `"todas"` | El título y el mensaje del aviso |
| ETL, después de calcular el índice (ver `../datos`) | `area_<área>` | «Productos en riesgo alto» / «3 productos en riesgo alto en Lácteos» |

El texto no lleva datos sensibles: ni usuarios, ni comentarios, ni cantidades. Cada notificación lleva `pestana=alertas` en sus datos, y al tocarla la app abre la pestaña Alertas.

**Siempre es opcional.** Si `FIREBASE_CREDENCIALES` no está definida, no se envía nada y todo funciona igual. Si Firebase falla, el error queda en el log y la operación responde igual: `POST /alertas` crea la alerta y `POST /notificaciones` responde `200` con `"enviadas": 0`. En `POST /alertas` el envío se hace después de responder, así la app no espera a Firebase.

### `POST /notificaciones`

Para avisos generales desde la página web. Solo jefatura y administrador.

```json
{"area": "todas", "titulo": "Inventario", "mensaje": "Mañana a las 8:00 se cuenta la sala"}
```

Respuesta:

```json
{"areas": ["carnes", "congelados", "..."], "enviadas": 9, "configuradas": true}
```

`area` es el código de un área activa (la misma lista de `GET /areas`, sin distinguir mayúsculas) o `todas`. El título admite hasta 65 caracteres y el mensaje hasta 240. `configuradas: false` indica que la API no tiene `FIREBASE_CREDENCIALES`.

### Clave de la cuenta de servicio

La clave es el JSON que se descarga en la consola de Firebase, en **Configuración del proyecto → Cuentas de servicio → Generar nueva clave privada**. Es secreta: **nunca va en el repositorio**.

**En el PC:** guárdenla fuera del repositorio y pongan su ruta en `api\.env` (y en `datos\.env` para el ETL):

```
FIREBASE_CREDENCIALES=C:\Users\<usuario>\Documents\VigiaMerma_secretos\firebase.json
```

**En Render** (servicio `vigiamerma-api`):

1. **Environment → Secret Files → Add Secret File**. Nombre: `firebase.json`. Contenido: peguen el JSON completo de la clave.
2. En la misma página, **Environment Variables → Add**: `FIREBASE_CREDENCIALES` = `/etc/secrets/firebase.json`.
3. **Save Changes**. Render vuelve a desplegar la API.
4. Para probar, en `/docs` usen `POST /notificaciones` con un usuario de jefatura: la respuesta debe traer `"configuradas": true` y `"enviadas"` mayor que 0.

Si una notificación no llega, revisen los **Logs** de Render: los errores de envío aparecen como `No se pudo enviar la notificación`.

## Despliegue en Render

El archivo `render.yaml`, en la raíz del repositorio, define el servicio.

1. En [render.com](https://render.com) inicien sesión con GitHub y den acceso al repositorio **VigiaMerma**.
2. **New → Blueprint** → elijan el repositorio. Render detecta `render.yaml`.
3. Cuando pida `DATABASE_URL`, peguen la misma cadena del `.env` (Session pooler con `?sslmode=require`). `JWT_SECRETO` se genera solo.
4. Al terminar, la API queda en `https://vigiamerma-api.onrender.com` (o un nombre parecido). Prueben `/salud` y `/docs`.

Cada *push* a `main` vuelve a desplegar la API automáticamente.

**Plan gratuito:** el servicio se duerme tras 15 minutos sin tráfico y la primera solicitud puede tardar cerca de un minuto en despertarlo. El monitor de disponibilidad (`.github/workflows/disponibilidad.yml`) consulta `/salud` cada 10 minutos de 09:00 a 22:00, así que en horario de atención el servicio se mantiene despierto (ver `../docs/operacion/pruebas_no_funcionales.md`). Para la operación real conviene el plan pagado más básico, que está considerado en los costos del informe.

## Pruebas

Usan una base PostgreSQL local cuyo nombre contenga `test`: la crean desde cero con el ETL de `../datos` y datos de prueba. **Nunca** apunten `TEST_DATABASE_URL` a Supabase.

```bash
pip install -r requirements-dev.txt
TEST_DATABASE_URL=postgresql://postgres:postgres@localhost:5432/merma_test python -m pytest
```

Las pruebas nunca llaman a Firebase: `FIREBASE_CREDENCIALES` queda vacía y el envío se reemplaza por uno simulado.

Son 74 pruebas: inicio de sesión, tokens alterados o expirados, contraseñas bcrypt, accesos sin sesión, permisos por rol, listado ordenado y filtros, detalle del producto de control (UR 45, IR 0,375) y del control con dos lotes (FEFO), búsqueda, historial sin duplicar ventas, alertas, áreas por usuario, filtrado por área, alertas de la jefatura con registro de la acción, notificaciones push (tema por área, sin credenciales, error de envío y `POST /notificaciones`) y tiempo de respuesta.
