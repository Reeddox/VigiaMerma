# Restauración de un respaldo (RNF-10)

- Fecha: 09-12-2026 03:02 (hora de Chile)
- Origen: artefacto (`respaldo-<id de la ejecución>`) de la ejecución #1 del flujo **Respaldo** de GitHub Actions (`.github/workflows/respaldo.yml`), tomado de la base de Supabase por el pooler en modo sesión, después de la recarga con la base mixta. La hora del nombre del archivo (05:55) es UTC: 02:55 en Chile.
- Respaldo: `vigiamerma_20261209_0555.dump.gpg` (0.4 MB)
- Destino: `localhost:5432/vigiamerma_restaurada`, base nueva en PostgreSQL 17 local
- Herramienta: `herramientas/restaurar_respaldo.py` (procedimiento en `docs/operacion/respaldo_restauracion.md`). La clave se leyó desde un archivo fuera del repositorio y no se mostró.

| Etapa | Segundos |
|---|---|
| Descifrar (gpg, AES-256) | 0.2 |
| Crear la base | 0.3 |
| `pg_restore` | 0.6 |
| Contar filas | 0.1 |
| **Total** | **1.1** |

Tablas restauradas: 25, filas: 62.838.
Conteos iguales a los del respaldo: sí.
Cumple el RNF-10 (menos de 24 horas y conteos iguales): sí.

## Conteos por tabla

| Tabla | `conteos.txt` (Supabase) | Base restaurada |
|---|---|---|
| `app.alerta` | 411 | 411 |
| `app.categoria` | 9 | 9 |
| `app.etl_archivo` | 299 | 299 |
| `app.etl_ejecucion` | 9 | 9 |
| `app.etl_rechazo` | 0 | 0 |
| `app.registro_acceso` | 77 | 77 |
| `app.rol` | 3 | 3 |
| `app.umbral_riesgo` | 9 | 9 |
| `app.usuario` | 4 | 4 |
| `app.usuario_area` | 2 | 2 |
| `dw.dim_motivo` | 7 | 7 |
| `dw.dim_producto` | 232 | 232 |
| `dw.dim_tiempo` | 2557 | 2557 |
| `dw.hechos_inventario` | 29619 | 29619 |
| `dw.hechos_merma` | 4046 | 4046 |
| `dw.hechos_riesgo` | 2088 | 2088 |
| `dw.hechos_riesgo_lote` | 2695 | 2695 |
| `dw.hechos_ventas` | 19995 | 19995 |
| `simulacion.parametro` | 1 | 1 |
| `simulacion.producto` | 230 | 230 |
| `staging.calendario_retiro` | 0 | 0 |
| `staging.merma` | 42 | 42 |
| `staging.productos` | 0 | 0 |
| `staging.stock` | 304 | 304 |
| `staging.ventas` | 199 | 199 |

## Verificación funcional de la base restaurada

Además de los conteos, se consultó la base restaurada:

- Último cálculo del índice: 09-12-2026, con 48 productos en riesgo alto, 44 en medio y 140 en bajo (los mismos de la recarga de Supabase).
- Productos de control: `20999999` con UR 45, IR 0,375 y nivel medio; `20999998` con UR 10, IR 0,1111 y nivel bajo (resultados del informe).
- Último cierre de inventario: 08-12-2026.
- Los 4 usuarios conservan su clave cifrada con bcrypt, y el esquema `simulacion` conserva sus parámetros (semilla 2026, período 01-09 al 30-11), así que la carga diaria podría seguir desde esta base.

**Conclusión:** el respaldo diario cifrado se restauró completo en 1,1 segundos, muy por debajo del máximo de 24 horas del RNF-10.
