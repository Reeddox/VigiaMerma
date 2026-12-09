# Tiempos de respuesta de la API (RNF-06)

- Fecha: 09-12-2026 16:15 (hora de Chile)
- API: `https://vigiamerma-api.onrender.com` (Render, plan gratuito) con la base en Supabase
- Cliente: un PC en Chile, conexión doméstica; llamadas seguidas con conexión reutilizada (keep-alive)
- Usuario: `medicion` (operativo con las 9 áreas, para que el listado tenga todos los productos)
- Llamadas por endpoint: 50 (inicio de sesión: 5)
- Criterio: p95 de las respuestas correctas ≤ 3.000 ms y sin errores

## Primera llamada

`GET /salud`: **613 ms** (HTTP 200). El servicio ya estaba despierto (menos de 5.000 ms), así que esta medición no incluye un arranque en frío.

## Llamadas con el servicio despierto

| Consulta | Endpoint | Llamadas | Errores | Mín. (ms) | p50 (ms) | p95 (ms) | Máx. (ms) | Cumple |
|---|---|---|---|---|---|---|---|---|
| Inicio de sesión | `/auth/login` | 5 | 0 | 2.408 | 2.537 | 2.667 | 2.689 | sí |
| Estado del servicio | `/salud` | 50 | 0 | 493 | 514 | 525 | 573 | sí |
| Listado de riesgo | `/riesgo` | 50 | 0 | 1.097 | 1.213 | 1.378 | 1.861 | sí |
| Listado solo riesgo alto | `/riesgo?nivel=alto` | 50 | 0 | 1.079 | 1.086 | 1.100 | 1.122 | sí |
| Búsqueda de productos | `/productos?q=yogur` | 50 | 0 | 609 | 625 | 725 | 850 | sí |
| Detalle de producto | `/productos/20999999` | 50 | 0 | 1.073 | 1.086 | 1.104 | 1.676 | sí |
| Historial de producto | `/productos/20999999/historial` | 50 | 0 | 983 | 1.010 | 1.161 | 1.288 | sí |
| Alertas pendientes | `/alertas?estado=pendiente` | 50 | 0 | 609 | 626 | 686 | 755 | sí |
| Áreas | `/areas` | 50 | 0 | 611 | 620 | 649 | 739 | sí |

**Resultado:** todas las consultas cumplen el RNF-06 (máximo 3 segundos) con el servicio despierto.
