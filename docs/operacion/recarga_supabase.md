# Recarga de Supabase con la base mixta

Este procedimiento deja la base de Supabase con la base mixta: productos y calendario de retiro reales, con movimientos simulados desde el 01-09-2026 hasta ayer. Después activa la carga diaria y el respaldo en GitHub Actions.

**Ejecútenlo solo cuando el equipo lo decida.** La recarga borra el DW, las alertas (incluidas las atendidas y las instrucciones de la jefatura) y la bitácora del ETL. Se conservan los usuarios, las áreas asignadas, las categorías y los umbrales.

## Antes de empezar

- Python de `datos\.venv` con las dependencias instaladas.
- PostgreSQL 17 instalado en el PC (trae `pg_dump`). El script lo busca en `C:\Program Files\PostgreSQL\<versión>\bin` y verifica que no sea más antiguo que el servidor.
- `seleccion_productos.xlsx` en la carpeta privada `VigiaMerma_datos_reales`, fuera del repositorio.
- **URL del pooler de Supabase en modo sesión.** En el panel de Supabase: **Connect → Session pooler**, puerto **5432**. Agreguen `?sslmode=require` al final:
  ```
  postgresql://postgres.<REF>:<CLAVE>@aws-<N>-<REGION>.pooler.supabase.com:5432/postgres?sslmode=require
  ```
  No usen la conexión directa (`db.<REF>.supabase.co`): es solo IPv6 y no funciona desde los runners de GitHub ni desde muchas redes. Tampoco usen el pooler en modo transacción (puerto 6543): `pg_dump` y el ETL necesitan una sesión completa.
- Nadie usando la app durante la recarga (unos minutos).

## Paso 0: ensayo en una base local

Primero se ejecuta todo contra una base local. Así se comprueba que funciona y queda una base de referencia para comparar los conteos.

```powershell
cd C:\Users\elpav\Proyectos\VigiaMerma
datos\.venv\Scripts\python.exe herramientas\recarga_supabase.py --destino postgresql://postgres:<clave>@localhost:5432/merma_mixta --seleccion C:\Users\elpav\Documents\VigiaMerma_datos_reales\seleccion_productos.xlsx --trabajo C:\Users\elpav\Documents\VigiaMerma_datos_reales
```

Respondan `s` en cada paso. En el último (comparar) pueden responder `o`, porque todavía no hay otra base con la cual comparar.

## Pasos de la recarga

El script `herramientas\recarga_supabase.py` muestra cada paso y pide confirmación: `s` lo ejecuta, `o` lo omite y Enter detiene todo. Si el destino no es local, antes de empezar pide escribir el host, para evitar errores.

```powershell
datos\.venv\Scripts\python.exe herramientas\recarga_supabase.py --destino "<URL del pooler en modo sesión>" --seleccion C:\Users\elpav\Documents\VigiaMerma_datos_reales\seleccion_productos.xlsx --trabajo C:\Users\elpav\Documents\VigiaMerma_datos_reales --comparar-con postgresql://postgres:<clave>@localhost:5432/merma_mixta
```

| Paso | Qué hace |
|---|---|
| 1. Respaldo previo | `pg_dump` de `staging`, `dw`, `app`, `simulacion` y `monitoreo` en `VigiaMerma_datos_reales\respaldos\antes_recarga_<fecha>.dump`. Si algo sale mal, se restaura con `herramientas\restaurar_respaldo.py` (ver [respaldo_restauracion.md](respaldo_restauracion.md)). |
| 2. Esquema | `python -m merma_etl esquema`: aplica los scripts 01 a 13, incluidos `10_base_mixta.sql`, `11_simulacion.sql`, `12_monitoreo.sql` y `13_comentarios_app.sql`. Son idempotentes. |
| 3. Reiniciar el DW | `reiniciar-dw --confirmar`: borra el DW, las alertas y la bitácora. Conserva usuarios, áreas y umbrales. |
| 4. Generar la base mixta | `generar-mixto` con `seleccion_productos.xlsx`. Los archivos quedan en `VigiaMerma_datos_reales\entrada_recarga_<fecha>`. |
| 5. Cargar | `cargar --sin-notificaciones`: carga histórica del 01-09 al 30-11. |
| 6. Registrar la simulación | `registrar-simulacion`: guarda la semilla y los parámetros de cada producto en el esquema `simulacion`. Los usa la carga diaria. |
| 7. Ponerse al día | `ponerse-al-dia --sin-notificaciones`: genera y carga desde el 01-12 hasta ayer. |
| 8. Comparar | Compara los conteos del DW, las alertas y la simulación con la base local de referencia. |

En ninguna carga se envían notificaciones push, porque el script deja `FIREBASE_CREDENCIALES` vacía.

**Resultado esperado del paso 8:** «Conteos iguales». La simulación es determinista, así que dos bases recargadas el mismo día quedan iguales. Si se recargan en días distintos, la que se recargó después tiene más días: repitan el ensayo local el mismo día.

Después de la recarga, revisen en la app que los productos de control sigan dando lo del informe: `20999999` con UR 45 e IR 0,375, y `20999998` con UR 10 (caso FEFO).

## Secretos de GitHub y activación de los flujos

En el repositorio: **Settings → Secrets and variables → Actions → New repository secret**.

| Secreto | Valor | Lo usa |
|---|---|---|
| `DATABASE_URL` | URL del **pooler de Supabase en modo sesión (puerto 5432)**, con `?sslmode=require`. **No** la conexión directa: no funciona desde los runners de GitHub | ETL diario, respaldo (`pg_dump` también va por el pooler en modo sesión) y disponibilidad |
| `FIREBASE_CREDENCIALES_JSON` | El **contenido** completo del archivo JSON de la cuenta de servicio de Firebase (no su ruta) | ETL diario (notificaciones push) |
| `RESPALDO_CLAVE` | Una frase larga para cifrar los respaldos. **Guárdenla también fuera de GitHub**: sin ella, un respaldo no se puede restaurar | Respaldo |

Para activar los flujos:

1. Pestaña **Actions**. Si GitHub lo pide, acepten activar los workflows.
2. Abran **ETL diario → Run workflow**, sin marcar «Enviar notificaciones push», para una primera ejecución manual. El log debe decir «La base ya está al día» o mostrar el día cargado.
3. Abran **Respaldo → Run workflow**. Al terminar, el artefacto `respaldo-<id de la ejecución>` aparece en la página de esa ejecución.

Desde ese momento:
- el ETL corre todos los días a las 09:23 UTC (06:23 en Chile en horario de verano);
- el respaldo corre a las 10:47 UTC, después del ETL, para que nunca coincidan (Supabase limita las conexiones) y para que incluya la carga del día.

Los minutos 23 y 47 son a propósito: GitHub atrasa u omite más las ejecuciones programadas a la hora en punto, que es cuando más flujos se programan.

**Cambio de horario en abril.** Cuando Chile vuelve a UTC-4, las 09:23 UTC pasan a ser las 05:23. Para mantener la carga a las 06:23:
- en `.github/workflows/etl_diario.yml`, cambien el cron a `"23 10 * * *"`;
- en `respaldo.yml`, cámbienlo a `"47 11 * * *"`.

En septiembre se vuelve a `"23 9 * * *"` y `"47 10 * * *"`.
