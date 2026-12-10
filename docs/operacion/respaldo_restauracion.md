# Respaldo y restauración (RNF-10)

**Requerimiento:** respaldo diario y restauración en máximo 24 horas.

## Respaldo diario

El flujo `.github/workflows/respaldo.yml` corre todos los días a las 07:47 de Chile, después del ETL diario (06:23). Lo dispara cron-job.org por `workflow_dispatch` (ver `programador_externo.md`). También se puede ejecutar a mano (**Actions → Respaldo → Run workflow**).

1. Lee la versión del servidor e instala el cliente de PostgreSQL de **esa misma versión**. Si `pg_dump` fuera más antiguo que el servidor, el respaldo fallaría.
2. Hace un `pg_dump` en formato custom de los esquemas del sistema: `staging`, `dw`, `app`, `simulacion` y `monitoreo`. No incluye los esquemas internos de Supabase, que no se pueden restaurar en una base local, ni dueños ni permisos (`--no-owner --no-privileges`).
3. Cifra el respaldo con gpg (AES-256), usando el secreto `RESPALDO_CLAVE`.
4. Escribe `conteos.txt`, con las filas de cada tabla, para verificar la restauración. Solo tiene nombres de tablas y números.
5. Sube como artefacto `respaldo-<id de la ejecución>` el archivo cifrado `vigiamerma_<AAAAMMDD_HHMM>.dump.gpg` y `conteos.txt`. El artefacto se guarda **7 días**.

La conexión va por el **pooler de Supabase en modo sesión** (secreto `DATABASE_URL`, puerto 5432). Ver [recarga_supabase.md](recarga_supabase.md#secretos-de-github-y-activación-de-los-flujos).

## Restaurar un respaldo en la base local y medir el tiempo

**Requisitos en el PC:**
- PostgreSQL 17 (trae `pg_restore`; el script lo busca en `C:\Program Files\PostgreSQL\<versión>\bin`);
- Git para Windows (trae `gpg` en `C:\Program Files\Git\usr\bin`).

1. En GitHub, abran la ejecución del flujo **Respaldo** y descarguen el artefacto `respaldo-<id de la ejecución>` (un `.zip`).
2. Descomprímanlo en una carpeta **fuera del repositorio**, por ejemplo `C:\Users\elpav\Documents\VigiaMerma_datos_reales\respaldos\`. Aunque está cifrado, el respaldo tiene los SKU reales.
3. Desde la raíz del repo:

   ```powershell
   $env:RESPALDO_CLAVE = "<la frase del secreto>"
   datos\.venv\Scripts\python.exe herramientas\restaurar_respaldo.py C:\Users\elpav\Documents\VigiaMerma_datos_reales\respaldos\vigiamerma_20261209_1000.dump.gpg --conteos C:\Users\elpav\Documents\VigiaMerma_datos_reales\respaldos\conteos.txt --destino postgresql://postgres:<clave>@localhost:5432/vigiamerma_restaurada --informe docs\evidencias\no_funcionales\restauracion_respaldo_20261209.md
   Remove-Item Env:RESPALDO_CLAVE
   ```

   Si no definen `RESPALDO_CLAVE`, el script la pide por teclado y no la muestra.

El script:
- **solo restaura en localhost**: con cualquier otra URL se detiene sin hacer nada;
- descifra el respaldo en una carpeta temporal, que borra al terminar;
- crea la base de destino. Si ya existe, se detiene, salvo que agreguen `--reemplazar`;
- ejecuta `pg_restore` y compara las filas de cada tabla con `conteos.txt`;
- muestra los segundos de cada etapa (descifrar, crear la base, `pg_restore` y verificar) y si cumple el RNF-10: menos de 24 horas y conteos iguales.

Con `--informe` deja ese resultado en Markdown. El informe solo tiene tiempos y conteos, así que se puede guardar en `docs/evidencias/no_funcionales/` como evidencia.

**Resultado del ensayo local (08-12-2026).** Respaldo cifrado de la base mixta local, con 25 tablas y 25.112 filas:

| Etapa | Segundos |
|---|---|
| Descifrar | 0,1 |
| Crear la base | 0,6 |
| `pg_restore` | 0,4 |
| Verificar | 0,1 |
| **Total** | **1,2** |

Los conteos fueron iguales a los del respaldo.

**Con un artefacto real (09-12-2026).** El respaldo de la ejecución #1 del flujo, tomado de Supabase después de la recarga, se restauró en 1,1 segundos, con las 25 tablas (62.838 filas) iguales a `conteos.txt`. La base restaurada daba los mismos resultados que producción: 48 productos en riesgo alto y los controles con UR 45 e IR 0,375. Informe: [restauracion_respaldo_20261209.md](../evidencias/no_funcionales/restauracion_respaldo_20261209.md).

## Restaurar en Supabase (si se pierde la base)

Hay que hacerlo a mano y con cuidado: reemplaza los datos de la nube.

1. Restauren primero en local, como se explica arriba, y revisen que todo esté bien.
2. Desde la base local restaurada, recarguen Supabase con el procedimiento de [recarga_supabase.md](recarga_supabase.md). Otra opción es un `pg_restore --clean --if-exists --no-owner --no-privileges` contra el pooler en modo sesión, pero solo si el equipo lo decide.
