# Estado de implementación

Este documento separa la **arquitectura propuesta** de lo que está **implementado y desplegado**, con la evidencia de cada parte. Actualícenlo al cierre de cada Sprint.

Última actualización: 03-12-2026.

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
| Aplicación móvil Flutter (Android) | ✅ Inicio de sesión, listado priorizado, búsqueda, detalle con lotes, historial, copia local, alertas y áreas | Probada en el emulador | `app/`; avance en `app/ESPECIFICACION.md`; 155 pruebas en `app/test/`, incluidas en la matriz de trazabilidad | Prueba con usuarios operativos (RNF-04) y medición de tiempos (RNF-06) |
| Alertas en la aplicación | ✅ | API ✅ · app en emulador | `GET /alertas`; tabla `app.alerta`; `app/lib/pantallas/pantalla_alertas.dart` | Notificaciones en el teléfono (ver abajo) |
| Alertas por área (RF-37 a RF-39) | ✅ Base de datos, API y app | API ✅ · app en emulador | Ver [Flujo de alertas por área](#flujo-de-alertas-por-área) | **Notificaciones** en el teléfono |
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
| 6 · 05/11–18/11 | Alertas en la app y reportes R1 y R3 | 🟡 Alertas en la app sí | `app/test/pantallas/pantalla_alertas_test.dart` | Reportes R1 y R3 |
| 8 · 03/12–16/12 | Áreas por usuario y alertas enviadas por la jefatura (RF-37 a RF-39) | ✅ sin notificaciones | Pruebas de `datos/`, `api/` y `app/` marcadas con RF-37, RF-38 y RF-39 | Notificaciones; validación con la Jefa de Departamento |

La matriz [`trazabilidad/matriz_trazabilidad.md`](trazabilidad/matriz_trazabilidad.md) muestra, para cada requerimiento, las pruebas que lo verifican y su resultado. Se regenera con `python herramientas/trazabilidad.py`, que ejecuta las pruebas de `datos/`, `api/` y `app/`.

## Flujo de alertas por área

Cada producto pertenece a un área, que es su categoría. Cada usuario tiene una o más áreas; el operario omnicanal las tiene todas.

| Paso | Qué pasa | Base de datos | API | App |
|---|---|---|---|---|
| 1. Asignar áreas (RF-37) | La jefatura o el administrador elige las áreas de cada persona | ✅ `app.usuario_area` | ✅ `GET /areas`, `GET /usuarios`, `PUT /usuarios/{id}/areas` | ✅ Menú → *Áreas del personal*, con casillas y "Todas"; cada usuario ve sus áreas en el menú |
| 2. Alerta automática | El ETL crea una alerta por cada producto de riesgo alto, sin duplicar las que ya tienen una instrucción sin atender | ✅ Índice `uq_alerta_automatica` y regla de exclusión del ETL | ✅ `GET /alertas` | ✅ Pestaña *Alertas*, marcada como "Automática por riesgo alto" |
| 3. Alerta de la jefatura (RF-39) | La jefatura envía una instrucción (retirar, rebajar, reubicar o revisar) con lote y comentario opcionales. Si el producto ya tiene una alerta sin atender, se le agrega y vuelve a quedar pendiente | ✅ `app.enviar_alerta` | ✅ `POST /alertas` | ✅ Botón *Enviar alerta al área* en el detalle; la pestaña *Alertas* se recarga al volver |
| 4. Filtro por área (RF-38) | El rol operativo solo ve los productos y las alertas de sus áreas; sin áreas, ve un aviso. La jefatura y el administrador ven todo y pueden filtrar por área | — | ✅ `/riesgo`, `/alertas` y `/productos?q=` filtrados; detalle e historial libres | ✅ Aviso "No tienes áreas asignadas…"; filtro por área en *Alertas* |
| 5. Atender (RF-39) | El personal de sala marca la alerta como revisada, o como atendida con la acción (retiro, rebaja, reubicación o sin acción), las unidades y un comentario | ✅ Columnas de la acción en `app.alerta` | ✅ `PATCH /alertas/{id}` (422 sin acción) | ✅ Formulario de atención, con coma decimal en productos por kilo; la alerta muestra "Atendida por …: retiro de 10 u." |
| 6. Notificar | Avisar en el teléfono cuando llega una alerta nueva del área, sin abrir la app | ⏳ | ⏳ | ⏳ **Pendiente** |

Hoy la alerta aparece cuando el usuario abre la pestaña *Alertas* o desliza hacia abajo para actualizarla. Las notificaciones requieren un servicio de envío, por ejemplo Firebase Cloud Messaging, y guardar el token de cada teléfono.

## Qué falta para "demostrar resultados" (retroalimentación del avance)

1. **Línea base** con datos reales de la sucursal: merma, stock, rotación y calidad de datos.
2. **Datos reales en el ETL:** aunque sea una muestra de algunas semanas, para mostrar el ETL funcionando sobre la fuente real.
3. **Validación del índice y de los umbrales** con los responsables de Perecibles: comparar la planilla manual con el sistema y dejar un acta firmada.
4. **Actas de revisión** de cada Sprint, con quién validó y en qué fecha.
