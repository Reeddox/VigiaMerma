# Prueba de carga de la API: escenario realista

- Fecha: 09-12-2026 16:39 (hora de Chile)
- API: `https://vigiamerma-api.onrender.com` (Render, plan gratuito: 0,1 CPU y 512 MB) con la base en Supabase
- Carga: **20 usuarios simultáneos durante 120 s**, cada uno alternando `GET /riesgo` y `GET /alertas?estado=pendiente`; escenario realista: pausa aleatoria de 5 a 15 s entre acciones
- Usuario: `medicion` (operativo con las 9 áreas); el servicio se despertó antes de empezar (/salud: 598 ms)

## Resultado

- Solicitudes: 216 en 120 s (**1.8 por segundo**)
- Errores: 0
- Contra el RNF-06 (p95 ≤ 3 s y sin errores): **cumple** (p95 1.335 ms)

| Endpoint | Solicitudes | Errores | p50 (ms) | p95 (ms) | p99 (ms) | Máx. (ms) |
|---|---|---|---|---|---|---|
| `/riesgo` | 109 | 0 | 1.255 | 1.467 | 1.716 | 2.003 |
| `/alertas?estado=pendiente` | 107 | 0 | 666 | 762 | 972 | 1.075 |
| **Total** | 216 | 0 | 1.178 | 1.335 | 1.521 | 2.003 |

## Evolución cada 10 segundos

| Segundos | Solicitudes | Errores | p50 (ms) | p95 (ms) |
|---|---|---|---|---|
| 0–10 | 10 | 0 | 1.237 | 1.425 |
| 10–20 | 20 | 0 | 813 | 1.446 |
| 20–30 | 17 | 0 | 1.241 | 1.786 |
| 30–40 | 20 | 0 | 679 | 1.410 |
| 40–50 | 19 | 0 | 1.244 | 1.314 |
| 50–60 | 19 | 0 | 675 | 1.262 |
| 60–70 | 18 | 0 | 1.252 | 1.276 |
| 70–80 | 19 | 0 | 672 | 1.321 |
| 80–90 | 17 | 0 | 1.240 | 1.288 |
| 90–100 | 19 | 0 | 695 | 1.246 |
| 100–110 | 18 | 0 | 1.233 | 1.320 |
| 110–120 | 20 | 0 | 979 | 1.262 |
