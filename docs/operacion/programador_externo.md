# Programador externo: cron-job.org (RF-13, RNF-07, RNF-10)

## Por qué

Los `schedule` de GitHub Actions **nunca se activaron en este repositorio**. Por eso los flujos de `.github/workflows/` no tienen `cron`. Solo tienen `workflow_dispatch`, y los dispara **cron-job.org** llamando a la API de GitHub.

Cada llamado es igual a pulsar **Run workflow** sin cambiar nada:

- **Sin inputs:** cada flujo hace su trabajo diario normal.
- **Inputs opcionales:** los pocos que existen tienen un valor por defecto que da ese comportamiento.

## Jobs configurados

Zona horaria de los tres jobs: **America/Santiago**. cron-job.org aplica el cambio de horario de abril y de septiembre, así que no hay que tocar nada en esas fechas.

| Job | Flujo | Horario (hora de Chile) | Expresión | Endpoint (POST) |
|---|---|---|---|---|
| ETL diario | `etl_diario.yml` | Todos los días a las 06:23 | `23 6 * * *` | `https://api.github.com/repos/Reeddox/VigiaMerma/actions/workflows/etl_diario.yml/dispatches` |
| Respaldo | `respaldo.yml` | Todos los días a las 07:47 | `47 7 * * *` | `https://api.github.com/repos/Reeddox/VigiaMerma/actions/workflows/respaldo.yml/dispatches` |
| Disponibilidad | `disponibilidad.yml` | Cada 10 minutos de 09:00 a 21:50 | `*/10 9-21 * * *` | `https://api.github.com/repos/Reeddox/VigiaMerma/actions/workflows/disponibilidad.yml/dispatches` |

El respaldo corre después del ETL para dos cosas:

- que nunca coincidan, porque Supabase limita las conexiones;
- que el respaldo incluya la carga del día.

Cada flujo tiene además un `concurrency`: si un llamado llega mientras corre el anterior, espera en vez de cruzarse.

## Qué hace cada flujo cuando se dispara sin inputs

### `etl_diario.yml`

- Ejecuta `python -m merma_etl ponerse-al-dia --origen programada`.
- **Días que carga:** todos los pendientes, desde el último cierre hasta **ayer en hora de Chile** (`ZONA_HORARIA=America/Santiago`). Ayer se calcula al ejecutarse, no a partir del horario del job.
- **Notificaciones:** envía las de la carga de ayer.
- **Input opcional `notificar`:** vale `true` por defecto. Solo un `false` explícito, desde **Run workflow**, carga sin notificaciones.

### `respaldo.yml`

- No tiene inputs.
- Hace el `pg_dump` cifrado y lo guarda 7 días como artefacto.

### `disponibilidad.yml`

- Consulta `GET /salud` y guarda el resultado en `monitoreo.verificacion_salud`.
- El primer paso descarta lo que llegue fuera de 09:00 a 21:59 de Chile.
- **Input opcional `fuera_de_horario`:** vale `false` por defecto. Sirve solo para probar a mano fuera de horario.
- **Horario de verificación:** de 09:00 a 21:50, es decir, 78 verificaciones por día, las mismas que espera el informe de disponibilidad. La de las 21:50 cuenta aunque el flujo parta unos minutos tarde, siempre que se haga antes de las 22:00.

## Llamado HTTP

```
POST https://api.github.com/repos/Reeddox/VigiaMerma/actions/workflows/<archivo>/dispatches
Accept: application/vnd.github+json
Authorization: Bearer <token>
X-GitHub-Api-Version: 2022-11-28
Content-Type: application/json

{"ref":"main"}
```

- **Respuesta correcta:** `204 No Content`.
- **`<archivo>`:** el nombre del flujo, por ejemplo `etl_diario.yml`.
- **Sin inputs:** el body lleva solo la rama.

**Versión de la API.** `X-GitHub-Api-Version: 2022-11-28` tiene **fecha de término el 10-03-2028**. Antes de esa fecha hay que pasar los tres jobs a una versión vigente y comprobar que el llamado siga respondiendo 204.

## Token

- **Tipo:** token *fine-grained* de GitHub.
- **Alcance:** limitado al repositorio `Reeddox/VigiaMerma`.
- **Permisos:** solo **Actions: Read and write** (Metadata: Read se agrega solo).
- **Vence el 31-01-2027.** Antes de esa fecha:
  1. En GitHub, **Settings → Developer settings → Personal access tokens → Fine-grained tokens**, regeneren el token o creen uno nuevo con el mismo alcance y permisos.
  2. Actualicen el encabezado `Authorization` en **los tres jobs** de cron-job.org.
  3. Prueben uno con **Test run** (debe responder 204) y revoquen el token anterior.
- **Dónde vive:** el token solo está en la configuración de cron-job.org y en la carpeta de secretos del equipo. **Nunca va en el repositorio, en la documentación ni en un chat.**

## Cómo se ven las corridas

En la pestaña **Actions** del repositorio, cada corrida aparece como **workflow_dispatch**, con la leyenda **«Manually run by Reeddox»**, porque el token es de esa cuenta. No hay corridas de tipo `schedule`.

## Historial en cron-job.org

En **Console → Cronjobs**, abran el job y su **History** (historial de ejecuciones). Para cada llamado muestra:

- la hora;
- el código HTTP (debe ser 204);
- la duración;
- la respuesta.

Conviene activar en cada job el aviso por correo cuando una ejecución falla.

**Qué significan los errores:**

| Código | Causa |
|---|---|
| 401 | Token vencido o revocado |
| 403 | El token no tiene permiso de Actions |
| 404 | Nombre del flujo, repositorio o permisos mal configurados |
| 422 | Se mandó un input que el flujo no tiene, o la rama no existe |

## Si falla

1. Revisen el historial del job en cron-job.org y el código HTTP, según la tabla anterior.
2. **Ejecuten el flujo a mano:** **Actions → (ETL diario, Respaldo o Disponibilidad) → Run workflow**, rama `main`, sin cambiar los inputs.
   - El ETL se pone al día solo: carga todos los días pendientes hasta ayer.
   - Si se ejecuta tarde, igual notifica solo la carga de ayer.
3. Si el problema era el token, renuévenlo como se indica arriba.
4. **Si falló el monitor de disponibilidad:** no hay que recuperar nada. Las horas sin verificación aparecen como huecos en el informe y no cuentan como caídas.
