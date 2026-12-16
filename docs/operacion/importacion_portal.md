# Importación de Excel desde el portal web: configuración, prueba y limpieza

Este documento es para quien administra el sistema. El contrato para el portal está en `docs/importacion/contrato_portal.md`.

## Arquitectura

```
Portal web (Vercel) ──POST /importaciones (Excel)──→ API FastAPI (Render)
                                                       │ 1. guarda <id>/archivo.xlsx y <id>/estado.json
                                                       ▼
                                          Supabase Storage, bucket privado "importaciones"
                                                       ▲
                                                       │ 3. descarga el Excel, actualiza estado.json
                                                       │    y borra el Excel al terminar
API ──2. workflow_dispatch (id)──→ GitHub Actions: importacion.yml
                                     └─ datos/importar_desde_portal.py → mismo ETL de siempre
                                        (merma_etl.pipeline.ejecutar_etl) → PostgreSQL (Supabase)
Portal ──GET /importaciones/{id} cada 3 s──→ API ──lee estado.json──→ Storage
```

- **Quién accede a Storage:** solo la API y el flujo, con la **clave de servicio** de Supabase, que vive en Render y en los secretos de GitHub. El portal nunca la recibe.
- **Una a la vez:** el flujo usa el mismo grupo de concurrencia que el ETL diario (`etl-diario`), así que nunca corren a la vez. La API acepta una sola importación a la vez y responde 409 si hay otra en cola o procesando. Una que lleva 15 minutos sin avanzar se da por fallida.
- **Bloqueo entre solicitudes simultáneas:** mientras la API revisa si hay otra en curso, toma el bloqueo consultivo de PostgreSQL `CLAVE_BLOQUEO_IMPORTACION`, que está en `api/app/importacion.py`. Existe solo en memoria de la base, no crea tablas y se libera solo.
- **Registro de la carga:** queda en la bitácora del ETL como una ejecución `manual`, con sus archivos, rechazos y conteos. El historial de importaciones son los `estado.json` del bucket.
- **Recálculo del índice:** la importación recalcula el índice de `ultimo_cierre + 1` incluyendo lo importado. El recálculo reemplaza el del ETL diario de ese día, conserva las alertas existentes y crea y notifica solo las nuevas.
- **Productos importados al día siguiente:** el ETL diario solo simula los productos del esquema `simulacion`. Al día siguiente los importados quedan sin stock y salen del cálculo; sus alertas se conservan.

**Storage no agrega tablas propias.** Supabase guarda los buckets y los objetos en su esquema interno `storage`, que administra Supabase. Los esquemas del sistema (`staging`, `dw`, `app`, `simulacion` y `monitoreo`) y sus 26 tablas no cambian, y el respaldo diario no incluye `storage`.

## Configuración (en orden)

### 1. Crear el bucket privado en Supabase

1. En `https://supabase.com/dashboard`, abran el proyecto de VigiaMerma.
2. Menú **Storage → New bucket** (o **Create bucket**).
3. Configúrenlo así:
   - **Name:** `importaciones`, exactamente así;
   - **Public bucket:** **desactivado**, porque es privado;
   - **Restrict file upload size**, si aparece: actívenlo con **5 MB**;
   - **Allowed MIME types:** déjenlo vacío. Ahí también se guarda `estado.json`, que es `application/json`.
4. **Create**.
5. **No agreguen políticas (policies).** La clave de servicio no las necesita, y sin políticas nadie más puede leer ni escribir en el bucket.

### 2. Datos de Supabase para la API y el flujo

En **Project Settings → API** (o **API Keys**):

- **`SUPABASE_URL`:** la *Project URL*, `https://<proyecto>.supabase.co`.
- **`SUPABASE_SERVICE_KEY`:** la clave **`service_role`**, de la pestaña **Legacy API keys**, que empieza con `eyJ`.
  - Si prefieren la nueva *secret key* (`sb_secret_…`), prueben el paso 7 de la prueba de punta a punta antes de darla por buena: la API y el flujo la envían tanto en el encabezado `apikey` como en `Authorization: Bearer`.
  - La clave de servicio salta toda la seguridad de Supabase. Guárdenla solo en su carpeta de secretos, en Render y en GitHub; nunca en el repositorio ni en el portal.

### 3. Token de GitHub para que la API active el flujo

Es un token *fine-grained*, distinto del de cron-job.org, para poder revocarlo por separado.

1. En GitHub, con la cuenta Reeddox: **Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token**.
2. Configúrenlo así:
   - **Token name:** `vigiamerma-importacion-api`;
   - **Expiration:** por ejemplo, 31-01-2027. Anoten la fecha para renovarlo;
   - **Resource owner:** Reeddox;
   - **Repository access:** *Only select repositories* → `Reeddox/VigiaMerma`;
   - **Permissions → Repository permissions → Actions: Read and write**. Metadata: Read se agrega solo. Ningún otro permiso.
3. **Generate token**.
4. Cópienlo **una sola vez** a su carpeta de secretos. GitHub no lo vuelve a mostrar.

### 4. Variables en Render

En **Render → servicio `vigiamerma-api` → Environment → Add Environment Variable**:

| Variable | Valor |
|---|---|
| `SUPABASE_URL` | Project URL del paso 2 |
| `SUPABASE_SERVICE_KEY` | Clave de servicio del paso 2 |
| `GITHUB_TOKEN_IMPORTACION` | Token del paso 3 |
| `GITHUB_REPO` | `Reeddox/VigiaMerma` |
| `GITHUB_REF` | `main` |

**Save Changes**: Render vuelve a desplegar la API. Si falta alguna de las cinco variables, las rutas `/importaciones` responden 503 «Importación no configurada» y el resto de la API funciona igual.

### 5. Secretos en GitHub

En el repositorio: **Settings → Secrets and variables → Actions → New repository secret**:

| Secreto | Valor | Estado |
|---|---|---|
| `SUPABASE_URL` | Project URL del paso 2 | nuevo |
| `SUPABASE_SERVICE_KEY` | Clave de servicio del paso 2 | nuevo |
| `DATABASE_URL` | Pooler en modo sesión (puerto 5432) | ya existe (ETL diario) |
| `FIREBASE_CREDENCIALES_JSON` | Clave de Firebase | ya existe; sin ella, la importación se carga sin notificaciones push |

El flujo **Importación** (`importacion.yml`) aparece en **Actions** después del push. No se programa en cron-job.org: solo lo activa la API.

## Prueba de punta a punta

**Antes de empezar:**
- **Notificaciones push:** con `FIREBASE_CREDENCIALES_JSON` configurado, una importación que crea alertas de riesgo alto envía una notificación push al tema de su área. La reciben los teléfonos suscritos a esas áreas, incluidos los del personal real. Hagan la prueba cuando eso no moleste, o avisen antes.
- **Dónde probar:** desde el portal o desde `https://vigiamerma-api.onrender.com/docs`, con **Authorize** y un usuario de jefatura o administrador.
- **Comandos:** en PowerShell, desde la raíz del repositorio y con el `.venv` de `api\`, que tiene las dependencias de datos y api.

1. **Último cierre:** `GET /importaciones/cierre`. Anoten `ultimo_cierre`, por ejemplo `2026-12-16`.
2. **Archivos de ensayo** con ese cierre:
   ```powershell
   api\.venv\Scripts\python.exe herramientas\generar_importacion_prueba.py --cierre 2026-12-16 --prefijo ENS
   ```
   El script muestra los niveles esperados y los conteos de cada archivo. Los archivos quedan en `datos\entrada\importacion_prueba\`, que no se sube al repositorio.
3. **Rechazo total:** `POST /importaciones` con `ENS_fecha_posterior.xlsx`.
   - Debe responder 202, y al consultarla terminar en `rechazado` con «La fecha más reciente permitida es 16-12-2026 (último cierre cargado)».
   - No debe cargarse nada: no aparece una ejecución nueva en `app.etl_ejecucion`.
4. **Carga correcta:** con `ENS_correcto.xlsx` debe terminar en `terminado`.
   - Conteos (recibidas/cargadas/rechazadas/nuevas): Productos 4/4/0/4; Stock y Ventas, 28/28/0/28.
   - 2 alertas nuevas: `ENS-001` (Lácteos) y `ENS-002` (Pescados y mariscos).
   - En la app, el personal de esas áreas ve los dos productos en riesgo alto.
5. **Mismo archivo otra vez:** `ENS_correcto.xlsx` debe terminar en `ya_procesado`.
6. **Archivo con errores:** con `ENS_con_errores.xlsx` debe terminar en `terminado_con_rechazos`.
   - Rechazos: Productos, filas 6 (unidad «gr») y 7 (categoría inexistente); Stock, filas 30 (stock negativo) y 31 (vencimiento vacío).
   - Avisos: «Productos: 4 productos sin cambios», y «Stock: 28 filas ya existían…» y lo mismo para Ventas, porque son las filas del archivo correcto.
7. **Revisiones finales:**
   - **Storage:** en el bucket, cada carpeta `<id>/` tiene solo `estado.json`. El Excel se borró.
   - **Actions:** cada corrida de **Importación** aparece como `workflow_dispatch`, y su registro muestra solo conteos.
   - **Una a la vez:** subir un archivo mientras otro está en cola debe dar 409.
8. **Limpieza:** limpien los datos `ENS` como se indica más abajo.

**El día de la defensa:** generen los archivos `DEMO` con el cierre del día anterior, que es el último cargado esa mañana por el ETL diario:

```powershell
api\.venv\Scripts\python.exe herramientas\generar_importacion_prueba.py --cierre <AAAA-MM-DD de ayer> --prefijo DEMO
```

Confirmen antes con `GET /importaciones/cierre` que `ultimo_cierre` es ayer, es decir, que el ETL de las 06:23 corrió. Usen `DEMO_correcto.xlsx`, y después `DEMO_con_errores.xlsx` para mostrar los rechazos con su fila.

## Si algo falla

| Síntoma | Qué revisar |
|---|---|
| 503 «Importación no configurada» | Falta alguna de las cinco variables en Render (paso 4) |
| 503 «No se pudo iniciar la importación: El almacenamiento…» | El bucket no existe o no se llama `importaciones`, o `SUPABASE_URL` o `SUPABASE_SERVICE_KEY` están mal en Render |
| 503 «…GitHub no activó el flujo… (HTTP 401/403/404)» | El token venció, no tiene **Actions: Read and write** o no incluye el repositorio. También puede ser que `GITHUB_REPO` o `GITHUB_REF` estén mal, o que `importacion.yml` no esté en `main` |
| Queda en `en_cola` varios minutos | En **Actions**, vean si la corrida está esperando al ETL diario (mismo grupo de concurrencia) o si no se creó. A los 15 minutos sin avance se da por fallida y ya no bloquea |
| `fallido` | Abran la corrida de **Importación** en Actions; el registro muestra el paso que falló. Si faltan secretos (paso 5), el script lo dice. El flujo marca la importación como fallida y borra el Excel |
| Quedó un `archivo.xlsx` en el bucket | Pasa solo si el flujo no alcanzó a correr (por ejemplo, falló la instalación de dependencias). Bórrenlo a mano desde Storage |
| 409 sin ninguna importación en curso | Esperen 15 minutos (la importación trabada se da por fallida) o revisen el `estado.json` más reciente en el bucket |

Después de corregir la causa, el usuario vuelve a subir el archivo. Si una importación falló a la mitad, repetirla no duplica nada: lo ya cargado se informa como existente.

## Limpieza de los datos de prueba (ENS o DEMO)

**Solo documentado:** no se ejecuta sin decidirlo.
- Borra los productos de prueba y todo lo que cuelga de ellos, sin tocar productos reales: los SKU de prueba empiezan con `ENS-` o `DEMO-` y ningún producto real tiene ese formato.
- Antes, hagan un respaldo manual: **Actions → Respaldo → Run workflow**.
- Ejecútenlo en el **SQL Editor** de Supabase, cambiando `ENS-%` por `DEMO-%` si corresponde.

```sql
BEGIN;
CREATE TEMP TABLE prueba AS
  SELECT producto_key FROM dw.dim_producto WHERE sku LIKE 'ENS-%';
SELECT count(*) AS productos_de_prueba FROM prueba;           -- deben ser 4 (los de las filas rechazadas no se cargan)

DELETE FROM app.alerta            WHERE producto_key IN (SELECT producto_key FROM prueba);
DELETE FROM dw.hechos_riesgo_lote WHERE producto_key IN (SELECT producto_key FROM prueba);
DELETE FROM dw.hechos_riesgo      WHERE producto_key IN (SELECT producto_key FROM prueba);
DELETE FROM dw.hechos_inventario  WHERE producto_key IN (SELECT producto_key FROM prueba);
DELETE FROM dw.hechos_ventas      WHERE producto_key IN (SELECT producto_key FROM prueba);
DELETE FROM dw.hechos_merma       WHERE producto_key IN (SELECT producto_key FROM prueba);
DELETE FROM dw.dim_producto       WHERE producto_key IN (SELECT producto_key FROM prueba);
COMMIT;
```

- **Llaves foráneas:** estas son todas las que apuntan a `dw.dim_producto`: las cinco tablas de hechos y `app.alerta`.
- **Productos evaluados:** el índice del día ya calculado conserva el conteo de productos evaluados de esa ejecución. Al día siguiente, el ETL diario calcula sin los productos de prueba.
- **Bitácora:** las ejecuciones de la prueba quedan en `app.etl_ejecucion`, `app.etl_archivo` y `app.etl_rechazo` como historial. No hace falta borrarlas.
- **Storage:** si quieren, borren desde el panel las carpetas `<id>/` de la prueba en el bucket `importaciones`. Solo tienen `estado.json`.

Después de la limpieza, `GET /importaciones/cierre` sigue igual, porque el último cierre no depende de los productos de prueba.
