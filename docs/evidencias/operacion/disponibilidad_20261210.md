# Disponibilidad de la API en horario de atención (RNF-07)

- Período: 10-12-2026 a 10-12-2026
- Horario de verificación: 09:00 a 21:50 (hora de Chile), cada 10 minutos: 78 verificaciones esperadas por día. Una verificación atrasada cuenta si se hizo antes de las 22:00
- Monitor: flujo `disponibilidad.yml` de GitHub Actions, disparado por cron-job.org, `GET /salud` (responde HTTP 200 solo si la API y la base de datos funcionan)
- Criterio: operativo en al menos el 95 % de las verificaciones hechas

**Generado el 10-12-2026 a las 19:09 (hora de Chile), con el día todavía en curso.** El 10-12 cubre las verificaciones de 09:00 a la hora de la consulta. Para el día completo (78 verificaciones), se vuelve a ejecutar después de las 22:00 con el mismo comando:
`python -m merma_etl disponibilidad --desde 2026-12-10 --informe ..\docs\evidencias\operacion\disponibilidad_20261210.md`.

**Activación del monitor (09-12-2026).**
- **Corrida de prueba:** el flujo `disponibilidad.yml` se ejecutó por primera vez a mano el 09-12-2026 a las 17:42:17, con HTTP 200 en 23,8 s (ejecución de GitHub Actions 48400682368). Sirvió para comprobar que guardaba en `monitoreo.verificacion_salud`.
- **Primer día del período:** el 10-12-2026 es el primer día completo con el monitor programado (cron-job.org cada 10 minutos desde las 09:00).
- **Fuera del informe:** el 09-12 no se incluye en el porcentaje ni en los huecos. La corrida de activación queda en el CSV `verificacion_salud_20261210.csv`.

**Resultado: 61 de 61 verificaciones operativas (100,00 %) → cumple el RNF-07.**

| Fecha | Verificaciones (de 78 esperadas) | Operativas | % | Huecos del monitor | Minutos sin monitor |
|---|---|---|---|---|---|
| 10-12-2026 | 61 | 61 | 100,00 | 0 | 0 |

## Verificaciones no operativas

Ninguna.

## Huecos del monitor

Tramos de más de 20 minutos sin verificación dentro del horario. No cuentan como caídas: son momentos en que el programador externo (cron-job.org) no disparó el flujo, o el flujo no se ejecutó o no pudo guardar el resultado. No entran en el porcentaje.

Ninguno.
