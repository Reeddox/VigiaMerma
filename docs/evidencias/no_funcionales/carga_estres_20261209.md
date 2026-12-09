# Prueba de carga de la API: escenario de estrés

- Fecha: 09-12-2026 16:22 (hora de Chile)
- API: `https://vigiamerma-api.onrender.com` (Render, plan gratuito: 0,1 CPU y 512 MB) con la base en Supabase
- Carga: **20 usuarios simultáneos durante 120 s**, cada uno alternando `GET /riesgo` y `GET /alertas?estado=pendiente` sin pausa entre consultas
- Usuario: `medicion` (operativo con las 9 áreas); el servicio se despertó antes de empezar (/salud: 565 ms)

## Resultado

- Solicitudes: 713 en 124 s (**5.8 por segundo**)
- Errores: 0

| Endpoint | Solicitudes | Errores | p50 (ms) | p95 (ms) | p99 (ms) | Máx. (ms) |
|---|---|---|---|---|---|---|
| `/riesgo` | 357 | 0 | 3.613 | 4.059 | 4.305 | 4.908 |
| `/alertas?estado=pendiente` | 356 | 0 | 3.141 | 3.478 | 3.940 | 4.688 |
| **Total** | 713 | 0 | 3.383 | 3.886 | 4.288 | 4.908 |

## Evolución cada 10 segundos

| Segundos | Solicitudes | Errores | p50 (ms) | p95 (ms) |
|---|---|---|---|---|
| 0–10 | 61 | 0 | 3.559 | 4.688 |
| 10–20 | 57 | 0 | 3.399 | 3.989 |
| 20–30 | 60 | 0 | 3.317 | 3.733 |
| 30–40 | 59 | 0 | 3.439 | 3.905 |
| 40–50 | 58 | 0 | 3.297 | 3.733 |
| 50–60 | 58 | 0 | 3.531 | 4.193 |
| 60–70 | 59 | 0 | 3.366 | 3.734 |
| 70–80 | 61 | 0 | 3.278 | 3.734 |
| 80–90 | 59 | 0 | 3.270 | 3.731 |
| 90–100 | 61 | 0 | 3.382 | 3.739 |
| 100–110 | 58 | 0 | 3.373 | 3.815 |
| 110–120 | 62 | 0 | 3.319 | 3.714 |

Referencia: el RNF-06 pide máximo 3 s por consulta en uso normal; esta prueba es más exigente que el uso real de una sala (consultas continuas, sin pausa).


Comparación con el escenario realista, causa del límite y trabajo futuro: ver `carga_20261209.md`.
