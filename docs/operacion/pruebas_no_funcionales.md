# Pruebas no funcionales (RNF-06, RNF-07 y RNF-09)

Los resultados se guardan como evidencia en `docs/evidencias/no_funcionales/`. Todos los comandos van desde la raíz del repositorio.

## Usuario de medición

Las mediciones inician sesión con el usuario `medicion`: operativo con las 9 áreas, para que el listado traiga todos los productos.
- Su clave es aleatoria y está solo en `C:\Users\elpav\Documents\VigiaMerma_secretos\medicion.txt`. Los scripts la leen de ese archivo, o de la variable `MEDICION_CLAVE`, y nunca la muestran.
- Si hay que cambiarla: `api\.venv\Scripts\python.exe -m app.cli cambiar-clave --username medicion`, y actualicen el archivo.
- No es un usuario de la sucursal. Cuando termine la etapa de pruebas, desactívenlo con `api\.venv\Scripts\python.exe -m app.cli desactivar-usuario --username medicion`.

## Tiempos de respuesta (RNF-06)

```powershell
api\.venv\Scripts\python.exe herramientas\medir_tiempos.py --informe docs\evidencias\no_funcionales\tiempos_respuesta_AAAAMMDD.md
```

- Hace 50 llamadas seguidas a cada endpoint principal y 5 inicios de sesión. Reporta mínimo, p50, p95 y máximo. Junto al informe deja un `.csv` con los datos crudos.
- **Criterio:** el p95 de cada consulta es de 3 s o menos, sin errores.
- **Primera llamada:** se informa aparte. Si tarda más de 5 s, el informe la marca como arranque en frío: Render (plan gratuito) estaba dormido.
- **Medir un arranque en frío de verdad:** el servicio tiene que llevar 15 minutos sin tráfico. Ejecútenlo fuera del horario del monitor (antes de las 09:00 o después de las 22:00), sin que nadie haya usado la app ni la web en esos minutos.

## Pruebas de carga

```powershell
# Escenario realista: pausa aleatoria de 5 a 15 s entre acciones (se compara contra los 3 s)
api\.venv\Scripts\python.exe herramientas\prueba_carga.py --pausa-min 5 --pausa-max 15 --informe docs\evidencias\no_funcionales\carga_realista_AAAAMMDD.md
# Escenario de estrés: sin pausa (capacidad máxima)
api\.venv\Scripts\python.exe herramientas\prueba_carga.py --informe docs\evidencias\no_funcionales\carga_estres_AAAAMMDD.md
```

- Simulan 20 usuarios simultáneos durante 2 minutos, alternando `GET /riesgo` y `GET /alertas`. El de estrés consulta **sin pausa**, mucho más que el uso real, y sirve para conocer la capacidad máxima.
- La comparación de los dos escenarios y la causa del límite están en `docs/evidencias/no_funcionales/carga_20261209.md`.
- Reporta las solicitudes por segundo, p50, p95 y p99, los errores y la evolución cada 10 segundos.
- Se puede ajustar con `--usuarios` y `--segundos`.
- Ejecútenla fuera del horario de uso real.

## Disponibilidad (RNF-07)

El flujo `.github/workflows/disponibilidad.yml` consulta `GET /salud` y guarda cada resultado en `monitoreo.verificacion_salud` (hora, código HTTP, milisegundos).
- `/salud` responde HTTP 200 solo si la API y la base de datos funcionan.
- Lo dispara **cron-job.org** cada 10 minutos de 09:00 a 21:50 de Chile (`*/10 9-21 * * *`, zona America/Santiago), por `workflow_dispatch`, porque los `schedule` de GitHub no se activan en este repositorio (ver `programador_externo.md`). El cambio de horario de abril y septiembre lo maneja cron-job.org.
- El flujo descarta lo que llegue fuera de 09:00 a 21:59 de Chile.
- **Horario de verificación:** de 09:00 a 21:50, es decir, **78 verificaciones esperadas por día**.
- Cada verificación se cuenta en su turno aunque el flujo parta unos segundos o minutos tarde. La de las 21:50 cuenta si se hizo antes de las 22:00.

**Activación:**
1. El esquema 12 ya está aplicado en Supabase (09-12-2026), con permiso de lectura para `powerbi_lectura`. En una base nueva: `python -m merma_etl esquema`, desde `datos\`.
2. El secreto `DATABASE_URL` (pooler en modo sesión, puerto 5432) ya existe para el ETL y el respaldo.
3. **Actions → Disponibilidad → Run workflow**, una vez, para comprobarlo. Fuera de horario, marquen «Consultar aunque sea fuera de 09:00 a 22:00»; el informe no cuenta esa verificación (cuenta solo las de 09:00 a 21:59).

**Informe:**

```powershell
cd datos
python -m merma_etl disponibilidad --desde 2026-12-10 --hasta 2026-12-23 --informe ..\docs\evidencias\no_funcionales\disponibilidad_20261210_20261223.md
```

- **El porcentaje se calcula solo sobre las verificaciones que se hicieron.** Puede faltar alguna si cron-job.org no llama o si GitHub tarda en ejecutar el flujo. Esos **huecos** (más de 20 minutos sin verificación dentro del horario) se informan aparte, con su hora y duración: no son caídas de la API.
- **Caídas:** son las verificaciones con un código distinto de 200 o sin respuesta (60 s de espera). Se listan con su hora.
- Si un día no aparece ninguna verificación, revisen el historial del job en cron-job.org y, en **Actions**, que el flujo esté activo.

**Efecto en Render:**
- El plan gratuito duerme el servicio tras 15 minutos sin tráfico. Las consultas cada 10 minutos lo mantienen despierto entre las 09:00 y las 22:00 (la última es a las 21:50), así que el personal de sala no espera el arranque en frío.
- Excepciones: la primera consulta del día, a las 09:00, y cuando una ejecución se atrasa más de 15 minutos.
- Esto se debe considerar al leer los tiempos: la disponibilidad medida corresponde a un servicio que se mantiene despierto.
- Mantenerlo despierto 13 horas al día usa unas 400 de las 750 horas mensuales gratuitas de Render.

## CORS de la página web

```powershell
api\.venv\Scripts\python.exe herramientas\verificar_cors.py --origen https://<dominio-de-la-web> --informe docs\evidencias\no_funcionales\cors_AAAAMMDD.md
```

- **Hecha el 09-12-2026** con la web publicada en `https://vigiamerma.vercel.app`: el origen de la web se acepta y uno ajeno se rechaza (`docs/evidencias/no_funcionales/cors_20261209.md`). Hay que repetirla si cambia el dominio; cómo agregarlo en Render está en `api/README.md`, sección CORS.
- **Cumple** si el origen de la web se acepta y uno ajeno se rechaza.

## Compatibilidad (RNF-09)

Lista de verificación en `docs/evidencias/no_funcionales/compatibilidad.md`: el Redmi 15, el emulador Pixel 8 y los navegadores de la web. Se completa a mano con el APK de release 1.0.0.
