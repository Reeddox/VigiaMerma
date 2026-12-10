# Estado de implementación

Este documento separa la **arquitectura propuesta** de lo que está **implementado y desplegado**, con la evidencia de cada parte. Actualícenlo al cierre de cada Sprint.

Última actualización: 09-12-2026.

## Componentes

| Componente (arquitectura propuesta) | Implementado | Desplegado | Evidencia | Pendiente |
|---|---|---|---|---|
| Fuentes: archivos CSV/Excel de stock, ventas, merma, productos y calendario | Con **datos de prueba** que imitan la estructura esperada | — | `datos/merma_etl/generador.py`; 17 errores inyectados a propósito | Obtener exportaciones reales de la sucursal |
| ETL Python + pandas: extracción, validación, estandarización, bitácora, carga incremental | ✅ | ✅ Flujo *ETL diario* de GitHub Actions, disparado por cron-job.org todos los días a las 06:23 (`docs/operacion/programador_externo.md`) | `datos/merma_etl/`; pruebas en `datos/tests/` | — |
| Área de carga (`staging`) | ✅ | ✅ Supabase | `datos/sql/05_staging.sql` | — |
| Almacén de datos (`dw`): constelación de hechos, inventario por lote | ✅ | ✅ Supabase (São Paulo) | `datos/sql/03_dw.sql`; `docs/modelo-datos/` | Cargar datos reales |
| Índice de riesgo (VPD, DHR, DC, UR, IR, reparto FEFO por lote, niveles) | ✅ | ✅ (lo calcula el ETL) | `datos/merma_etl/indice.py`; productos de control `20999999` y `20999998` | Validar umbrales y cálculo manual con Perecibles |
| Esquema `app`: usuarios, roles, categorías, umbrales, alertas, bitácora, accesos | ✅ | ✅ Supabase | `datos/sql/02_app.sql`, `04`, `08` | — |
| API FastAPI con JWT y bcrypt | ✅ | ✅ Render: `https://vigiamerma-api.onrender.com` | `api/`; documentación en `/docs` | Plan pagado de Render para las pruebas con usuarios (el gratuito se duerme) |
| Aplicación móvil Flutter (Android) | ✅ Inicio de sesión, listado priorizado, búsqueda, detalle con lotes, historial, copia local, alertas y áreas. Rediseñada para el personal de sala (ver [Rediseño de la app](#rediseño-de-la-app-para-el-personal-de-sala)) | Probada en el emulador | `app/`; avance en `app/ESPECIFICACION.md`; 181 pruebas en `app/test/`, incluidas en la matriz de trazabilidad | **Prueba de usabilidad con personal de sala** (RNF-04) y medición de tiempos (RNF-06) |
| Alertas en la aplicación | ✅ | API ✅ · app en emulador | `GET /alertas`; tabla `app.alerta`; `app/lib/pantallas/pantalla_alertas.dart` | — |
| Alertas por área (RF-37 a RF-39) | ✅ Base de datos, API y app | API ✅ · app en emulador | Ver [Flujo de alertas por área](#flujo-de-alertas-por-área) | — |
| Notificaciones push (RF-40) | ✅ Firebase Cloud Messaging con temas por área, en la API, el ETL y la app | ✅ API en Render con la clave como Secret File · probada en un teléfono real el 07-12-2026 | `api/app/notificaciones.py`, `datos/merma_etl/notificaciones.py`, `app/lib/servicios/notificaciones.dart`; pruebas marcadas con RF-40; capturas en `docs/evidencias/notificaciones/` (ver [Verificación en un teléfono real](#verificación-en-un-teléfono-real-rf-40)) | Notificación del ETL diario en operación |
| Reportes Power BI R1 a R4 | ⏳ | — | Vistas listas: `dw.v_producto_dia`, `dw.v_riesgo`, `dw.v_tasa_merma_mensual` | Sprints 6 y 7; verificar licencias |
| Respaldo y recuperación (RNF-10) | ✅ Respaldo diario cifrado (`pg_dump` + gpg) y script de restauración con medición de tiempos | ✅ Flujo *Respaldo* de GitHub Actions activo desde el 09-12-2026, disparado por cron-job.org a las 07:47 · artefacto real restaurado en local en 1,1 s con conteos iguales | `.github/workflows/respaldo.yml`, `herramientas/restaurar_respaldo.py`, `docs/operacion/respaldo_restauracion.md`; informe en `docs/evidencias/no_funcionales/restauracion_respaldo_20261209.md` | — |
| Tiempos de respuesta (RNF-06) | ✅ `herramientas/medir_tiempos.py` (p50 y p95 por endpoint, primera llamada aparte) y `herramientas/prueba_carga.py` | ✅ Medido contra Render el 09-12-2026: p95 máximo 1,4 s (`/riesgo`) con el servicio despierto; 20 usuarios con pausas de 5 a 15 s: p95 1,3 s, 0 errores; estrés sin pausa: capacidad ≈ 5,8 solicitudes por segundo, 0 errores, mediana 3,4 s (límite del plan gratuito, Virginia–São Paulo y pool de 5 conexiones) | `docs/evidencias/no_funcionales/tiempos_respuesta_20261209.md`, `carga_20261209.md`; procedimiento en `docs/operacion/pruebas_no_funcionales.md` | Medir el arranque en frío (15 min sin tráfico, fuera de 09:00–22:00); tiempos de Power BI; trabajo futuro: plan pagado y más conexiones |
| Disponibilidad (RNF-07) | ✅ Flujo `disponibilidad.yml` (cada 10 min de 09:00 a 21:50, disparado por cron-job.org), esquema `monitoreo` e informe `python -m merma_etl disponibilidad` con los huecos del monitor aparte | ⏳ Esquema 12 aplicado en Supabase el 09-12-2026 (con lectura para Power BI); flujo publicado y disparado por cron-job.org | `datos/sql/12_monitoreo.sql`; pruebas en `datos/tests/test_no_funcionales.py` | Acumular al menos dos semanas de verificaciones y guardar el informe |
| Compatibilidad (RNF-09) | ✅ Lista de verificación con las versiones soportadas (Android 7.0 a 16, Flutter 3.44.1) | — | `docs/evidencias/no_funcionales/compatibilidad.md` | Completarla con el APK de release 1.0.0 en el Redmi 15 y el emulador, y con los navegadores cuando la web esté publicada |
| Seguridad de acceso | ✅ `app.cli desactivar-usuario` / `activar-usuario` (no deja el sistema sin administrador) y `cambiar-clave` | ✅ Usuario `medicion` creado para las pruebas (clave aleatoria fuera del repositorio) | `api/tests/test_cli.py` | Definir las claves de `jefa` y `lacteos1` (los 5 usuarios se conservan: los usa también la web). CORS verificado el 09-12-2026 con la web publicada (`https://vigiamerma.vercel.app`): `docs/evidencias/no_funcionales/cors_20261209.md` |

## Evidencia por Sprint

| Sprint | Incremento comprometido | Entregado | Evidencia | Validación pendiente |
|---|---|---|---|---|
| 1 · 27/08–09/09 | Requerimientos, arquitectura y plan de línea base | ✅ Informe EVA1 | Tablas 3, 4 y 18 del informe | **Medición de la línea base** (sin valores aún) |
| 2 · 10/09–23/09 | Base en la nube, esquemas, modelo dimensional y calendarios | ✅ | Supabase en línea; `docs/modelo-datos/`; pruebas `test_modelo_dw.py` | Calendario de retiro **real**; revisión del profesor guía |
| 3 · 24/09–07/10 | ETL con validación, bitácora y medición de calidad | ✅ con datos de prueba | `test_integracion.py`: rechaza exactamente los 17 errores inyectados, staging = fuente, totales cuadran (RNF-03) | Ejecutar con datos reales; revisión de la Jefa de Departamento |
| 4 · 08/10–21/10 | Indicadores e índice validados contra cálculo manual | ✅ automatizado | Productos de control; `test_indice.py`; FEFO por lote; tasa de merma (RF-23) | **Planilla de cálculo manual** revisada por la Jefa de Departamento |
| 5 · 22/10–04/11 | API con autenticación y app con listado y detalle | 🟡 API sí, app no | API desplegada; 45 pruebas de la API | App Flutter; prueba con usuarios operativos |
| 6 · 05/11–18/11 | Alertas en la app y reportes R1 y R3 | 🟡 Alertas en la app sí | `app/test/pantallas/pantalla_alertas_test.dart` | Reportes R1 y R3 |
| 8 · 03/12–16/12 | Áreas por usuario y alertas enviadas por la jefatura (RF-37 a RF-39). Rediseño de la app para el personal de sala, a partir de la opinión de personas que conocen la gestión de merma. Notificaciones push por área (RF-40) | ✅ | Pruebas de `datos/`, `api/` y `app/` marcadas con RF-37 a RF-40. Rediseño: `app/ESPECIFICACION.md` (sección *Pantallas*), `test/utilidades/lenguaje_test.dart` y pruebas de pantallas con RF-03, RF-27, RF-29, RF-34, RF-36 y RF-39. Al 07-12: 184 pruebas de `datos/`, 74 de `api/` y 198 de `app/`, todas aprobadas. RF-40 probado a mano en un teléfono real el 07-12 (`docs/evidencias/notificaciones/`), y prueba de punta a punta de una alerta atendida (RF-36, RF-39 y RF-40) en `docs/evidencias/e2e/` | Validación con la Jefa de Departamento; **prueba de usabilidad con personal de sala** (evidencia del RNF-04) |

La matriz [`trazabilidad/matriz_trazabilidad.md`](trazabilidad/matriz_trazabilidad.md) muestra, para cada requerimiento, las pruebas que lo verifican y su resultado. Se regenera con `python herramientas/trazabilidad.py`, que ejecuta las pruebas de `datos/`, `api/` y `app/`.

## Flujo de alertas por área

Cada producto pertenece a un área, que es su categoría. Cada usuario tiene una o más áreas; el operario omnicanal las tiene todas.

| Paso | Qué pasa | Base de datos | API | App |
|---|---|---|---|---|
| 1. Asignar áreas (RF-37) | La jefatura o el administrador elige las áreas de cada persona | ✅ `app.usuario_area` | ✅ `GET /areas`, `GET /usuarios`, `PUT /usuarios/{id}/areas` | ✅ Menú → *Áreas del personal*, con casillas y "Todas"; cada usuario ve sus áreas en el menú |
| 2. Alerta automática | El ETL crea una alerta por cada producto de riesgo alto, sin duplicar las que ya tienen una instrucción sin atender | ✅ Índice `uq_alerta_automatica` y regla de exclusión del ETL | ✅ `GET /alertas` | ✅ Pestaña *Alertas*, con una frase de qué hacer y los datos actuales del listado |
| 3. Alerta de la jefatura (RF-39) | La jefatura envía una instrucción (retirar, rebajar, reubicar o revisar) con lote y comentario opcionales. Si el producto ya tiene una alerta sin atender, se le agrega y vuelve a quedar pendiente | ✅ `app.enviar_alerta` | ✅ `POST /alertas` | ✅ Botón *Enviar alerta al área* en el detalle; la pestaña *Alertas* se recarga al volver |
| 4. Filtro por área (RF-38) | El rol operativo solo ve los productos y las alertas de sus áreas; sin áreas, ve un aviso. La jefatura y el administrador ven todo y pueden filtrar por área | — | ✅ `/riesgo`, `/alertas` y `/productos?q=` filtrados; detalle e historial libres | ✅ Aviso "No tienes áreas asignadas…"; filtro por área en *Alertas* |
| 5. Atender (RF-39) | La alerta queda como *vista* cuando el personal de sala abre el detalle desde ella. Al terminar, la marca como atendida con la acción (retiro, rebaja, reubicación o sin acción), las unidades y un comentario | ✅ Columnas de la acción en `app.alerta` | ✅ `PATCH /alertas/{id}` (422 sin acción) | ✅ Botón *Listo* con el formulario prellenado, con coma decimal en productos por kilo; la alerta pasa a *Hechas* y muestra "Hecha por …: retiro de 10 u." |
| 6. Notificar (RF-40) | Avisar en el teléfono, sin abrir la app, cuando llega una instrucción de la jefatura, cuando el ETL encuentra productos nuevos en riesgo alto o cuando la jefatura envía un aviso general | No guarda tokens: se usan temas `area_<código>` | ✅ `POST /alertas` notifica al área del producto; `POST /notificaciones` (área o `todas`). El ETL envía una notificación por área con alertas automáticas nuevas | ✅ El operativo se suscribe a los temas de sus áreas; al tocar la notificación se abre *Alertas*; con la app abierta, aviso con *Ver* |

Además, las alertas se cargan al abrir la app, al volver a la pestaña *Alertas* y al deslizar hacia abajo, y la barra inferior muestra cuántas hay por hacer.

### Verificación en un teléfono real (RF-40)

El **07-12-2026** se probaron las notificaciones en un teléfono real (**Redmi 15**) con la app instalada, contra la **API de Render**, con el usuario operativo `lacteos1` (área Lácteos). Las instrucciones y los avisos se enviaron desde `/docs` con un usuario de jefatura.

| Caso | Resultado | Evidencia |
|---|---|---|
| App abierta | ✅ Aparece el aviso dentro de la app («Prueba / Hola») con el botón **Ver**, y el número de *Alertas* se actualiza | [`Prueba_1.jpg`](evidencias/notificaciones/Prueba_1.jpg) |
| App en segundo plano | ✅ Llega la notificación «Nueva instrucción: Retirar» / «Leche entera 1 L · Lácteos» | [`Prueba_2.jpg`](evidencias/notificaciones/Prueba_2.jpg) |
| App cerrada | ✅ Llega la notificación; al tocarla, la app se abre en la pestaña *Alertas* | [`Prueba_3.jpg`](evidencias/notificaciones/Prueba_3.jpg) |
| Sesión cerrada | ✅ No llega ninguna notificación | [`Prueba_4.jpg`](evidencias/notificaciones/Prueba_4.jpg) (pantalla de inicio de sesión) |

La matriz de trazabilidad registra esta verificación en el RF-40 (lista `verificaciones_manuales` de `trazabilidad/requisitos.json`). Falta ver en operación la notificación de riesgo alto del ETL, que llegará cuando una carga cree alertas nuevas.

### Prueba de punta a punta de una alerta atendida (RF-36, RF-39, RF-40)

El **07-12-2026** se recorrió el flujo completo con los componentes desplegados: la página web (jefatura), la **API de Render**, la base de datos en **Supabase** y la app en un teléfono real (**Redmi 15**) con el operario `lacteos1` (área Lácteos). Las capturas están en `docs/evidencias/e2e/`.

| Paso | Hora | Resultado | Evidencia |
|---|---|---|---|
| 1. Envío | 18:27 | ✅ La jefatura envía desde la página web una alerta «revisar» del **Yogur control** (SKU `20999999`) al área Lácteos. El producto ya tenía una alerta sin atender (`alerta_id` 5, creada el 03-12), así que la instrucción se agrega a esa alerta, sin duplicarla (RF-39) | [`Prueba_1.jpg`](evidencias/e2e/Prueba_1.jpg), [`Prueba_5.png`](evidencias/e2e/Prueba_5.png) |
| 2. Notificación | 18:27 | ✅ Llega la notificación al teléfono del operario (RF-40). *Observado, sin captura* | — |
| 3. Vista | 18:30 | ✅ El operario abre la alerta y queda como vista: «Vista por Operario Lácteos, 07-12 18:30» (RF-36) | [`Prueba_1.jpg`](evidencias/e2e/Prueba_1.jpg) |
| 4. Atención | 18:32 | ✅ Con *Listo* registra un **retiro de 6 u.** con el comentario «Prueba E2E 07-12». La alerta pasa a *Hechas*: «Hecha por Operario Lácteos: retiro de 6 u.» (RF-36, RF-39) | [`Prueba_2.jpg`](evidencias/e2e/Prueba_2.jpg), [`Prueba_3.jpg`](evidencias/e2e/Prueba_3.jpg) |
| 5. Base de datos | — | ✅ En `app.alerta`, la fila `alerta_id` 5 queda con `estado` atendida, `origen` jefatura, `instruccion` revisar, `accion` retiro, `unidades_accion` 6 y `comentario_atencion` «Prueba E2E 07-12» | [`Prueba_4.png`](evidencias/e2e/Prueba_4.png), [`Prueba_5.png`](evidencias/e2e/Prueba_5.png), [`Prueba_6.png`](evidencias/e2e/Prueba_6.png) |

Supabase muestra las horas en UTC: `enviada_en` 21:27 y `actualizada_en` 21:32, que son las 18:27 y las 18:32 en Chile.

### Configurar Firebase (RF-40)

Las notificaciones usan Firebase Cloud Messaging (proyecto **VigiaMerma**, plan Spark gratuito). Hay dos archivos distintos:

| Archivo | Qué es | Dónde va |
|---|---|---|
| `google-services.json` | Configuración pública de la app Android | `app/android/app/`, **versionado** |
| Clave de la cuenta de servicio (`firebase.json`) | Clave **privada**: permite enviar notificaciones | **Fuera del repositorio**. Su ruta va en la variable `FIREBASE_CREDENCIALES` |

- **En el PC:** `FIREBASE_CREDENCIALES=C:\Users\<usuario>\Documents\VigiaMerma_secretos\firebase.json` en `api\.env` y `datos\.env`, que no se suben a GitHub.
- **En Render:** en el servicio, **Environment → Secret Files**, agregar `firebase.json` con el contenido de la clave, y la variable `FIREBASE_CREDENCIALES=/etc/secrets/firebase.json`. El ETL diario, que corre en GitHub Actions, usa en cambio el secreto `FIREBASE_CREDENCIALES_JSON`.
- **Sin la variable**, no se envía nada y todo funciona igual. **Si el envío falla**, queda en el log y la operación no falla.

El detalle está en `api/README.md` (sección *Notificaciones push*) y en `datos/README.md`.

## Rediseño de la app para el personal de sala

**Por qué.** Personas que conocen la gestión de merma revisaron la app y dijeron que era poco amigable. Le faltaba decir con claridad tres cosas:
- qué producto revisar primero;
- cuántas unidades retirar;
- para cuándo.

Además, usaba siglas (VPD, DHR, DC, UR, IR) que el personal de sala no usa. El objetivo del rediseño es que una persona entienda en pocos segundos **qué hacer, con qué producto, cuántas unidades y para cuándo**. La especificación completa está en `app/ESPECIFICACION.md`, sección *Pantallas*.

| Pantalla | Antes | Ahora | Por qué |
|---|---|---|---|
| Todas | Siglas e índice en porcentaje como dato principal; rojo, ámbar y verde también en los estados de las alertas | Frases simples: "Se venden unas 15 u. al día", "Quedan 5 días para retirarlo", "El stock alcanza para 8 días", "45 u. no alcanzarían a venderse". El porcentaje es secundario ("38 % del stock"). Rojo, ámbar y verde solo para el nivel de riesgo, siempre con la palabra. Textos de 14 sp o más y botones de 48 dp | Que se entienda sin saber las fórmulas; que el color siempre signifique lo mismo; que se use con una mano en la sala |
| Listado (*Riesgo*) | Lista ordenada por índice; cada fila con nivel, texto de retiro, unidades, lotes y porcentaje; encabezado y leyenda siempre visibles | Secciones por cuándo actuar: *Atrasados*, *Hoy*, *Mañana*, *Esta semana*, *Más adelante* y *Sin stock* (esta última plegada). Dentro de cada una, primero los de más unidades en riesgo. Cada tarjeta dice la acción en grande ("Retirar 10 u. hoy"). La fecha del cálculo y la leyenda están tras un ícono ⓘ, y los filtros en una fila | El personal organiza su trabajo por día, no por índice; ver primero lo urgente y lo que más se perdería |
| Detalle | Nivel e índice arriba, tarjetas de indicadores con siglas y tabla de lotes con desplazamiento lateral | Orden: *Qué hacer* (frase y lotes como tarjetas: "Lote L261105 · vence 16-11 · retirar el 13-11 · 10 u. a retirar"), *¿Por qué está en riesgo?* en frases, merma de 30 días, historial y, plegado al final, *¿Cómo se calcula?* con siglas y fórmulas | Primero la acción y después la explicación; la tabla no se leía bien en un teléfono |
| Alertas | Lista con su estado y botones *Revisada* y *Atendida* | Lista de tareas: *Por hacer* (primero las de la jefatura, la más reciente arriba, y después las automáticas por días para el retiro) y *Hechas* plegada, en gris con ✓. Cada alerta dice qué hacer en una frase. El botón *Listo* abre el formulario ya prellenado con la acción y las unidades. La alerta queda *vista* sola cuando un operativo abre el detalle. La barra inferior muestra cuántas hay por hacer | Menos pasos y menos decisiones; que el personal sepa cuánto le queda por hacer sin abrir la pestaña |

**Sin cambios en la base de datos ni en la API.** La app cruza cada alerta con el listado por SKU para mostrar datos actuales. Para las instrucciones con lote, consulta `GET /productos/{sku}` y prellena las unidades de ese lote.

**Pendiente: prueba de usabilidad con personal de sala (evidencia del RNF-04).** Al menos 3 personas de sala deben consultar un producto y el listado sin ayuda, en menos de 2 minutos cada una. Para cada una se registra:
- quién participó;
- la fecha;
- el tiempo de cada tarea;
- si necesitó ayuda;
- sus comentarios.

Ese registro se guarda en `docs/evidencias/`. Conviene hacerla con la API en un plan de Render que no se duerma, para que la espera del primer ingreso no afecte los tiempos.

## Qué falta para "demostrar resultados" (retroalimentación del avance)

1. **Línea base** con datos reales de la sucursal: merma, stock, rotación y calidad de datos.
2. **Datos reales en el ETL:** aunque sea una muestra de algunas semanas, para mostrar el ETL funcionando sobre la fuente real.
3. **Validación del índice y de los umbrales** con los responsables de Perecibles: comparar la planilla manual con el sistema y dejar un acta firmada.
4. **Actas de revisión** de cada Sprint, con quién validó y en qué fecha.
5. **Prueba de usabilidad con personal de sala** de la app rediseñada, como evidencia del RNF-04 (ver [Rediseño de la app](#rediseño-de-la-app-para-el-personal-de-sala)).
