# Estado de implementación

Este documento separa la **arquitectura propuesta** de lo que está **implementado y desplegado**, con la evidencia de cada parte. Actualícenlo al cierre de cada Sprint.

Última actualización: 12-11-2026.

## Componentes

| Componente (arquitectura propuesta) | Implementado | Desplegado | Evidencia | Pendiente |
|---|---|---|---|---|
| Fuentes: archivos CSV/Excel de stock, ventas, merma, productos y calendario | Con **datos de prueba** que imitan la estructura esperada | — | `datos/merma_etl/generador.py`; 17 errores inyectados a propósito | Obtener exportaciones reales de la sucursal |
| ETL Python + pandas: extracción, validación, estandarización, bitácora, carga incremental | ✅ | Ejecución manual contra Supabase | `datos/merma_etl/`; pruebas en `datos/tests/` | Ejecución programada a las 06:00 en Render |
| Área de carga (`staging`) | ✅ | ✅ Supabase | `datos/sql/05_staging.sql` | — |
| Almacén de datos (`dw`): constelación de hechos, inventario por lote | ✅ | ✅ Supabase (São Paulo) | `datos/sql/03_dw.sql`; `docs/modelo-datos/` | Cargar datos reales |
| Índice de riesgo (VPD, DHR, DC, UR, IR, reparto FEFO por lote, niveles) | ✅ | ✅ (lo calcula el ETL) | `datos/merma_etl/indice.py`; productos de control `20999999` y `20999998` | Validar umbrales y cálculo manual con Perecibles |
| Esquema `app`: usuarios, roles, categorías, umbrales, alertas, bitácora, accesos | ✅ | ✅ Supabase | `datos/sql/02_app.sql`, `04`, `08` | — |
| API FastAPI con JWT y bcrypt | ✅ | ✅ Render: `https://vigiamerma-api.onrender.com` | `api/`; documentación en `/docs` | Plan pagado de Render para las pruebas con usuarios (el gratuito se duerme) |
| Aplicación móvil Flutter (Android) | ⏳ | — | — | Sprint 5 (atrasado): inicio de sesión, listado, detalle y copia local |
| Alertas en la aplicación | Lado servidor ✅ | API ✅ | `GET /alertas`; tabla `app.alerta` | Mostrarlas en la app (Sprint 6) |
| Reportes Power BI R1 a R4 | ⏳ | — | Vistas listas: `dw.v_producto_dia`, `dw.v_riesgo`, `dw.v_tasa_merma_mensual` | Sprints 6 y 7; verificar licencias |
| Respaldo y recuperación (RNF-10) | — | Depende del plan de Supabase | — | Verificar el respaldo del plan y probar una restauración |

## Evidencia por Sprint

| Sprint | Incremento comprometido | Entregado | Evidencia | Validación pendiente |
|---|---|---|---|---|
| 1 · 27/08–09/09 | Requerimientos, arquitectura y plan de línea base | ✅ Informe EVA1 | Tablas 3, 4 y 18 del informe | **Medición de la línea base** (sin valores aún) |
| 2 · 10/09–23/09 | Base en la nube, esquemas, modelo dimensional y calendarios | ✅ | Supabase en línea; `docs/modelo-datos/`; pruebas `test_modelo_dw.py` | Calendario de retiro **real**; revisión del profesor guía |
| 3 · 24/09–07/10 | ETL con validación, bitácora y medición de calidad | ✅ con datos de prueba | `test_integracion.py`: rechaza exactamente los 17 errores inyectados, staging = fuente, totales cuadran (RNF-03) | Ejecutar con datos reales; revisión de la Jefa de Departamento |
| 4 · 08/10–21/10 | Indicadores e índice validados contra cálculo manual | ✅ automatizado | Productos de control; `test_indice.py`; FEFO por lote; tasa de merma (RF-23) | **Planilla de cálculo manual** revisada por la Jefa de Departamento |
| 5 · 22/10–04/11 | API con autenticación y app con listado y detalle | 🟡 API sí, app no | API desplegada; 45 pruebas de la API | App Flutter; prueba con usuarios operativos |
| 6 · 05/11–18/11 | Alertas en la app y reportes R1 y R3 | ⏳ | Alertas listas en la API | — |

La matriz [`trazabilidad/matriz_trazabilidad.md`](trazabilidad/matriz_trazabilidad.md) muestra, para cada requerimiento, las pruebas que lo verifican y su resultado. Se regenera con `python herramientas/trazabilidad.py`.

## Qué falta para "demostrar resultados" (retroalimentación del avance)

1. **Línea base** con datos reales de la sucursal: merma, stock, rotación y calidad de datos.
2. **Datos reales en el ETL:** aunque sea una muestra de algunas semanas, para mostrar el ETL funcionando sobre la fuente real.
3. **Validación del índice y de los umbrales** con los responsables de Perecibles: comparar la planilla manual con el sistema y dejar un acta firmada.
4. **Actas de revisión** de cada Sprint, con quién validó y en qué fecha.
