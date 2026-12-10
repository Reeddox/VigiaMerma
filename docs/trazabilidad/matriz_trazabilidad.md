# Matriz de trazabilidad

Generada el 10-12-2026 00:44 (hora de Chile) con `python herramientas/trazabilidad.py`. Python 3.11.9.

**Pruebas ejecutadas:** 564 · aprobadas 564 · fallidas 0 · no ejecutadas 0

| Suite | Aprobadas | Fallidas | No ejecutadas |
|---|---|---|---|
| `datos` | 275 | 0 | 0 |
| `api` | 81 | 0 | 0 |
| `app` | 208 | 0 | 0 |

## Estado de los componentes

| Componente | Estado |
|---|---|
| ETL (Python) | Implementado |
| Almacén de datos (PostgreSQL / Supabase) | Implementado |
| Cálculo del índice de riesgo | Implementado |
| API FastAPI (Render) | Implementado |
| Aplicación móvil Flutter | Implementado |
| Prueba de la app con usuarios operativos | Pendiente |
| Medición de tiempos de respuesta de la API en Render (09-12-2026) | Implementado |
| Monitor de disponibilidad en GitHub Actions: flujo listo; falta activarlo y acumular días de verificaciones | Pendiente |
| Lista de compatibilidad con el APK de release 1.0.0 (Redmi 15, emulador y navegadores de la web) | Pendiente |
| Reportes Power BI | Pendiente |
| Ejecución programada del ETL (06:00): flujo de GitHub Actions listo, falta activarlo | Pendiente |
| Respaldo diario en GitHub Actions (activo desde el 09-12-2026) y restauración de un artefacto real | Implementado |
| Medición en la nube (Supabase + Render) | Pendiente |

## Matriz

| ID | Requerimiento | Criterio de aceptación | Sprint | Pruebas | Resultado | Estado | Valida |
|---|---|---|---|---|---|---|---|
| RF-01 | Autenticación de usuarios para acceder a la aplicación móvil y a los reportes. | El usuario ingresa sus credenciales y accede cuando son válidas; si son incorrectas, el acceso se rechaza. | 5 | 25 | 25/25 ✅ | 🟡 Parcial: verificado lo implementado; pendiente Reportes Power BI | Usuarios operativos |
| RF-02 | Cargar y consultar información de productos perecibles. | Un producto cargado queda almacenado y se puede consultar por su identificador o nombre. | 5 | 11 | 11/11 ✅ | ✅ Verificado (pruebas automáticas) | Usuarios operativos |
| RF-03 | Visualizar el stock disponible de los productos. | Al consultar un producto se muestra la cantidad disponible de la última carga. | 5 | 9 | 9/9 ✅ | ✅ Verificado (pruebas automáticas) | Usuarios operativos |
| RF-04 | Cargar y consultar las fechas de vencimiento. | Al seleccionar un producto se muestra su fecha de vencimiento y los días restantes de vida útil. | 5 | 5 | 5/5 ✅ | ✅ Verificado (pruebas automáticas) | Usuarios operativos |
| RF-05 | Consultar información histórica de rotación, ventas y merma. | El usuario consulta los registros históricos de un producto y/o período. | 5 | 13 | 13/13 ✅ | ✅ Verificado (pruebas automáticas) | Usuarios operativos |
| RF-06 | Extraer los datos de stock desde las fuentes definidas. | Tras la extracción, los registros quedan en el área de carga con la misma cantidad de filas que la fuente. | 3 | 9 | 9/9 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-07 | Extraer los datos de ventas para calcular la rotación. | Las ventas del período quedan cargadas y asociadas a su producto y fecha. | 3 | 8 | 8/8 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-08 | Extraer los registros históricos de merma y retiros. | Las mermas quedan cargadas con producto, cantidad, fecha y motivo cuando exista. | 3 | 9 | 9/9 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-09 | Incorporar los calendarios de retiro por categoría. | Cada categoría tiene sus días de anticipación de retiro y se pueden consultar. | 2 | 1 | 1/1 ✅ | ✅ Verificado (pruebas automáticas) | Equipo y profesor guía |
| RF-10 | Validar la calidad de los datos durante la carga. | Los registros inválidos se separan, se informan y no ingresan al almacén. | 3 | 21 | 21/21 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-11 | Transformar y estandarizar los datos. | Un mismo producto aparece con un único identificador y formato en todas las fuentes. | 3 | 60 | 60/60 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-12 | Registrar una bitácora de cada ejecución del ETL. | Cada ejecución registra fecha, estado, registros procesados, rechazados y errores. | 3 | 2 | 2/2 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-13 | Carga manual y programada, solo con datos nuevos. | Al repetir la carga no se duplican registros, y la ejecución programada se realiza diariamente. | 3 | 15 | 15/15 ✅ | 🟡 Parcial: verificado lo implementado; pendiente Ejecución programada del ETL (06:00): flujo de GitHub Actions listo, falta activarlo | Jefa de Departamento |
| RF-14 | Almacenar los datos en un modelo dimensional. | El modelo contiene las tablas de hechos y dimensiones definidas y sus relaciones funcionan. | 2 | 49 | 49/49 ✅ | ✅ Verificado (pruebas automáticas) | Equipo y profesor guía |
| RF-15 | Dimensión de productos con su categoría y características. | Es posible consultar cualquier producto con su categoría y su criterio de retiro. | 2 | 2 | 2/2 ✅ | ✅ Verificado (pruebas automáticas) | Equipo y profesor guía |
| RF-16 | Dimensión de tiempo por día, semana, mes y año. | Las consultas se agrupan por cada nivel de tiempo sin cálculos adicionales. | 2 | 1 | 1/1 ✅ | ✅ Verificado (pruebas automáticas) | Equipo y profesor guía |
| RF-17 | Stock diario en una tabla de hechos de inventario. | Para un producto y una fecha existe su stock registrado. | 3 | 2 | 2/2 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-18 | Ventas y rotación en una tabla de hechos. | Se obtienen las unidades vendidas de un producto en cualquier período con datos. | 3 | 1 | 1/1 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-19 | Historial de merma consultable por producto, categoría y período. | Una consulta por período devuelve las mermas registradas en ese rango. | 3 | 2 | 2/2 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-20 | Días hasta el vencimiento y hasta el retiro. | Los días calculados coinciden con el vencimiento y el criterio de retiro. Ampliación (sprint 8): si el producto tiene días de anticipación propios (tabla de retiro), se usan esos; si no, los de su área, y un cambio del calendario del área no los modifica. | 4 | 18 | 18/18 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-21 | Venta promedio diaria en un período de n días. | La VPD coincide con un cálculo manual de muestra. Ampliación (sprint 8): la VPD solo usa los días en que el producto tiene inventario dentro de la ventana; con menos de n días el cálculo es parcial y sin ninguno queda sin historial (sin VPD, DC, UR, IR ni nivel). | 4 | 18 | 18/18 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-22 | Días de cobertura. | Los días de cobertura coinciden con stock / VPD. | 4 | 4 | 4/4 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-23 | Tasa histórica de merma por producto y categoría. | La tasa corresponde a la merma sobre el volumen manejado en el período. | 4 | 1 | 1/1 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-24 | Unidades en riesgo e índice de riesgo. | UR e IR coinciden con el cálculo manual y el índice está entre 0 y 1. | 4 | 22 | 22/22 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-25 | Período n de la VPD configurable por categoría. | Al modificar n, la VPD y el índice se recalculan. | 4 | 2 | 2/2 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-26 | Clasificación bajo, medio o alto con umbrales configurables. | Cada producto queda en un nivel y un cambio de umbral modifica la clasificación. | 4 | 14 | 14/14 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-27 | Mostrar las variables que explican el índice. | Al consultar un producto se ven stock, VPD, DHR y DC. | 4 | 10 | 10/10 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-28 | Dashboard general en Power BI (R1). | Muestra los indicadores con la última carga e indica fecha y hora de actualización. | 6 | 0 | — | ⏳ Pendiente: Reportes Power BI | Jefa de Departamento |
| RF-29 | Listado de productos en riesgo ordenado de mayor a menor índice. | El listado se ordena por índice y muestra nivel y días hasta el retiro. | 5 | 16 | 16/16 ✅ | ✅ Verificado (pruebas automáticas) | Usuarios operativos |
| RF-30 | Filtros por categoría, producto, período y nivel. | Al aplicar un filtro, todos los elementos del reporte se actualizan. | 7 | 0 | — | ⏳ Pendiente: Reportes Power BI | Gerente de Tienda |
| RF-31 | Destacar los productos de riesgo alto. | Un producto de riesgo alto aparece resaltado con un indicador visual. | 7 | 0 | — | ⏳ Pendiente: Reportes Power BI | Gerente de Tienda |
| RF-32 | Reporte histórico de merma con tendencias (R3). | El gráfico muestra la evolución de la merma por período y categoría. | 6 | 0 | — | ⏳ Pendiente: Reportes Power BI | Jefa de Departamento |
| RF-33 | Reporte de rotación y stock (R4). | Los valores del reporte coinciden con los del almacén. | 7 | 0 | — | ⏳ Pendiente: Reportes Power BI | Gerente de Tienda |
| RF-34 | Ver el detalle de un producto desde cualquier reporte. | Desde un producto se accede a su vencimiento, stock, rotación, merma e índice. | 5 | 8 | 8/8 ✅ | 🟡 Parcial: verificado lo implementado; pendiente Reportes Power BI | Usuarios operativos |
| RF-35 | Reportes web de Power BI con actualización diaria. | Los reportes se ven en el navegador con la última carga y se exportan a Excel o PDF. | 7 | 0 | — | ⏳ Pendiente: Reportes Power BI | Gerente de Tienda |
| RF-36 | Alertas en la aplicación para productos de riesgo alto. | Cuando un producto alcanza el umbral, la alerta aparece en la aplicación en la siguiente actualización. Ampliación (sprint 8): un producto sin historial no genera alerta. | 6 | 32 | 32/32 ✅ | ✅ Verificado (pruebas automáticas) · 📱 Verificado a mano el 07-12-2026 | Jefa de Departamento |
| RF-37 | Áreas por usuario: la jefatura o el administrador asigna a cada usuario una o más categorías. | Un usuario queda con las áreas asignadas (el operario omnicanal, con todas) y el área de cada alerta es la categoría de su producto. | 8 | 29 | 29/29 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-38 | El rol operativo solo ve las alertas y los productos de sus áreas. | El filtro por área aplica al listado priorizado (y su resumen por nivel), a las alertas y a la búsqueda de productos; la jefatura y el administrador ven todo. El detalle y el historial de un producto se abren desde cualquier área. | 8 | 13 | 13/13 ✅ | ✅ Verificado (pruebas automáticas) | Jefa de Departamento |
| RF-39 | Alertas enviadas por la jefatura con una instrucción (retirar, rebajar, reubicar o revisar) y registro de la acción al atenderlas. | La instrucción llega como alerta pendiente sin duplicar la que ya existe; al atenderla se registran la acción, las unidades y un comentario. | 8 | 57 | 57/57 ✅ | ✅ Verificado (pruebas automáticas) · 📱 Verificado a mano el 07-12-2026 | Jefa de Departamento |
| RF-40 | Notificación push al personal de sala de las alertas de sus áreas (instrucciones de la jefatura, riesgo alto nuevo del ETL y avisos generales). | El operativo recibe la notificación solo de sus áreas; al tocarla se abre Alertas; sin credenciales o si falla el envío, el sistema funciona igual. | 8 | 39 | 39/39 ✅ | ✅ Verificado (pruebas automáticas) · 📱 Verificado a mano el 07-12-2026 | Usuarios operativos |
| RF-41 | Cumplimiento de alertas: una vista con el resultado de cada alerta (atendida, no atendida o abierta), la acción registrada y el tiempo de respuesta, para Power BI. | Cada alerta aparece una vez con su área, origen, instrucción y estado; una automática sin atender antes del cálculo siguiente cuenta como no atendida; los minutos de respuesta van desde que se creó o se envió la instrucción hasta que se atendió. | 8 | 1 | 1/1 ✅ | 🟡 Parcial: verificado lo implementado; pendiente Reportes Power BI | Jefa de Departamento |
| RF-42 | Base mixta para la validación: productos y calendario de retiro reales con movimientos simulados, reproducible, y modo diario que aplica las acciones atendidas. | La misma semilla genera los mismos archivos; la reposición es en cajas completas de UT; las ventas se reparten según las unidades de cada SKU en su área; un retiro atendido baja el stock del lote y queda como merma del día en que se atendió. | 8 | 15 | 15/15 ✅ | ✅ Verificado (pruebas automáticas) | Profesor guía |
| RNF-01 | Mecanismo de autenticación. | Un usuario sin sesión no accede a la aplicación, los reportes ni los datos. | 5 | 33 | 33/33 ✅ | 🟡 Parcial: verificado lo implementado; pendiente Reportes Power BI | Usuarios operativos |
| RNF-02 | Protección de credenciales. | Las contraseñas no se almacenan en texto plano. | 5 | 7 | 7/7 ✅ | ✅ Verificado (pruebas automáticas) | Usuarios operativos |
| RNF-03 | Integridad de los datos cargados. | Tras cada carga, los totales del almacén coinciden con las fuentes, descontando los rechazos. | 8 | 27 | 27/27 ✅ | ✅ Verificado (pruebas automáticas) | Gerente de Tienda y profesor guía |
| RNF-04 | Interfaz comprensible. | Al menos 3 usuarios consultan un producto y el listado sin asistencia en menos de 2 minutos. | 8 | 0 | — | ⏳ Pendiente: Prueba de la app con usuarios operativos | Gerente de Tienda y profesor guía |
| RNF-05 | Indicadores y gráficos claros. | Los indicadores y gráficos muestran valores legibles y relacionados con los datos. | 8 | 0 | — | ⏳ Pendiente: Reportes Power BI | Gerente de Tienda y profesor guía |
| RNF-06 | Tiempo de respuesta. | Las consultas habituales responden en máximo 3 segundos. | 8 | 3 | 3/3 ✅ | 🟡 Parcial: verificado lo implementado; pendiente Reportes Power BI · 📱 Verificado a mano el 09-12-2026 | Gerente de Tienda y profesor guía |
| RNF-07 | Disponibilidad en horario de atención. | Operativo en al menos el 95 % de las verificaciones en horario de atención. | 8 | 10 | 10/10 ✅ | 🟡 Parcial: verificado lo implementado; pendiente Monitor de disponibilidad en GitHub Actions: flujo listo; falta activarlo y acumular días de verificaciones | Gerente de Tienda y profesor guía |
| RNF-08 | Crecimiento de la información. | Con 12 meses de historial, las consultas mantienen el tiempo de RNF-06. | 8 | 0 | — | ⏳ Pendiente: Medición en la nube (Supabase + Render) | Gerente de Tienda y profesor guía |
| RNF-09 | Compatibilidad con navegadores y dispositivos Android. | Reportes y aplicación funcionan en los navegadores y dispositivos definidos. | 8 | 0 | — | ⏳ Pendiente: Lista de compatibilidad con el APK de release 1.0.0 (Redmi 15, emulador y navegadores de la web), Reportes Power BI · 📱 Verificado a mano el 09-12-2026 | Gerente de Tienda y profesor guía |
| RNF-10 | Respaldo y recuperación. | Respaldo diario y restauración en máximo 24 horas. | 8 | 6 | 6/6 ✅ | ✅ Verificado (pruebas automáticas) · 📱 Verificado a mano el 09-12-2026 | Gerente de Tienda y profesor guía |

Resumen: 🟡 7 · ✅ 35 · ⏳ 10

Leyenda: ✅ verificado con pruebas automáticas · 🟡 parcial (falta un componente) · ⏳ pendiente · 🔎 requiere verificación manual o con usuarios · ❌ con fallas · 📱 verificación manual registrada (ver el detalle).

La columna **Valida** indica quién debe aprobar el incremento según la planificación de Sprints. Una prueba automática demuestra que el sistema cumple el criterio con los datos de prueba; la validación con la tienda sigue siendo necesaria.

## Detalle de pruebas por requerimiento

### RF-01 · Autenticación de usuarios para acceder a la aplicación móvil y a los reportes.

- ✅ `app/test/estado/sesion_test.dart` · `Iniciar y cerrar sesión RF-01: con credenciales incorrectas sigue sin sesión`
- ✅ `app/test/estado/sesion_test.dart` · `Iniciar y cerrar sesión RF-01: iniciar sesión guarda token, usuario y vencimiento`
- ✅ `app/test/modelos/modelos_test.dart` · `RespuestaLogin RF-01: lee el token, la expiración y el usuario`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `RF-01: cerrar sesión desde el menú borra el token y la copia local`
- ✅ `app/test/pantallas/pantalla_login_test.dart` · `RF-01: ingresa, muestra nombre y rol, y cierra sesión`
- ✅ `app/test/pantallas/pantalla_login_test.dart` · `RF-01: muestra el error de la API con credenciales incorrectas`
- ✅ `app/test/pantallas/pantalla_login_test.dart` · `RF-01: pide usuario y contraseña antes de llamar a la API`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Inicio de sesión RF-01: credenciales incorrectas dan ErrorNoAutorizado con el detail`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Inicio de sesión RF-01: envía usuario y contraseña como formulario y guarda el token`
- ✅ `api/tests/test_auth.py` · `test_credenciales_incorrectas_se_rechazan[no-existe-ClaveSegura123]`
- ✅ `api/tests/test_auth.py` · `test_credenciales_incorrectas_se_rechazan[operario-]`
- ✅ `api/tests/test_auth.py` · `test_credenciales_incorrectas_se_rechazan[operario-otra-clave]`
- ✅ `api/tests/test_auth.py` · `test_login_correcto_entrega_token_con_expiracion`
- ✅ `api/tests/test_auth.py` · `test_usuario_sin_distinguir_mayusculas`
- ✅ `api/tests/test_auth.py` · `test_yo`
- ✅ `api/tests/test_usuarios.py` · `test_administrador_crea_y_lista`
- ✅ `api/tests/test_usuarios.py` · `test_administrador_no_puede_desactivarse`
- ✅ `api/tests/test_usuarios.py` · `test_cambiar_clave_y_rol`
- ✅ `api/tests/test_usuarios.py` · `test_solo_administrador_gestiona_usuarios[jefa]` — Crear y modificar usuarios es solo del administrador; la jefatura puede listarlos (RF-37).
- ✅ `api/tests/test_usuarios.py` · `test_solo_administrador_gestiona_usuarios[operario]` — Crear y modificar usuarios es solo del administrador; la jefatura puede listarlos (RF-37).
- ✅ `api/tests/test_usuarios.py` · `test_usuario_duplicado`
- ✅ `api/tests/test_usuarios.py` · `test_validacion_de_datos[datos0]`
- ✅ `api/tests/test_usuarios.py` · `test_validacion_de_datos[datos1]`
- ✅ `api/tests/test_usuarios.py` · `test_validacion_de_datos[datos2]`
- ✅ `api/tests/test_usuarios.py` · `test_validacion_de_datos[datos3]`

### RF-02 · Cargar y consultar información de productos perecibles.

- ✅ `app/test/modelos/modelos_test.dart` · `RF-02: ProductoBusqueda lee el resultado de la búsqueda`
- ✅ `app/test/pantallas/pantalla_listado_test.dart` · `RF-02: busca por nombre sin tildes ni mayúsculas, y por SKU`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-02: buscarProductos envía q y devuelve la lista`
- ✅ `app/test/utilidades/formato_test.dart` · `RF-02: normaliza sin tildes ni mayúsculas`
- ✅ `api/tests/test_consultas.py` · `test_busqueda_por_categoria`
- ✅ `api/tests/test_consultas.py` · `test_busqueda_por_sku_o_nombre[20999999-20999999]`
- ✅ `api/tests/test_consultas.py` · `test_busqueda_por_sku_o_nombre[LECHE ENTERA-20010001]`
- ✅ `api/tests/test_consultas.py` · `test_busqueda_por_sku_o_nombre[lacteos-None]`
- ✅ `api/tests/test_consultas.py` · `test_busqueda_por_sku_o_nombre[salmon-20070001]`
- ✅ `api/tests/test_consultas.py` · `test_busqueda_por_sku_o_nombre[yogur control-20999999]`
- ✅ `api/tests/test_consultas.py` · `test_producto_inexistente`

### RF-03 · Visualizar el stock disponible de los productos.

- ✅ `app/test/modelos/modelos_test.dart` · `DetalleProducto RF-03, RF-04, RF-27, RF-34: lee indicadores y lotes del 20999998`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `RF-36, RF-03: tocar una alerta abre el detalle del producto`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Navegación RF-03, RF-05: tocar una fila abre el detalle y de ahí el historial`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Pantalla de detalle RF-03, RF-04, RF-27: qué hacer y por qué, en lenguaje simple y sin siglas`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Pantalla de detalle RF-03, RF-27: el 20999999 muestra 45 u. en riesgo, 38 % del stock y riesgo medio`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Pantalla de detalle RF-03: un producto sin cálculo lo dice en palabras`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Parseo del detalle con MockClient RF-03, RF-04, RF-27, RF-34: lee todos los campos del 20999998`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-03, RF-04, RF-27, RF-34: obtenerProducto trae el detalle y lotes`
- ✅ `api/tests/test_consultas.py` · `test_detalle_del_producto_de_control`

### RF-04 · Cargar y consultar las fechas de vencimiento.

- ✅ `app/test/modelos/modelos_test.dart` · `DetalleProducto RF-03, RF-04, RF-27, RF-34: lee indicadores y lotes del 20999998`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Pantalla de detalle RF-03, RF-04, RF-27: qué hacer y por qué, en lenguaje simple y sin siglas`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Parseo del detalle con MockClient RF-03, RF-04, RF-27, RF-34: lee todos los campos del 20999998`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-03, RF-04, RF-27, RF-34: obtenerProducto trae el detalle y lotes`
- ✅ `api/tests/test_consultas.py` · `test_detalle_del_producto_de_control`

### RF-05 · Consultar información histórica de rotación, ventas y merma.

- ✅ `app/test/modelos/modelos_test.dart` · `RF-05: Historial lee los días, con stock en null`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Navegación RF-03, RF-05: tocar una fila abre el detalle y de ahí el historial`
- ✅ `app/test/pantallas/pantalla_historial_test.dart` · `RF-05: muestra el gráfico, los totales y la lista de días`
- ✅ `app/test/pantallas/pantalla_historial_test.dart` · `RF-05: parseo del historial con MockClient (últimos 30 días)`
- ✅ `app/test/pantallas/pantalla_historial_test.dart` · `RF-05: sin días, avisa que no hay movimientos`
- ✅ `app/test/pantallas/pantalla_historial_test.dart` · `RF-05: tocar un día del gráfico muestra sus valores`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-05: obtenerHistorial envía las fechas en formato AAAA-MM-DD`
- ✅ `app/test/widgets/grafico_historial_test.dart` · `RF-05: decimales de los números del eje`
- ✅ `app/test/widgets/grafico_historial_test.dart` · `RF-05: el toque se traduce al día correcto`
- ✅ `app/test/widgets/grafico_historial_test.dart` · `RF-05: fechas del eje sin superponerse, con la primera y la última`
- ✅ `app/test/widgets/grafico_historial_test.dart` · `RF-05: la escala del eje se redondea a un número redondo`
- ✅ `api/tests/test_consultas.py` · `test_historial_de_producto_con_varios_lotes_no_duplica_ventas`
- ✅ `api/tests/test_consultas.py` · `test_historial_del_producto`

### RF-06 · Extraer los datos de stock desde las fuentes definidas.

- ✅ `datos/tests/test_extraccion.py` · `test_archivo_vacio`
- ✅ `datos/tests/test_extraccion.py` · `test_csv_con_coma_y_latin1`
- ✅ `datos/tests/test_extraccion.py` · `test_csv_punto_y_coma_conserva_todas_las_filas`
- ✅ `datos/tests/test_extraccion.py` · `test_detecta_tipo_por_nombre`
- ✅ `datos/tests/test_extraccion.py` · `test_excel_y_filas_en_blanco`
- ✅ `datos/tests/test_extraccion.py` · `test_faltan_columnas_obligatorias`
- ✅ `datos/tests/test_extraccion.py` · `test_orden_de_carga`
- ✅ `datos/tests/test_integracion.py` · `test_staging_tiene_las_mismas_filas_que_la_fuente`
- ✅ `datos/tests/test_integracion_lotes.py` · `test_archivo_sin_columna_lote` — Si la sucursal exporta solo el total por producto, cada vencimiento se trata como un lote.

### RF-07 · Extraer los datos de ventas para calcular la rotación.

- ✅ `datos/tests/test_extraccion.py` · `test_archivo_vacio`
- ✅ `datos/tests/test_extraccion.py` · `test_csv_con_coma_y_latin1`
- ✅ `datos/tests/test_extraccion.py` · `test_csv_punto_y_coma_conserva_todas_las_filas`
- ✅ `datos/tests/test_extraccion.py` · `test_detecta_tipo_por_nombre`
- ✅ `datos/tests/test_extraccion.py` · `test_excel_y_filas_en_blanco`
- ✅ `datos/tests/test_extraccion.py` · `test_faltan_columnas_obligatorias`
- ✅ `datos/tests/test_extraccion.py` · `test_orden_de_carga`
- ✅ `datos/tests/test_integracion.py` · `test_ventas_asociadas_a_producto_y_fecha_por_periodo`

### RF-08 · Extraer los registros históricos de merma y retiros.

- ✅ `datos/tests/test_extraccion.py` · `test_archivo_vacio`
- ✅ `datos/tests/test_extraccion.py` · `test_csv_con_coma_y_latin1`
- ✅ `datos/tests/test_extraccion.py` · `test_csv_punto_y_coma_conserva_todas_las_filas`
- ✅ `datos/tests/test_extraccion.py` · `test_detecta_tipo_por_nombre`
- ✅ `datos/tests/test_extraccion.py` · `test_excel_y_filas_en_blanco`
- ✅ `datos/tests/test_extraccion.py` · `test_faltan_columnas_obligatorias`
- ✅ `datos/tests/test_extraccion.py` · `test_orden_de_carga`
- ✅ `datos/tests/test_integracion.py` · `test_merma_por_producto_categoria_y_periodo`
- ✅ `datos/tests/test_integracion.py` · `test_merma_valorizada`

### RF-09 · Incorporar los calendarios de retiro por categoría.

- ✅ `datos/tests/test_integracion.py` · `test_categoria_con_criterio_de_retiro_consultable`

### RF-10 · Validar la calidad de los datos durante la carga.

- ✅ `datos/tests/test_integracion.py` · `test_archivo_con_columnas_faltantes_queda_en_bitacora`
- ✅ `datos/tests/test_integracion.py` · `test_rechaza_exactamente_los_errores_inyectados`
- ✅ `datos/tests/test_validacion.py` · `test_calendario_rango_de_dias`
- ✅ `datos/tests/test_validacion.py` · `test_clave_duplicada_con_valores_distintos_rechaza_todas`
- ✅ `datos/tests/test_validacion.py` · `test_columnas_opcionales_ausentes`
- ✅ `datos/tests/test_validacion.py` · `test_duplicado_exacto_conserva_el_primero`
- ✅ `datos/tests/test_validacion.py` · `test_fechas_invalidas_y_futuras`
- ✅ `datos/tests/test_validacion.py` · `test_fila_correcta_pasa_y_queda_tipada`
- ✅ `datos/tests/test_validacion.py` · `test_formatos_distintos_se_estandarizan`
- ✅ `datos/tests/test_validacion.py` · `test_merma_motivo_opcional_sinonimos_y_desconocido`
- ✅ `datos/tests/test_validacion.py` · `test_negativos_y_no_numericos`
- ✅ `datos/tests/test_validacion.py` · `test_nulos_obligatorios_se_rechazan`
- ✅ `datos/tests/test_validacion.py` · `test_productos_calendario_invalido[cambios0-dias_anticipacion fuera de rango]`
- ✅ `datos/tests/test_validacion.py` · `test_productos_calendario_invalido[cambios1-EAN con formato inv\xe1lido]`
- ✅ `datos/tests/test_validacion.py` · `test_productos_calendario_invalido[cambios2-origen desconocido]`
- ✅ `datos/tests/test_validacion.py` · `test_productos_calendario_invalido[cambios3-origen_dias informado sin dias_anticipacion]`
- ✅ `datos/tests/test_validacion.py` · `test_productos_categoria_y_unidad`
- ✅ `datos/tests/test_validacion.py` · `test_productos_con_calendario_propio`
- ✅ `datos/tests/test_validacion.py` · `test_rechazo_guarda_los_datos_originales`
- ✅ `datos/tests/test_validacion.py` · `test_sku_inexistente`
- ✅ `datos/tests/test_validacion.py` · `test_vencimiento_obligatorio_solo_con_stock`

### RF-11 · Transformar y estandarizar los datos.

- ✅ `datos/tests/test_integracion.py` · `test_valores_estandarizados_llegan_al_dw`
- ✅ `datos/tests/test_integracion_lotes.py` · `test_lote_estandarizado`
- ✅ `datos/tests/test_normalizacion.py` · `test_categorias[ L\xc1CTEOS -lacteos]`
- ✅ `datos/tests/test_normalizacion.py` · `test_categorias[FYV-frutas_verduras]`
- ✅ `datos/tests/test_normalizacion.py` · `test_categorias[Frutas y verduras-frutas_verduras]`
- ✅ `datos/tests/test_normalizacion.py` · `test_categorias[L\xe1cteos-lacteos]`
- ✅ `datos/tests/test_normalizacion.py` · `test_categorias[Panader\xeda-panaderia]`
- ✅ `datos/tests/test_normalizacion.py` · `test_categorias[Pescados y mariscos-pescados]`
- ✅ `datos/tests/test_normalizacion.py` · `test_encabezados_con_alias`
- ✅ `datos/tests/test_normalizacion.py` · `test_fechas_en_varios_formatos[05-10-2026]`
- ✅ `datos/tests/test_normalizacion.py` · `test_fechas_en_varios_formatos[05.10.2026]`
- ✅ `datos/tests/test_normalizacion.py` · `test_fechas_en_varios_formatos[05/10/2026]`
- ✅ `datos/tests/test_normalizacion.py` · `test_fechas_en_varios_formatos[2026-10-05 00:00:00]`
- ✅ `datos/tests/test_normalizacion.py` · `test_fechas_en_varios_formatos[2026-10-05]`
- ✅ `datos/tests/test_normalizacion.py` · `test_fechas_en_varios_formatos[2026/10/05]`
- ✅ `datos/tests/test_normalizacion.py` · `test_fechas_invalidas[10/2026]`
- ✅ `datos/tests/test_normalizacion.py` · `test_fechas_invalidas[2026-02-30]`
- ✅ `datos/tests/test_normalizacion.py` · `test_fechas_invalidas[31/09/2026]`
- ✅ `datos/tests/test_normalizacion.py` · `test_fechas_invalidas[ayer]`
- ✅ `datos/tests/test_normalizacion.py` · `test_motivos[Da\xf1ado-dano_manipulacion]`
- ✅ `datos/tests/test_normalizacion.py` · `test_motivos[Retiro por calendario-retiro_calendario]`
- ✅ `datos/tests/test_normalizacion.py` · `test_motivos[VENCIDO-vencimiento]`
- ✅ `datos/tests/test_normalizacion.py` · `test_motivos[deterioro-deterioro]`
- ✅ `datos/tests/test_normalizacion.py` · `test_numero_invalido[1,2,3]`
- ✅ `datos/tests/test_normalizacion.py` · `test_numero_invalido[doce]`
- ✅ `datos/tests/test_normalizacion.py` · `test_numero_invalido[inf]`
- ✅ `datos/tests/test_normalizacion.py` · `test_numero_invalido[nan]`
- ✅ `datos/tests/test_normalizacion.py` · `test_numeros_formato_chileno[ 7 -7.0]`
- ✅ `datos/tests/test_normalizacion.py` · `test_numeros_formato_chileno[-3--3.0]`
- ✅ `datos/tests/test_normalizacion.py` · `test_numeros_formato_chileno[1.234,5-1234.5]`
- ✅ `datos/tests/test_normalizacion.py` · `test_numeros_formato_chileno[12,5-12.5]`
- ✅ `datos/tests/test_normalizacion.py` · `test_numeros_formato_chileno[12-12.0]`
- ✅ `datos/tests/test_normalizacion.py` · `test_numeros_formato_chileno[12.5-12.5]`
- ✅ `datos/tests/test_normalizacion.py` · `test_sku_invalido[#$%&]`
- ✅ `datos/tests/test_normalizacion.py` · `test_sku_invalido[12]`
- ✅ `datos/tests/test_normalizacion.py` · `test_sku_invalido[xxxxxxxxxxxxxxxxxxxxxxxxx]`
- ✅ `datos/tests/test_normalizacion.py` · `test_sku_se_estandariza[  20010001 -20010001]`
- ✅ `datos/tests/test_normalizacion.py` · `test_sku_se_estandariza[2001 0001-20010001]`
- ✅ `datos/tests/test_normalizacion.py` · `test_sku_se_estandariza[20010001-20010001]`
- ✅ `datos/tests/test_normalizacion.py` · `test_sku_se_estandariza[20010001.0-20010001]`
- ✅ `datos/tests/test_normalizacion.py` · `test_sku_se_estandariza[ab-123-AB-123]`
- ✅ `datos/tests/test_validacion.py` · `test_calendario_rango_de_dias`
- ✅ `datos/tests/test_validacion.py` · `test_clave_duplicada_con_valores_distintos_rechaza_todas`
- ✅ `datos/tests/test_validacion.py` · `test_columnas_opcionales_ausentes`
- ✅ `datos/tests/test_validacion.py` · `test_duplicado_exacto_conserva_el_primero`
- ✅ `datos/tests/test_validacion.py` · `test_fechas_invalidas_y_futuras`
- ✅ `datos/tests/test_validacion.py` · `test_fila_correcta_pasa_y_queda_tipada`
- ✅ `datos/tests/test_validacion.py` · `test_formatos_distintos_se_estandarizan`
- ✅ `datos/tests/test_validacion.py` · `test_merma_motivo_opcional_sinonimos_y_desconocido`
- ✅ `datos/tests/test_validacion.py` · `test_negativos_y_no_numericos`
- ✅ `datos/tests/test_validacion.py` · `test_nulos_obligatorios_se_rechazan`
- ✅ `datos/tests/test_validacion.py` · `test_productos_calendario_invalido[cambios0-dias_anticipacion fuera de rango]`
- ✅ `datos/tests/test_validacion.py` · `test_productos_calendario_invalido[cambios1-EAN con formato inv\xe1lido]`
- ✅ `datos/tests/test_validacion.py` · `test_productos_calendario_invalido[cambios2-origen desconocido]`
- ✅ `datos/tests/test_validacion.py` · `test_productos_calendario_invalido[cambios3-origen_dias informado sin dias_anticipacion]`
- ✅ `datos/tests/test_validacion.py` · `test_productos_categoria_y_unidad`
- ✅ `datos/tests/test_validacion.py` · `test_productos_con_calendario_propio`
- ✅ `datos/tests/test_validacion.py` · `test_rechazo_guarda_los_datos_originales`
- ✅ `datos/tests/test_validacion.py` · `test_sku_inexistente`
- ✅ `datos/tests/test_validacion.py` · `test_vencimiento_obligatorio_solo_con_stock`

### RF-12 · Registrar una bitácora de cada ejecución del ETL.

- ✅ `datos/tests/test_integracion.py` · `test_archivo_con_columnas_faltantes_queda_en_bitacora`
- ✅ `datos/tests/test_integracion.py` · `test_bitacora_registra_la_ejecucion`

### RF-13 · Carga manual y programada, solo con datos nuevos.

- ✅ `datos/tests/test_integracion.py` · `test_archivo_nuevo_con_filas_repetidas_solo_agrega_lo_nuevo`
- ✅ `datos/tests/test_integracion.py` · `test_repetir_la_carga_no_duplica`
- ✅ `datos/tests/test_operacion.py` · `test_etl_diario_no_sube_archivos` — Los archivos generados tienen SKU reales: nunca se suben como artefactos.
- ✅ `datos/tests/test_operacion.py` · `test_etl_diario_sin_inputs_hace_la_carga_diaria`
- ✅ `datos/tests/test_operacion.py` · `test_flujos_por_workflow_dispatch_sin_schedule[disponibilidad.yml]` — Los schedule de GitHub no se activan en el repo: cron-job.org dispara workflow_dispatch sin inputs.
- ✅ `datos/tests/test_operacion.py` · `test_flujos_por_workflow_dispatch_sin_schedule[etl_diario.yml]` — Los schedule de GitHub no se activan en el repo: cron-job.org dispara workflow_dispatch sin inputs.
- ✅ `datos/tests/test_operacion.py` · `test_flujos_por_workflow_dispatch_sin_schedule[respaldo.yml]` — Los schedule de GitHub no se activan en el repo: cron-job.org dispara workflow_dispatch sin inputs.
- ✅ `datos/tests/test_programado.py` · `test_dias_pendientes_hasta_ayer[ultimo0-hoy0-esperados0]`
- ✅ `datos/tests/test_programado.py` · `test_dias_pendientes_hasta_ayer[ultimo1-hoy1-esperados1]`
- ✅ `datos/tests/test_programado.py` · `test_dias_pendientes_hasta_ayer[ultimo2-hoy2-esperados2]`
- ✅ `datos/tests/test_programado.py` · `test_dias_pendientes_hasta_ayer[ultimo3-hoy3-esperados3]`
- ✅ `datos/tests/test_programado.py` · `test_dias_pendientes_hasta_ayer[ultimo4-hoy4-esperados4]`
- ✅ `datos/tests/test_programado.py` · `test_ponerse_al_dia_carga_los_pendientes_y_notifica_solo_hoy`
- ✅ `datos/tests/test_programado.py` · `test_ponerse_al_dia_sin_notificaciones`
- ✅ `datos/tests/test_programado.py` · `test_solo_notifica_el_dia_actual`

### RF-14 · Almacenar los datos en un modelo dimensional.

- ✅ `datos/tests/test_exportar_modelo.py` · `test_app_tiene_descripcion_en_cada_tabla_y_columna` — 13_comentarios_app.sql completa las descripciones que erwin y el diccionario muestran.
- ✅ `datos/tests/test_exportar_modelo.py` · `test_check_simple[CHECK ((((unidades_vendibles + ur) = stock)))-((((unidades_vendibles + ur) = stock)))]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_check_simple[CHECK (((accion)::text IS DISTINCT FROM 'x'::text) OR (COALESCE(u, (0)::numeric) = (0)::numeric))-None]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_check_simple[CHECK (((dia >= 1) AND (dia <= 31)))-((dia BETWEEN 1 AND 31))]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_check_simple[CHECK (((fecha_vencimiento_key IS NULL) = (dhr IS NULL)))-None]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_check_simple[CHECK (((sku)::text ~ '^[0-9]+$'::text))-None]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_check_simple[CHECK ((es_fin_de_semana = (dia_semana = ANY (ARRAY[6, 7]))))-None]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_check_simple[definicion1-((origen IN ('real', 'simulado')))]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_ddl_generico_para_erwin_73`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_dw_tiene_14_relaciones_internas_y_ejecucion_id_no_es_foranea`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_exporta_app_con_relaciones_entre_esquemas`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_exporta_auxiliares_aparte`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_exporta_todas_las_tablas_y_restricciones`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_expresiones_legibles[CHECK (((dia >= 1) AND (dia <= 31)))-CHECK ((dia BETWEEN 1 AND 31))]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_expresiones_legibles[CHECK ((stock >= (0)::numeric))-CHECK ((stock >= 0))]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_expresiones_legibles[CHECK ((unidad_medida = ANY (ARRAY['UN'::bpchar, 'KG'::bpchar])))-CHECK ((unidad_medida IN ('UN', 'KG')))]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_expresiones_legibles[entrada3-CHECK (((origen) IN ('real', 'simulado')))]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_readme_documenta_restricciones_del_ddl_generico` — El README del modelo lista los nombres originales de las restricciones, la regla ON DELETE
- ✅ `datos/tests/test_exportar_modelo.py` · `test_tipo_sin_equivalencia_falla`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_tipos_genericos[boolean-boolean]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_tipos_genericos[char(64)-char(64)]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_tipos_genericos[jsonb-varchar(4000)]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_tipos_genericos[numeric(12,3)-numeric(12,3)]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_tipos_genericos[text-varchar(4000)]`
- ✅ `datos/tests/test_exportar_modelo.py` · `test_tipos_genericos[timestamp with time zone-timestamp]`
- ✅ `datos/tests/test_integracion.py` · `test_esquema_es_idempotente`
- ✅ `datos/tests/test_integracion_lotes.py` · `test_integracion_entre_hechos_conserva_los_totales` — La vista producto × día suma cada hecho por separado: ningún total cambia al cruzarlos.
- ✅ `datos/tests/test_modelo_dw.py` · `test_dim_tiempo_cumple_dos_roles`
- ✅ `datos/tests/test_modelo_dw.py` · `test_dw_es_autocontenido` — Ninguna llave foránea del esquema dw apunta a otro esquema.
- ✅ `datos/tests/test_modelo_dw.py` · `test_llaves_primarias_de_los_hechos`
- ✅ `datos/tests/test_modelo_dw.py` · `test_registro_de_riesgo_valido`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_coherencia_del_indice[valores0-ck_riesgo_nivel]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_coherencia_del_indice[valores1-ck_riesgo_ur]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_coherencia_del_indice[valores2-ck_riesgo_dc]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_coherencia_del_indice[valores3-ck_riesgo_ir]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_coherencia_del_indice[valores4-ck_riesgo_lotes]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[INSERT INTO dw.hechos_ventas (fecha_key, producto_key, unidades) VALUES (20261026, 1, -3)-ck_ventas_unidades]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql0-ck_inventario_stock]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql1-ck_inventario_vencimiento]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql10-ck_dim_tiempo_fin_semana]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql2-ck_inventario_lote]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql3-fk_inventario_producto]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql4-fk_inventario_tiempo]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql5-ck_riesgo_lote_cuadre]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql7-ck_dim_producto_sku]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql8-ck_dim_producto_unidad]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql9-ck_dim_tiempo_key]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_todas_las_restricciones_tienen_nombre_estandar`
- ✅ `datos/tests/test_modelo_dw.py` · `test_todas_las_tablas_y_columnas_estan_documentadas`

### RF-15 · Dimensión de productos con su categoría y características.

- ✅ `datos/tests/test_integracion.py` · `test_categoria_con_criterio_de_retiro_consultable`
- ✅ `datos/tests/test_integracion.py` · `test_valores_estandarizados_llegan_al_dw`

### RF-16 · Dimensión de tiempo por día, semana, mes y año.

- ✅ `datos/tests/test_integracion.py` · `test_dimension_tiempo_permite_agrupar`

### RF-17 · Stock diario en una tabla de hechos de inventario.

- ✅ `datos/tests/test_integracion_lotes.py` · `test_archivo_sin_columna_lote` — Si la sucursal exporta solo el total por producto, cada vencimiento se trata como un lote.
- ✅ `datos/tests/test_integracion_lotes.py` · `test_inventario_guarda_cada_lote`

### RF-18 · Ventas y rotación en una tabla de hechos.

- ✅ `datos/tests/test_integracion.py` · `test_ventas_asociadas_a_producto_y_fecha_por_periodo`

### RF-19 · Historial de merma consultable por producto, categoría y período.

- ✅ `datos/tests/test_integracion.py` · `test_merma_por_producto_categoria_y_periodo`
- ✅ `datos/tests/test_integracion.py` · `test_merma_valorizada`

### RF-20 · Días hasta el vencimiento y hasta el retiro.

- ✅ `app/test/pantallas/base_mixta_test.dart` · `Modelos con los campos nuevos RF-20: el detalle lee el EAN, el criterio de retiro y su origen`
- ✅ `app/test/pantallas/base_mixta_test.dart` · `Pantalla de detalle RF-20: "¿Cómo se calcula?" muestra el criterio de retiro y su origen`
- ✅ `app/test/pantallas/base_mixta_test.dart` · `Textos RF-20: criterio de retiro con su origen`
- ✅ `datos/tests/test_base_mixta.py` · `test_calendario_por_producto_con_respaldo_del_area`
- ✅ `datos/tests/test_base_mixta.py` · `test_cambio_de_calendario_no_pisa_los_dias_propios`
- ✅ `datos/tests/test_base_mixta.py` · `test_controles_dan_los_resultados_del_informe`
- ✅ `api/tests/test_contrato_base_mixta.py` · `test_detalle_informa_el_criterio_de_retiro_y_su_origen`
- ✅ `datos/tests/test_generador_mixto.py` · `test_calendario_por_producto_con_respaldo_del_area`
- ✅ `datos/tests/test_generador_mixto.py` · `test_controles_llevan_sus_dias_explicitos` — Los controles conservan los días de lácteos del modo de prueba (3), aunque el área use otros.
- ✅ `datos/tests/test_indice.py` · `test_calculo_completo_del_ejemplo`
- ✅ `datos/tests/test_indice.py` · `test_dhr_aplica_anticipacion_de_la_categoria`
- ✅ `datos/tests/test_integracion.py` · `test_producto_de_control_coincide_con_el_calculo_manual`
- ✅ `datos/tests/test_integracion.py` · `test_recalcular_con_fecha_pasada`
- ✅ `datos/tests/test_validacion.py` · `test_productos_calendario_invalido[cambios0-dias_anticipacion fuera de rango]`
- ✅ `datos/tests/test_validacion.py` · `test_productos_calendario_invalido[cambios1-EAN con formato inv\xe1lido]`
- ✅ `datos/tests/test_validacion.py` · `test_productos_calendario_invalido[cambios2-origen desconocido]`
- ✅ `datos/tests/test_validacion.py` · `test_productos_calendario_invalido[cambios3-origen_dias informado sin dias_anticipacion]`
- ✅ `datos/tests/test_validacion.py` · `test_productos_con_calendario_propio`

### RF-21 · Venta promedio diaria en un período de n días.

- ✅ `app/test/pantallas/base_mixta_test.dart` · `Modelos con los campos nuevos RF-21: el listado lee el estado, los días de historial y el conteo sin historial`
- ✅ `app/test/pantallas/base_mixta_test.dart` · `Pantalla de detalle RF-21, RF-36: sin historial, la etiqueta gris en vez del nivel`
- ✅ `app/test/pantallas/base_mixta_test.dart` · `Pantalla de detalle RF-21: con cálculo parcial, la nota "Historial de 3 días"`
- ✅ `datos/tests/test_base_mixta.py` · `test_estados_parcial_y_sin_historial` — Se recalcula con fechas posteriores al último cierre: la ventana queda con menos días
- ✅ `datos/tests/test_base_mixta.py` · `test_historial_completo_en_la_carga_mixta`
- ✅ `api/tests/test_contrato_base_mixta.py` · `test_detalle_de_un_producto_sin_historial`
- ✅ `api/tests/test_contrato_base_mixta.py` · `test_listado_agrega_estado_y_dias_de_historial`
- ✅ `api/tests/test_contrato_base_mixta.py` · `test_sin_historial_fuera_del_listado_pero_contado`
- ✅ `datos/tests/test_indice.py` · `test_calculo_completo_del_ejemplo`
- ✅ `datos/tests/test_indice.py` · `test_dias_sin_ventas_cuentan_como_cero`
- ✅ `datos/tests/test_indice.py` · `test_historial_completo_da_el_mismo_resultado`
- ✅ `datos/tests/test_indice.py` · `test_historial_parcial_usa_los_dias_disponibles` — Producto con 3 días en sala: la VPD divide por 3, no por n = 7.
- ✅ `datos/tests/test_indice.py` · `test_sin_historial_no_tiene_indice_ni_nivel`
- ✅ `datos/tests/test_indice.py` · `test_sin_historial_va_al_final_del_listado`
- ✅ `datos/tests/test_indice.py` · `test_ventana_vpd_usa_solo_los_ultimos_n_dias`
- ✅ `datos/tests/test_indice.py` · `test_ventas_de_dias_sin_inventario_no_cuentan`
- ✅ `datos/tests/test_indice.py` · `test_vpd`
- ✅ `datos/tests/test_integracion.py` · `test_producto_de_control_coincide_con_el_calculo_manual`

### RF-22 · Días de cobertura.

- ✅ `datos/tests/test_indice.py` · `test_calculo_completo_del_ejemplo`
- ✅ `datos/tests/test_indice.py` · `test_ejemplo_del_informe` — stock 120, VPD 15, DHR 5 → UR = 45, IR = 0,375 (y DC = 8).
- ✅ `datos/tests/test_indice.py` · `test_sin_ventas_todo_en_riesgo_y_cobertura_indefinida`
- ✅ `datos/tests/test_integracion.py` · `test_producto_de_control_coincide_con_el_calculo_manual`

### RF-23 · Tasa histórica de merma por producto y categoría.

- ✅ `datos/tests/test_integracion.py` · `test_tasa_historica_de_merma`

### RF-24 · Unidades en riesgo e índice de riesgo.

- ✅ `datos/tests/test_base_mixta.py` · `test_controles_dan_los_resultados_del_informe`
- ✅ `api/tests/test_consultas.py` · `test_detalle_muestra_cada_lote_con_sus_unidades_a_retirar`
- ✅ `datos/tests/test_generador_mixto.py` · `test_controles_llevan_sus_dias_explicitos` — Los controles conservan los días de lácteos del modo de prueba (3), aunque el área use otros.
- ✅ `datos/tests/test_indice.py` · `test_calculo_completo_del_ejemplo`
- ✅ `datos/tests/test_indice.py` · `test_dhr_vencido_deja_todo_el_stock_en_riesgo`
- ✅ `datos/tests/test_indice.py` · `test_ejemplo_del_informe` — stock 120, VPD 15, DHR 5 → UR = 45, IR = 0,375 (y DC = 8).
- ✅ `datos/tests/test_indice.py` · `test_fefo_la_demanda_va_primero_al_lote_que_vence_antes`
- ✅ `datos/tests/test_indice.py` · `test_fefo_lote_ya_vencido_no_absorbe_demanda`
- ✅ `datos/tests/test_indice.py` · `test_fefo_sin_ventas_todo_en_riesgo`
- ✅ `datos/tests/test_indice.py` · `test_fefo_un_lote_equivale_a_la_formula_del_informe`
- ✅ `datos/tests/test_indice.py` · `test_lotes_sin_stock_no_se_consideran`
- ✅ `datos/tests/test_indice.py` · `test_producto_con_dos_lotes_suma_el_riesgo_de_cada_lote`
- ✅ `datos/tests/test_indice.py` · `test_producto_sin_stock_ni_vencimiento`
- ✅ `datos/tests/test_indice.py` · `test_sin_riesgo_si_se_alcanza_a_vender`
- ✅ `datos/tests/test_indice.py` · `test_sin_separar_lotes_el_riesgo_se_sobreestima` — Con un solo vencimiento (el más próximo) el mismo producto parece de riesgo alto.
- ✅ `datos/tests/test_indice.py` · `test_sin_ventas_todo_en_riesgo_y_cobertura_indefinida`
- ✅ `datos/tests/test_indice.py` · `test_stock_cero_no_tiene_riesgo`
- ✅ `datos/tests/test_integracion.py` · `test_producto_de_control_coincide_con_el_calculo_manual`
- ✅ `datos/tests/test_integracion.py` · `test_todos_los_productos_tienen_indice_entre_0_y_1`
- ✅ `datos/tests/test_integracion_lotes.py` · `test_control_fefo_por_lote`
- ✅ `datos/tests/test_integracion_lotes.py` · `test_riesgo_del_producto_cuadra_con_sus_lotes`
- ✅ `datos/tests/test_programado.py` · `test_ponerse_al_dia_carga_los_pendientes_y_notifica_solo_hoy`

### RF-25 · Período n de la VPD configurable por categoría.

- ✅ `datos/tests/test_indice.py` · `test_cambiar_n_de_la_categoria_recalcula_la_vpd`
- ✅ `datos/tests/test_integracion.py` · `test_cambio_de_n_recalcula_la_vpd`

### RF-26 · Clasificación bajo, medio o alto con umbrales configurables.

- ✅ `datos/tests/test_indice.py` · `test_calculo_completo_del_ejemplo`
- ✅ `datos/tests/test_indice.py` · `test_cambiar_umbral_cambia_la_clasificacion`
- ✅ `datos/tests/test_indice.py` · `test_clasificacion_por_umbrales[0-bajo]`
- ✅ `datos/tests/test_indice.py` · `test_clasificacion_por_umbrales[0.249-bajo]`
- ✅ `datos/tests/test_indice.py` · `test_clasificacion_por_umbrales[0.25-medio]`
- ✅ `datos/tests/test_indice.py` · `test_clasificacion_por_umbrales[0.375-medio]`
- ✅ `datos/tests/test_indice.py` · `test_clasificacion_por_umbrales[0.5-alto]`
- ✅ `datos/tests/test_indice.py` · `test_clasificacion_por_umbrales[1-alto]`
- ✅ `datos/tests/test_indice.py` · `test_umbrales_incoherentes[0-0.5]`
- ✅ `datos/tests/test_indice.py` · `test_umbrales_incoherentes[0.2-1.2]`
- ✅ `datos/tests/test_indice.py` · `test_umbrales_incoherentes[0.5-0.5]`
- ✅ `datos/tests/test_indice.py` · `test_umbrales_incoherentes[0.6-0.4]`
- ✅ `datos/tests/test_integracion.py` · `test_cambio_de_umbral_cambia_la_clasificacion_y_las_alertas`
- ✅ `datos/tests/test_integracion.py` · `test_todos_los_productos_tienen_indice_entre_0_y_1`

### RF-27 · Mostrar las variables que explican el índice.

- ✅ `app/test/modelos/modelos_test.dart` · `DetalleProducto RF-03, RF-04, RF-27, RF-34: lee indicadores y lotes del 20999998`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Pantalla de detalle RF-03, RF-04, RF-27: qué hacer y por qué, en lenguaje simple y sin siglas`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Pantalla de detalle RF-03, RF-27: el 20999999 muestra 45 u. en riesgo, 38 % del stock y riesgo medio`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Parseo del detalle con MockClient RF-03, RF-04, RF-27, RF-34: lee todos los campos del 20999998`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-03, RF-04, RF-27, RF-34: obtenerProducto trae el detalle y lotes`
- ✅ `app/test/utilidades/lenguaje_test.dart` · `Indicadores sin siglas RF-27: venta diaria, días para el retiro, cobertura y unidades`
- ✅ `api/tests/test_consultas.py` · `test_detalle_del_producto_de_control`
- ✅ `api/tests/test_consultas.py` · `test_detalle_muestra_cada_lote_con_sus_unidades_a_retirar`
- ✅ `datos/tests/test_indice.py` · `test_producto_con_dos_lotes_suma_el_riesgo_de_cada_lote`
- ✅ `datos/tests/test_integracion_lotes.py` · `test_control_fefo_por_lote`

### RF-29 · Listado de productos en riesgo ordenado de mayor a menor índice.

- ✅ `app/test/modelos/modelos_test.dart` · `ListadoRiesgo RF-29: lee el listado con nivel, DHR, UR e IR`
- ✅ `app/test/pantallas/pantalla_listado_test.dart` · `RF-29: agrupa por cuándo actuar y muestra la acción de cada producto`
- ✅ `app/test/pantallas/pantalla_listado_test.dart` · `RF-29: con más productos, cada sección en su orden y los de más unidades primero`
- ✅ `app/test/pantallas/pantalla_listado_test.dart` · `RF-29: la fecha del cálculo y la leyenda están en el ícono de información`
- ✅ `app/test/pantallas/pantalla_listado_test.dart` · `RF-29: los chips muestran el conteo y filtran por nivel`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-29: obtenerRiesgo arma los filtros y conserva el orden por IR`
- ✅ `app/test/utilidades/formato_test.dart` · `RF-29: texto de retiro según DHR`
- ✅ `app/test/utilidades/lenguaje_test.dart` · `Frase de acción RF-29: dice qué hacer, cuántas unidades y para cuándo`
- ✅ `app/test/utilidades/lenguaje_test.dart` · `Urgencia por días hasta el retiro RF-29: agrupa en orden de urgencia y, dentro de cada sección, primero los de más unidades en riesgo`
- ✅ `app/test/utilidades/lenguaje_test.dart` · `Urgencia por días hasta el retiro RF-29: cada rango cae en su sección`
- ✅ `app/test/utilidades/lenguaje_test.dart` · `Urgencia por días hasta el retiro RF-29: no incluye secciones vacías`
- ✅ `api/tests/test_consultas.py` · `test_filtros_del_listado`
- ✅ `api/tests/test_consultas.py` · `test_listado_ordenado_de_mayor_a_menor_indice`
- ✅ `api/tests/test_contrato_base_mixta.py` · `test_listado_agrega_estado_y_dias_de_historial`
- ✅ `datos/tests/test_indice.py` · `test_ordena_de_mayor_a_menor_indice`
- ✅ `datos/tests/test_indice.py` · `test_sin_historial_va_al_final_del_listado`

### RF-34 · Ver el detalle de un producto desde cualquier reporte.

- ✅ `app/test/modelos/modelos_test.dart` · `DetalleProducto RF-03, RF-04, RF-27, RF-34: lee indicadores y lotes del 20999998`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Pantalla de detalle RF-34: los lotes son tarjetas; LC-A con 10 a retirar (resaltado) y LC-B sin nada que retirar`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Parseo del detalle con MockClient RF-03, RF-04, RF-27, RF-34: lee todos los campos del 20999998`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-03, RF-04, RF-27, RF-34: obtenerProducto trae el detalle y lotes`
- ✅ `api/tests/test_consultas.py` · `test_detalle_del_producto_de_control`
- ✅ `api/tests/test_consultas.py` · `test_detalle_muestra_cada_lote_con_sus_unidades_a_retirar`
- ✅ `api/tests/test_contrato_base_mixta.py` · `test_detalle_de_un_producto_sin_historial`
- ✅ `api/tests/test_contrato_base_mixta.py` · `test_detalle_informa_el_criterio_de_retiro_y_su_origen`

### RF-36 · Alertas en la aplicación para productos de riesgo alto.

- ✅ `app/test/modelos/modelos_test.dart` · `RF-36: Alerta lee su estado`
- ✅ `app/test/pantallas/base_mixta_test.dart` · `Listado RF-36: avisa cuántos productos sin historial no aparecen`
- ✅ `app/test/pantallas/base_mixta_test.dart` · `Pantalla de detalle RF-21, RF-36: sin historial, la etiqueta gris en vez del nivel`
- ✅ `app/test/pantallas/base_mixta_test.dart` · `Textos RF-36: aviso de productos sin historial, en singular y plural`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Listo" con el formulario prellenado (RF-39) RF-36: si el PATCH falla, avisa y la alerta sigue por hacer`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Vista" automática (RF-36) RF-36: el operativo abre el detalle desde la alerta y queda vista`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Vista" automática (RF-36) RF-36: si falla la marca de vista, no se avisa`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Vista" automática (RF-36) RF-36: si la abre la jefatura o el administrador, no se marca`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Vista" automática (RF-36) RF-36: una alerta ya vista no se vuelve a marcar`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Lista de tareas RF-36, RF-39: primero las de la jefatura (la más reciente arriba) y después las automáticas por días para el retiro`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Lista de tareas RF-36: cada alerta dice qué hacer en una frase, con los datos actuales del listado`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Lista de tareas RF-36: sin nada por hacer lo dice, y las hechas siguen disponibles`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Número de la barra inferior RF-36: baja después de "Listo" y desaparece en cero`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Número de la barra inferior RF-36: cuenta las pendientes y las vistas desde que se abre la app`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Número de la barra inferior RF-36: se actualiza al volver a la pestaña de alertas`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `RF-36, RF-03: tocar una alerta abre el detalle del producto`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `RF-36: deslizar hacia abajo recarga la lista`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `RF-36: sin alertas muestra un mensaje claro`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-36: marcarRevisada envía PATCH con JSON`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-36: obtenerAlertas filtra por estado`
- ✅ `datos/tests/test_areas_alertas.py` · `test_etl_actualiza_la_automatica_de_hoy_con_instruccion` — Si la automática de hoy recibió una instrucción, el ETL del mismo día actualiza su IR y UR.
- ✅ `datos/tests/test_areas_alertas.py` · `test_etl_no_borra_alertas_con_instruccion` — Al bajar el riesgo, el ETL borra las automáticas sin instrucción pero conserva las instruidas.
- ✅ `datos/tests/test_areas_alertas.py` · `test_etl_no_crea_automatica_si_hay_alerta_de_jefatura_de_hoy` — Una alerta de la jefatura de hoy sin atender evita la automática del mismo producto.
- ✅ `datos/tests/test_areas_alertas.py` · `test_etl_no_crea_automatica_si_hay_instruccion_de_un_dia_anterior` — Una instrucción de un día anterior sin atender evita la automática; al atenderla, vuelve a crearse.
- ✅ `datos/tests/test_base_mixta.py` · `test_estados_parcial_y_sin_historial` — Se recalcula con fechas posteriores al último cierre: la ventana queda con menos días
- ✅ `api/tests/test_consultas.py` · `test_alertas_coinciden_con_riesgo_alto`
- ✅ `api/tests/test_consultas.py` · `test_marcar_alerta_como_atendida`
- ✅ `api/tests/test_contrato_base_mixta.py` · `test_sin_historial_fuera_del_listado_pero_contado`
- ✅ `datos/tests/test_indice.py` · `test_sin_historial_no_tiene_indice_ni_nivel`
- ✅ `datos/tests/test_integracion.py` · `test_alertas_solo_para_riesgo_alto`
- ✅ `datos/tests/test_integracion.py` · `test_cambio_de_umbral_cambia_la_clasificacion_y_las_alertas`
- ✅ `datos/tests/test_notificaciones.py` · `test_carga_notifica_una_vez_por_area` — La carga envía una notificación por área con alertas automáticas nuevas, con su cantidad;

**Verificación manual del 07-12-2026: Prueba de punta a punta de una alerta atendida.** Página web (jefatura), teléfono real Redmi 15 con el usuario operativo lacteos1 (área Lácteos), API de Render y base de datos en Supabase.

| Caso | Resultado | Evidencia |
|---|---|---|
| 1. Envío de la instrucción (18:27) | La jefatura envía desde la página web una alerta «revisar» del Yogur control (SKU 20999999) al área Lácteos. El producto ya tenía una alerta sin atender (alerta_id 5, creada el 03-12), así que la instrucción se agrega a esa alerta, sin duplicarla | [Prueba_1.jpg](../../docs/evidencias/e2e/Prueba_1.jpg), [Prueba_5.png](../../docs/evidencias/e2e/Prueba_5.png) |
| 2. Notificación en el teléfono | Llega la notificación de la instrucción al teléfono del operario de Lácteos (observado; sin captura) | — |
| 3. Alerta vista (18:30) | El operario lacteos1 abre la alerta y queda como vista: «Vista por Operario Lácteos, 07-12 18:30» | [Prueba_1.jpg](../../docs/evidencias/e2e/Prueba_1.jpg) |
| 4. Atención (18:32) | Con Listo registra un retiro de 6 u. con el comentario «Prueba E2E 07-12»; la alerta pasa a Hechas: «Hecha por Operario Lácteos: retiro de 6 u.» | [Prueba_2.jpg](../../docs/evidencias/e2e/Prueba_2.jpg), [Prueba_3.jpg](../../docs/evidencias/e2e/Prueba_3.jpg) |
| 5. Registro en la base de datos | En app.alerta, la fila alerta_id 5 queda con estado atendida, origen jefatura, instrucción revisar, accion retiro, unidades_accion 6 y comentario_atencion «Prueba E2E 07-12». Supabase muestra las horas en UTC: enviada_en 21:27 y actualizada_en 21:32 (18:27 y 18:32 en Chile) | [Prueba_4.png](../../docs/evidencias/e2e/Prueba_4.png), [Prueba_5.png](../../docs/evidencias/e2e/Prueba_5.png), [Prueba_6.png](../../docs/evidencias/e2e/Prueba_6.png) |

### RF-37 · Áreas por usuario: la jefatura o el administrador asigna a cada usuario una o más categorías.

- ✅ `app/test/estado/sesion_test.dart` · `Áreas del usuario (RF-37, RF-38) RF-37: /auth/yo trae las áreas nuevas y se guardan`
- ✅ `app/test/estado/sesion_test.dart` · `Áreas del usuario (RF-37, RF-38) RF-37: actualizarUsuario cambia y guarda solo al mismo usuario`
- ✅ `app/test/modelos/modelos_test.dart` · `Áreas y alertas de la jefatura RF-37, RF-38: texto de las áreas según el rol`
- ✅ `app/test/modelos/modelos_test.dart` · `Áreas y alertas de la jefatura RF-37: el usuario trae sus áreas y las conserva en aJson`
- ✅ `app/test/modelos/modelos_test.dart` · `Áreas y alertas de la jefatura RF-37: una sesión guardada antes de las áreas se lee sin áreas`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Alertas por área (RF-37, RF-38) RF-37, RF-38: el operativo de Carnes no tiene filtro ni "Áreas del personal", y ve sus áreas en el menú`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Alertas por área (RF-37, RF-38) RF-37: el administrador ve "Áreas del personal" en el menú`
- ✅ `app/test/pantallas/pantalla_areas_personal_test.dart` · `RF-37: "Todas" marca y desmarca todas las áreas`
- ✅ `app/test/pantallas/pantalla_areas_personal_test.dart` · `RF-37: cancelar no envía nada`
- ✅ `app/test/pantallas/pantalla_areas_personal_test.dart` · `RF-37: lista a cada usuario con su rol y sus áreas`
- ✅ `app/test/pantallas/pantalla_areas_personal_test.dart` · `RF-37: marcar áreas y guardar envía PUT y actualiza la fila`
- ✅ `app/test/pantallas/pantalla_areas_personal_test.dart` · `RF-37: si la API rechaza el cambio, avisa y la fila no cambia`
- ✅ `app/test/pantallas/pantalla_areas_personal_test.dart` · `RF-37: si la jefatura cambia sus propias áreas, la sesión las conoce`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Áreas y usuarios RF-37: asignarAreas hace PUT con los códigos`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Áreas y usuarios RF-37: el 422 por un área inexistente llega con su mensaje`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Áreas y usuarios RF-37: obtenerAreas lee la lista de áreas`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Áreas y usuarios RF-37: obtenerUsuarios lee los usuarios con sus áreas`
- ✅ `datos/tests/test_areas_alertas.py` · `test_area_de_la_alerta_es_la_categoria_del_producto` — Cada alerta pertenece a la categoría de su producto; cada usuario ve las de sus áreas.
- ✅ `api/tests/test_areas_alertas.py` · `test_asignar_areas_errores` — Código inexistente → 422 sin cambiar nada; usuario inexistente → 404; operativo → 403.
- ✅ `api/tests/test_areas_alertas.py` · `test_jefatura_asigna_areas` — PUT /usuarios/{id}/areas reemplaza las áreas y guarda quién las asignó.
- ✅ `api/tests/test_areas_alertas.py` · `test_jefatura_lista_usuarios_con_sus_areas` — La jefatura lista los usuarios con sus áreas; el operativo no puede.
- ✅ `api/tests/test_areas_alertas.py` · `test_listar_areas` — Cualquier usuario con sesión obtiene las áreas (categorías activas).
- ✅ `api/tests/test_areas_alertas.py` · `test_login_y_yo_incluyen_las_areas` — El inicio de sesión y GET /auth/yo devuelven las áreas del usuario.
- ✅ `datos/tests/test_areas_alertas.py` · `test_reaplicar_esquema_conserva_areas_y_alertas` — Los scripts son idempotentes: volver a aplicarlos no borra áreas ni instrucciones.
- ✅ `datos/tests/test_areas_alertas.py` · `test_reglas_de_las_areas` — No se repite un área, la categoría debe existir y las áreas se borran con el usuario.
- ✅ `datos/tests/test_areas_alertas.py` · `test_usuario_con_varias_areas` — Un usuario puede tener varias áreas y el operario omnicanal tiene las nueve.
- ✅ `api/tests/test_cli.py` · `test_asignar_areas_con_errores`
- ✅ `api/tests/test_cli.py` · `test_asignar_areas_desde_la_terminal` — asignar-areas acepta códigos separados por coma o "todas", y listar-usuarios las muestra.
- ✅ `datos/tests/test_reiniciar.py` · `test_reiniciar_dw_conserva_usuarios_y_umbrales` — reiniciar-dw conserva usuarios, áreas asignadas y umbrales, y borra el DW.

### RF-38 · El rol operativo solo ve las alertas y los productos de sus áreas.

- ✅ `app/test/estado/sesion_test.dart` · `Áreas del usuario (RF-37, RF-38) RF-38: sinAreas solo vale para el operativo`
- ✅ `app/test/modelos/modelos_test.dart` · `Áreas y alertas de la jefatura RF-37, RF-38: texto de las áreas según el rol`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Alertas por área (RF-37, RF-38) RF-37, RF-38: el operativo de Carnes no tiene filtro ni "Áreas del personal", y ve sus áreas en el menú`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Alertas por área (RF-37, RF-38) RF-38: con áreas y sin alertas, muestra el mensaje normal`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Alertas por área (RF-37, RF-38) RF-38: la jefatura y el administrador filtran por área`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Alertas por área (RF-37, RF-38) RF-38: un operativo sin áreas ve el aviso en el listado y en Alertas`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-38: obtenerAlertas filtra por área`
- ✅ `api/tests/test_areas_alertas.py` · `test_alertas_filtradas_por_area` — El operativo ve solo las alertas de sus áreas; la jefatura todas, y puede filtrar con ?area=.
- ✅ `api/tests/test_areas_alertas.py` · `test_busqueda_filtrada_por_area`
- ✅ `api/tests/test_areas_alertas.py` · `test_detalle_e_historial_solo_de_sus_areas` — Un operativo abre el detalle y el historial de los productos de sus áreas; los de otra
- ✅ `api/tests/test_areas_alertas.py` · `test_operativo_no_cambia_alertas_de_otra_area` — PATCH sobre una alerta de otra área responde 403 y no la modifica.
- ✅ `api/tests/test_areas_alertas.py` · `test_riesgo_filtrado_por_area` — El operativo recibe solo los productos de sus áreas, con el resumen contado igual.
- ✅ `api/tests/test_contrato_base_mixta.py` · `test_sin_historial_fuera_del_listado_pero_contado`

### RF-39 · Alertas enviadas por la jefatura con una instrucción (retirar, rebajar, reubicar o revisar) y registro de la acción al atenderlas.

- ✅ `app/test/estado/sesion_test.dart` · `Áreas del usuario (RF-37, RF-38) RF-39: avisarCambioAlertas sube la versión`
- ✅ `app/test/modelos/modelos_test.dart` · `Áreas y alertas de la jefatura RF-39: "sin_accion" de la API es AccionAlerta.sinAccion`
- ✅ `app/test/modelos/modelos_test.dart` · `Áreas y alertas de la jefatura RF-39: Alerta lee la acción registrada al atenderla`
- ✅ `app/test/modelos/modelos_test.dart` · `Áreas y alertas de la jefatura RF-39: Alerta lee la instrucción de la jefatura`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Listo" con el formulario prellenado (RF-39) RF-39: "Revisar" no marca acción ni unidades`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Listo" con el formulario prellenado (RF-39) RF-39: "Sin acción" oculta las unidades y no las envía`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Listo" con el formulario prellenado (RF-39) RF-39: automática con días por delante: sin acción marcada (puede convenir rebajar), pero con las unidades`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Listo" con el formulario prellenado (RF-39) RF-39: automática con retiro hoy: "Retiro" marcado y las unidades en riesgo; basta con confirmar`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Listo" con el formulario prellenado (RF-39) RF-39: cancelar el formulario no cambia la alerta`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Listo" con el formulario prellenado (RF-39) RF-39: en productos por kilo acepta decimales con coma`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Listo" con el formulario prellenado (RF-39) RF-39: instrucción con lote: la acción según la instrucción y las unidades a retirar de ese lote`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Listo" con el formulario prellenado (RF-39) RF-39: se pueden cambiar la acción, las unidades y agregar un comentario`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `"Listo" con el formulario prellenado (RF-39) RF-39: si no se puede leer el lote, usa las unidades del producto`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Lista de tareas RF-36, RF-39: primero las de la jefatura (la más reciente arriba) y después las automáticas por días para el retiro`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Lista de tareas RF-39: la instrucción de la jefatura va primero, con su comentario y quién la envió`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Lista de tareas RF-39: las hechas van abajo, plegadas, en gris con lo que se hizo`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Recarga después de enviar una alerta (RF-39) RF-39: abrir el detalle sin enviar no recarga las alertas`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Recarga después de enviar una alerta (RF-39) RF-39: al ir a la pestaña Alertas aparece la alerta enviada desde el listado`
- ✅ `app/test/pantallas/pantalla_alertas_test.dart` · `Recarga después de enviar una alerta (RF-39) RF-39: al volver del detalle abierto desde Alertas, la lista se recarga`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Enviar alerta al área (RF-39) RF-39: el personal de sala no ve el botón`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Enviar alerta al área (RF-39) RF-39: la instrucción es obligatoria; el lote no`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Enviar alerta al área (RF-39) RF-39: la jefatura envía la instrucción con lote y comentario`
- ✅ `app/test/pantallas/pantalla_detalle_test.dart` · `Enviar alerta al área (RF-39) RF-39: si la API rechaza el envío, el formulario sigue abierto con el mensaje`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-39: el 422 de la API llega con su mensaje`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-39: enviarAlerta hace POST con la instrucción`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-39: enviarAlerta sin lote ni comentario no los envía`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-39: marcarAtendida envía la acción, las unidades y el comentario`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RF-39: marcarAtendida sin unidades ni comentario no los envía`
- ✅ `app/test/utilidades/formato_test.dart` · `RF-39: lee números con coma decimal y punto de miles`
- ✅ `api/tests/test_areas_alertas.py` · `test_alertas_con_instruccion_de_dias_anteriores` — Por defecto se listan las del último cálculo más las instrucciones sin atender de días anteriores.
- ✅ `datos/tests/test_areas_alertas.py` · `test_area_de_la_alerta_es_la_categoria_del_producto` — Cada alerta pertenece a la categoría de su producto; cada usuario ve las de sus áreas.
- ✅ `api/tests/test_areas_alertas.py` · `test_atender_registra_la_accion` — Atendida exige la acción; se guardan acción, unidades y comentario, y se limpian al pasar a revisada.
- ✅ `api/tests/test_areas_alertas.py` · `test_enviar_alerta_errores` — Operativo → 403; SKU inexistente o sin cálculo → 404; lote inexistente o instrucción inválida → 422.
- ✅ `datos/tests/test_areas_alertas.py` · `test_enviar_alerta_valida_usuario_lote_y_producto` — Solo la jefatura o el administrador envían; el lote y el cálculo del producto deben existir.
- ✅ `datos/tests/test_areas_alertas.py` · `test_etl_actualiza_la_automatica_de_hoy_con_instruccion` — Si la automática de hoy recibió una instrucción, el ETL del mismo día actualiza su IR y UR.
- ✅ `datos/tests/test_areas_alertas.py` · `test_etl_no_borra_alertas_con_instruccion` — Al bajar el riesgo, el ETL borra las automáticas sin instrucción pero conserva las instruidas.
- ✅ `datos/tests/test_areas_alertas.py` · `test_etl_no_crea_automatica_si_hay_alerta_de_jefatura_de_hoy` — Una alerta de la jefatura de hoy sin atender evita la automática del mismo producto.
- ✅ `datos/tests/test_areas_alertas.py` · `test_etl_no_crea_automatica_si_hay_instruccion_de_un_dia_anterior` — Una instrucción de un día anterior sin atender evita la automática; al atenderla, vuelve a crearse.
- ✅ `datos/tests/test_areas_alertas.py` · `test_instruccion_crea_alerta_si_no_hay_sin_atender` — Sin alertas abiertas se crea una de la jefatura, aunque haya una automática atendida del mismo día.
- ✅ `datos/tests/test_areas_alertas.py` · `test_instruccion_se_agrega_a_la_alerta_sin_atender` — Si el producto tiene una alerta sin atender, la instrucción se agrega a ella y queda pendiente.
- ✅ `api/tests/test_areas_alertas.py` · `test_instruccion_sobre_alerta_automatica_revisada` — La instrucción se agrega a la alerta automática abierta, que vuelve a quedar pendiente.
- ✅ `api/tests/test_areas_alertas.py` · `test_jefatura_envia_alerta_nueva_y_agrega_instruccion` — Sin alerta abierta se crea una de la jefatura; un segundo envío se agrega a la misma.
- ✅ `datos/tests/test_areas_alertas.py` · `test_reaplicar_esquema_conserva_areas_y_alertas` — Los scripts son idempotentes: volver a aplicarlos no borra áreas ni instrucciones.
- ✅ `datos/tests/test_areas_alertas.py` · `test_registrar_la_atencion` — Al atender se guardan la acción, las unidades y el comentario.
- ✅ `datos/tests/test_areas_alertas.py` · `test_reglas_de_las_alertas[sql0-ck_alerta_origen]`
- ✅ `datos/tests/test_areas_alertas.py` · `test_reglas_de_las_alertas[sql1-ck_alerta_instruccion]`
- ✅ `datos/tests/test_areas_alertas.py` · `test_reglas_de_las_alertas[sql10-ck_alerta_sin_accion]`
- ✅ `datos/tests/test_areas_alertas.py` · `test_reglas_de_las_alertas[sql11-uq_alerta_automatica]`
- ✅ `datos/tests/test_areas_alertas.py` · `test_reglas_de_las_alertas[sql2-ck_alerta_envio]`
- ✅ `datos/tests/test_areas_alertas.py` · `test_reglas_de_las_alertas[sql3-fk_alerta_enviada_por]`
- ✅ `datos/tests/test_areas_alertas.py` · `test_reglas_de_las_alertas[sql4-ck_alerta_jefatura]`
- ✅ `datos/tests/test_areas_alertas.py` · `test_reglas_de_las_alertas[sql5-ck_alerta_lote]`
- ✅ `datos/tests/test_areas_alertas.py` · `test_reglas_de_las_alertas[sql6-ck_alerta_atencion]`
- ✅ `datos/tests/test_areas_alertas.py` · `test_reglas_de_las_alertas[sql7-ck_alerta_accion]`
- ✅ `datos/tests/test_areas_alertas.py` · `test_reglas_de_las_alertas[sql8-ck_alerta_unidades_accion]`
- ✅ `datos/tests/test_areas_alertas.py` · `test_reglas_de_las_alertas[sql9-ck_alerta_unidades_con_accion]`
- ✅ `api/tests/test_notificaciones.py` · `test_instruccion_se_notifica_al_tema_del_area` — Al enviar una instrucción, se notifica al tema del área del producto, sin datos sensibles.

**Verificación manual del 07-12-2026: Prueba de punta a punta de una alerta atendida.** Página web (jefatura), teléfono real Redmi 15 con el usuario operativo lacteos1 (área Lácteos), API de Render y base de datos en Supabase.

| Caso | Resultado | Evidencia |
|---|---|---|
| 1. Envío de la instrucción (18:27) | La jefatura envía desde la página web una alerta «revisar» del Yogur control (SKU 20999999) al área Lácteos. El producto ya tenía una alerta sin atender (alerta_id 5, creada el 03-12), así que la instrucción se agrega a esa alerta, sin duplicarla | [Prueba_1.jpg](../../docs/evidencias/e2e/Prueba_1.jpg), [Prueba_5.png](../../docs/evidencias/e2e/Prueba_5.png) |
| 2. Notificación en el teléfono | Llega la notificación de la instrucción al teléfono del operario de Lácteos (observado; sin captura) | — |
| 3. Alerta vista (18:30) | El operario lacteos1 abre la alerta y queda como vista: «Vista por Operario Lácteos, 07-12 18:30» | [Prueba_1.jpg](../../docs/evidencias/e2e/Prueba_1.jpg) |
| 4. Atención (18:32) | Con Listo registra un retiro de 6 u. con el comentario «Prueba E2E 07-12»; la alerta pasa a Hechas: «Hecha por Operario Lácteos: retiro de 6 u.» | [Prueba_2.jpg](../../docs/evidencias/e2e/Prueba_2.jpg), [Prueba_3.jpg](../../docs/evidencias/e2e/Prueba_3.jpg) |
| 5. Registro en la base de datos | En app.alerta, la fila alerta_id 5 queda con estado atendida, origen jefatura, instrucción revisar, accion retiro, unidades_accion 6 y comentario_atencion «Prueba E2E 07-12». Supabase muestra las horas en UTC: enviada_en 21:27 y actualizada_en 21:32 (18:27 y 18:32 en Chile) | [Prueba_4.png](../../docs/evidencias/e2e/Prueba_4.png), [Prueba_5.png](../../docs/evidencias/e2e/Prueba_5.png), [Prueba_6.png](../../docs/evidencias/e2e/Prueba_6.png) |

### RF-40 · Notificación push al personal de sala de las alertas de sus áreas (instrucciones de la jefatura, riesgo alto nuevo del ETL y avisos generales).

- ✅ `app/test/estado/sesion_notificaciones_test.dart` · `RF-40: al abrir la app, si le cambiaron las áreas, cambia los temas`
- ✅ `app/test/estado/sesion_notificaciones_test.dart` · `RF-40: el operativo se suscribe al iniciar sesión y se desuscribe al cerrarla`
- ✅ `app/test/estado/sesion_notificaciones_test.dart` · `RF-40: jefatura y administrador no se suscriben`
- ✅ `app/test/estado/sesion_notificaciones_test.dart` · `RF-40: si la sesión guardada venció, se desuscribe`
- ✅ `app/test/estado/sesion_notificaciones_test.dart` · `RF-40: si la sesión se cierra por un 401, se desuscribe`
- ✅ `app/test/pantallas/notificaciones_push_test.dart` · `RF-40: con la app abierta muestra un aviso, recarga las alertas y "Ver" abre Alertas`
- ✅ `app/test/pantallas/notificaciones_push_test.dart` · `RF-40: pide el permiso al operativo, no a la jefatura`
- ✅ `app/test/pantallas/notificaciones_push_test.dart` · `RF-40: si la app se abrió tocando una notificación, parte en Alertas`
- ✅ `app/test/pantallas/notificaciones_push_test.dart` · `RF-40: tocar la notificación abre Alertas aunque haya un detalle encima`
- ✅ `app/test/servicios/notificaciones_test.dart` · `RF-40: el texto del aviso junta título y cuerpo`
- ✅ `app/test/servicios/notificaciones_test.dart` · `Sincronizar las suscripciones (RF-40) RF-40: las llamadas se hacen en orden`
- ✅ `app/test/servicios/notificaciones_test.dart` · `Sincronizar las suscripciones (RF-40) RF-40: recuerda los temas en el teléfono entre aperturas`
- ✅ `app/test/servicios/notificaciones_test.dart` · `Sincronizar las suscripciones (RF-40) RF-40: si falla (sin conexión), reintenta en la próxima`
- ✅ `app/test/servicios/notificaciones_test.dart` · `Sincronizar las suscripciones (RF-40) RF-40: suscribe a las áreas y desuscribe las que ya no tiene`
- ✅ `app/test/servicios/notificaciones_test.dart` · `Temas por área (RF-40) RF-40: el operativo tiene un tema por cada una de sus áreas`
- ✅ `app/test/servicios/notificaciones_test.dart` · `Temas por área (RF-40) RF-40: el tema corresponde al código del área`
- ✅ `app/test/servicios/notificaciones_test.dart` · `Temas por área (RF-40) RF-40: jefatura, administrador y sin sesión no tienen temas`
- ✅ `api/tests/test_notificaciones.py` · `test_aviso_a_todas_las_areas_activas` — Con area="todas" se envía al tema de cada área activa (las de GET /areas).
- ✅ `api/tests/test_notificaciones.py` · `test_aviso_a_un_area` — La jefatura envía un aviso al tema de un área (el código se acepta en mayúsculas).
- ✅ `api/tests/test_notificaciones.py` · `test_aviso_errores_y_permisos` — Operativo → 403; área inexistente → 404; título vacío → 422. En ningún caso se envía.
- ✅ `api/tests/test_notificaciones.py` · `test_aviso_sin_credenciales_o_con_error` — Sin Firebase o si el envío falla, el aviso responde 200 con enviadas = 0.
- ✅ `datos/tests/test_notificaciones.py` · `test_carga_notifica_una_vez_por_area` — La carga envía una notificación por área con alertas automáticas nuevas, con su cantidad;
- ✅ `datos/tests/test_notificaciones.py` · `test_carga_sin_credenciales_funciona_igual` — Sin FIREBASE_CREDENCIALES la carga crea las alertas y no intenta enviar nada.
- ✅ `datos/tests/test_notificaciones.py` · `test_error_de_envio_no_lanza_excepcion` — Si Firebase falla, se devuelve 0 y el error queda en el log.
- ✅ `api/tests/test_notificaciones.py` · `test_error_de_envio_no_lanza_excepcion` — Si Firebase falla, el envío devuelve False y el error queda en el log.
- ✅ `datos/tests/test_notificaciones.py` · `test_error_de_envio_no_rompe_la_carga` — Si Firebase falla, la carga termina bien y las alertas quedan guardadas.
- ✅ `api/tests/test_notificaciones.py` · `test_error_de_envio_no_rompe_post_alertas` — Si Firebase falla, la alerta se crea igual y POST /alertas responde 200.
- ✅ `api/tests/test_notificaciones.py` · `test_instruccion_se_notifica_al_tema_del_area` — Al enviar una instrucción, se notifica al tema del área del producto, sin datos sensibles.
- ✅ `api/tests/test_notificaciones.py` · `test_mensaje_abre_alertas_y_se_recorta` — La notificación lleva pestana=alertas para que la app abra esa pestaña, y un texto acotado.
- ✅ `api/tests/test_notificaciones.py` · `test_post_alertas_sin_credenciales_funciona_igual` — Sin Firebase configurado, la alerta se crea y no se intenta enviar nada.
- ✅ `datos/tests/test_notificaciones.py` · `test_sin_credenciales_no_se_envia_nada` — Sin FIREBASE_CREDENCIALES no se llama a Firebase y no hay error.
- ✅ `api/tests/test_notificaciones.py` · `test_sin_credenciales_no_se_envia_nada` — Sin FIREBASE_CREDENCIALES no se llama a Firebase y no hay error.
- ✅ `datos/tests/test_notificaciones.py` · `test_tema_corresponde_al_area` — El tema de FCM es area_<código del área>, el mismo al que se suscribe la app.
- ✅ `api/tests/test_notificaciones.py` · `test_tema_corresponde_al_area` — El tema de FCM es area_<código del área>, el mismo al que se suscribe la app.
- ✅ `datos/tests/test_notificaciones.py` · `test_texto_de_la_notificacion` — Una sola notificación por área, con la cantidad de productos y sin otros datos.
- ✅ `datos/tests/test_notificaciones.py` · `test_una_notificacion_por_area_con_alertas_nuevas` — Se envía un mensaje por área con alertas nuevas; las áreas sin alertas nuevas se omiten.
- ✅ `datos/tests/test_programado.py` · `test_cargar_sin_notificaciones`
- ✅ `datos/tests/test_programado.py` · `test_ponerse_al_dia_carga_los_pendientes_y_notifica_solo_hoy`
- ✅ `datos/tests/test_programado.py` · `test_solo_notifica_el_dia_actual`

**Verificación manual del 07-12-2026: Notificaciones push en un teléfono real.** Teléfono real Redmi 15 con la app instalada, contra la API de Render, con el usuario operativo lacteos1 (área Lácteos).

| Caso | Resultado | Evidencia |
|---|---|---|
| App abierta | Aparece el aviso dentro de la app con el botón Ver, y el número de Alertas se actualiza | [Prueba_1.jpg](../../docs/evidencias/notificaciones/Prueba_1.jpg) |
| App en segundo plano | Llega la notificación «Nueva instrucción: Retirar» / «Leche entera 1 L · Lácteos» | [Prueba_2.jpg](../../docs/evidencias/notificaciones/Prueba_2.jpg) |
| App cerrada | Llega la notificación; al tocarla, la app se abre en la pestaña Alertas | [Prueba_3.jpg](../../docs/evidencias/notificaciones/Prueba_3.jpg) |
| Sesión cerrada | No llega ninguna notificación | [Prueba_4.jpg](../../docs/evidencias/notificaciones/Prueba_4.jpg) |

**Verificación manual del 07-12-2026: Prueba de punta a punta de una alerta atendida.** Página web (jefatura), teléfono real Redmi 15 con el usuario operativo lacteos1 (área Lácteos), API de Render y base de datos en Supabase.

| Caso | Resultado | Evidencia |
|---|---|---|
| 1. Envío de la instrucción (18:27) | La jefatura envía desde la página web una alerta «revisar» del Yogur control (SKU 20999999) al área Lácteos. El producto ya tenía una alerta sin atender (alerta_id 5, creada el 03-12), así que la instrucción se agrega a esa alerta, sin duplicarla | [Prueba_1.jpg](../../docs/evidencias/e2e/Prueba_1.jpg), [Prueba_5.png](../../docs/evidencias/e2e/Prueba_5.png) |
| 2. Notificación en el teléfono | Llega la notificación de la instrucción al teléfono del operario de Lácteos (observado; sin captura) | — |
| 3. Alerta vista (18:30) | El operario lacteos1 abre la alerta y queda como vista: «Vista por Operario Lácteos, 07-12 18:30» | [Prueba_1.jpg](../../docs/evidencias/e2e/Prueba_1.jpg) |
| 4. Atención (18:32) | Con Listo registra un retiro de 6 u. con el comentario «Prueba E2E 07-12»; la alerta pasa a Hechas: «Hecha por Operario Lácteos: retiro de 6 u.» | [Prueba_2.jpg](../../docs/evidencias/e2e/Prueba_2.jpg), [Prueba_3.jpg](../../docs/evidencias/e2e/Prueba_3.jpg) |
| 5. Registro en la base de datos | En app.alerta, la fila alerta_id 5 queda con estado atendida, origen jefatura, instrucción revisar, accion retiro, unidades_accion 6 y comentario_atencion «Prueba E2E 07-12». Supabase muestra las horas en UTC: enviada_en 21:27 y actualizada_en 21:32 (18:27 y 18:32 en Chile) | [Prueba_4.png](../../docs/evidencias/e2e/Prueba_4.png), [Prueba_5.png](../../docs/evidencias/e2e/Prueba_5.png), [Prueba_6.png](../../docs/evidencias/e2e/Prueba_6.png) |

### RF-41 · Cumplimiento de alertas: una vista con el resultado de cada alerta (atendida, no atendida o abierta), la acción registrada y el tiempo de respuesta, para Power BI.

- ✅ `datos/tests/test_base_mixta.py` · `test_vista_de_cumplimiento`

### RF-42 · Base mixta para la validación: productos y calendario de retiro reales con movimientos simulados, reproducible, y modo diario que aplica las acciones atendidas.

- ✅ `datos/tests/test_base_mixta.py` · `test_carga_mixta_sin_rechazos`
- ✅ `datos/tests/test_base_mixta.py` · `test_retiro_atendido_baja_el_stock_y_crea_la_merma_al_dia_siguiente`
- ✅ `datos/tests/test_generador_mixto.py` · `test_completa_pescados_y_congelados_y_conserva_los_controles`
- ✅ `datos/tests/test_generador_mixto.py` · `test_dia_siguiente_es_determinista`
- ✅ `datos/tests/test_generador_mixto.py` · `test_lee_solo_los_seleccionados_y_conserva_ceros`
- ✅ `datos/tests/test_generador_mixto.py` · `test_misma_semilla_mismos_archivos`
- ✅ `datos/tests/test_generador_mixto.py` · `test_rebaja_vende_mas_y_reubicacion_no_cambia_nada`
- ✅ `datos/tests/test_generador_mixto.py` · `test_reposicion_en_cajas_completas_de_ut`
- ✅ `datos/tests/test_generador_mixto.py` · `test_retiro_atendido_baja_el_lote_y_registra_merma`
- ✅ `datos/tests/test_generador_mixto.py` · `test_ventas_ponderadas_por_unidades_del_area` — 30000001 tiene 300 unidades y 30000002 tiene 100, en la misma área: vende cerca del triple.
- ✅ `datos/tests/test_generador_mixto.py` · `test_vida_util_mayor_que_la_anticipacion`
- ✅ `datos/tests/test_programado.py` · `test_dia_desde_la_base_igual_que_desde_la_carpeta`
- ✅ `datos/tests/test_programado.py` · `test_el_dia_no_depende_del_orden_de_los_lotes` — La base entrega los lotes sin un orden garantizado: el resultado debe ser el mismo.
- ✅ `datos/tests/test_programado.py` · `test_el_esquema_simulacion_se_puede_eliminar` — Ningún otro esquema depende de simulacion: se borra sin tocar el DW (con datos reales).
- ✅ `datos/tests/test_programado.py` · `test_simulacion_registrada_en_su_esquema`

### RNF-01 · Mecanismo de autenticación.

- ✅ `app/test/estado/sesion_test.dart` · `Borrado de datos locales (alCerrar) RNF-01: se ejecuta al abrir la app sin sesión o con ella vencida`
- ✅ `app/test/estado/sesion_test.dart` · `Borrado de datos locales (alCerrar) RNF-01: se ejecuta al cerrar sesión`
- ✅ `app/test/estado/sesion_test.dart` · `Iniciar y cerrar sesión RNF-01: un 401 en cualquier ruta protegida cierra la sesión`
- ✅ `app/test/estado/sesion_test.dart` · `Restaurar al abrir la app RNF-01: si /auth/yo responde 401 cierra la sesión`
- ✅ `app/test/pantallas/pantalla_listado_test.dart` · `Copia local RNF-01: cerrar sesión desde el menú borra la copia`
- ✅ `app/test/pantallas/pantalla_login_test.dart` · `RNF-01: si la sesión expira vuelve al login con el motivo`
- ✅ `app/test/pantallas/pantalla_login_test.dart` · `RNF-01: sin sesión se muestra el inicio de sesión y ningún dato`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RNF-01: envía el token como Authorization: Bearer`
- ✅ `app/test/servicios/cliente_api_test.dart` · `Rutas protegidas RNF-01: un 401 lanza ErrorNoAutorizado y avisa para volver al login`
- ✅ `api/tests/test_auth.py` · `test_accesos_quedan_registrados`
- ✅ `api/tests/test_auth.py` · `test_login_correcto_entrega_token_con_expiracion`
- ✅ `api/tests/test_auth.py` · `test_mensaje_no_revela_si_el_usuario_existe`
- ✅ `api/tests/test_auth.py` · `test_sin_sesion_no_hay_acceso[/alertas]`
- ✅ `api/tests/test_auth.py` · `test_sin_sesion_no_hay_acceso[/auth/yo]`
- ✅ `api/tests/test_auth.py` · `test_sin_sesion_no_hay_acceso[/productos/20999999/historial]`
- ✅ `api/tests/test_auth.py` · `test_sin_sesion_no_hay_acceso[/productos/20999999]`
- ✅ `api/tests/test_auth.py` · `test_sin_sesion_no_hay_acceso[/productos]`
- ✅ `api/tests/test_auth.py` · `test_sin_sesion_no_hay_acceso[/riesgo]`
- ✅ `api/tests/test_auth.py` · `test_sin_sesion_no_hay_acceso[/usuarios]`
- ✅ `api/tests/test_auth.py` · `test_token_alterado_o_expirado`
- ✅ `api/tests/test_auth.py` · `test_usuario_desactivado_pierde_acceso_aunque_tenga_token`
- ✅ `api/tests/test_cli.py` · `test_desactivar_y_activar_usuario` — Un usuario desactivado no inicia sesión y su token deja de valer al instante.
- ✅ `api/tests/test_cli.py` · `test_no_se_desactiva_el_ultimo_administrador`
- ✅ `api/tests/test_usuarios.py` · `test_administrador_crea_y_lista`
- ✅ `api/tests/test_usuarios.py` · `test_administrador_no_puede_desactivarse`
- ✅ `api/tests/test_usuarios.py` · `test_cambiar_clave_y_rol`
- ✅ `api/tests/test_usuarios.py` · `test_solo_administrador_gestiona_usuarios[jefa]` — Crear y modificar usuarios es solo del administrador; la jefatura puede listarlos (RF-37).
- ✅ `api/tests/test_usuarios.py` · `test_solo_administrador_gestiona_usuarios[operario]` — Crear y modificar usuarios es solo del administrador; la jefatura puede listarlos (RF-37).
- ✅ `api/tests/test_usuarios.py` · `test_usuario_duplicado`
- ✅ `api/tests/test_usuarios.py` · `test_validacion_de_datos[datos0]`
- ✅ `api/tests/test_usuarios.py` · `test_validacion_de_datos[datos1]`
- ✅ `api/tests/test_usuarios.py` · `test_validacion_de_datos[datos2]`
- ✅ `api/tests/test_usuarios.py` · `test_validacion_de_datos[datos3]`

### RNF-02 · Protección de credenciales.

- ✅ `api/tests/test_auth.py` · `test_contrasenas_guardadas_con_bcrypt`
- ✅ `api/tests/test_cli.py` · `test_asignar_areas_con_errores`
- ✅ `api/tests/test_cli.py` · `test_asignar_areas_desde_la_terminal` — asignar-areas acepta códigos separados por coma o "todas", y listar-usuarios las muestra.
- ✅ `api/tests/test_cli.py` · `test_cambiar_clave_de_usuario_inexistente_o_clave_corta`
- ✅ `api/tests/test_cli.py` · `test_crear_listar_y_cambiar_clave`
- ✅ `api/tests/test_cli.py` · `test_desactivar_y_activar_usuario` — Un usuario desactivado no inicia sesión y su token deja de valer al instante.
- ✅ `api/tests/test_cli.py` · `test_no_se_desactiva_el_ultimo_administrador`

### RNF-03 · Integridad de los datos cargados.

- ✅ `api/tests/test_consultas.py` · `test_historial_de_producto_con_varios_lotes_no_duplica_ventas`
- ✅ `datos/tests/test_integracion.py` · `test_rechaza_exactamente_los_errores_inyectados`
- ✅ `datos/tests/test_integracion.py` · `test_totales_del_almacen_coinciden_con_las_fuentes` — Suma de las filas válidas de los archivos = suma en el almacén (descontando rechazos).
- ✅ `datos/tests/test_integracion_lotes.py` · `test_cruce_directo_duplicaria_las_ventas` — Evidencia del problema que evita la vista: unir ventas con inventario por lote infla las ventas.
- ✅ `datos/tests/test_integracion_lotes.py` · `test_integracion_entre_hechos_conserva_los_totales` — La vista producto × día suma cada hecho por separado: ningún total cambia al cruzarlos.
- ✅ `datos/tests/test_modelo_dw.py` · `test_dim_tiempo_cumple_dos_roles`
- ✅ `datos/tests/test_modelo_dw.py` · `test_dw_es_autocontenido` — Ninguna llave foránea del esquema dw apunta a otro esquema.
- ✅ `datos/tests/test_modelo_dw.py` · `test_llaves_primarias_de_los_hechos`
- ✅ `datos/tests/test_modelo_dw.py` · `test_registro_de_riesgo_valido`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_coherencia_del_indice[valores0-ck_riesgo_nivel]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_coherencia_del_indice[valores1-ck_riesgo_ur]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_coherencia_del_indice[valores2-ck_riesgo_dc]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_coherencia_del_indice[valores3-ck_riesgo_ir]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_coherencia_del_indice[valores4-ck_riesgo_lotes]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[INSERT INTO dw.hechos_ventas (fecha_key, producto_key, unidades) VALUES (20261026, 1, -3)-ck_ventas_unidades]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql0-ck_inventario_stock]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql1-ck_inventario_vencimiento]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql10-ck_dim_tiempo_fin_semana]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql2-ck_inventario_lote]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql3-fk_inventario_producto]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql4-fk_inventario_tiempo]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql5-ck_riesgo_lote_cuadre]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql7-ck_dim_producto_sku]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql8-ck_dim_producto_unidad]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_reglas_de_dominio[sql9-ck_dim_tiempo_key]`
- ✅ `datos/tests/test_modelo_dw.py` · `test_todas_las_restricciones_tienen_nombre_estandar`
- ✅ `datos/tests/test_modelo_dw.py` · `test_todas_las_tablas_y_columnas_estan_documentadas`

### RNF-06 · Tiempo de respuesta.

- ✅ `api/tests/test_consultas.py` · `test_tiempo_de_respuesta`
- ✅ `datos/tests/test_no_funcionales.py` · `test_evolucion_por_ventana`
- ✅ `datos/tests/test_no_funcionales.py` · `test_percentiles_y_resumen`

**Verificación manual del 09-12-2026: Tiempos de respuesta de la API en Render.** herramientas/medir_tiempos.py desde un PC en Chile contra la API de Render (plan gratuito) y Supabase, con el usuario de medición (operativo con las 9 áreas): 50 llamadas seguidas por endpoint y 5 inicios de sesión.

| Caso | Resultado | Evidencia |
|---|---|---|
| Consultas habituales con el servicio despierto | Las 8 consultas y el inicio de sesión cumplen, sin errores. El p95 más alto es el del listado de riesgo (/riesgo): 1,4 s, frente al máximo de 3 s | [tiempos_respuesta_20261209.md](../../docs/evidencias/no_funcionales/tiempos_respuesta_20261209.md), [tiempos_respuesta_20261209.csv](../../docs/evidencias/no_funcionales/tiempos_respuesta_20261209.csv) |
| Arranque en frío | Pendiente: el servicio estaba despierto (primera llamada de 0,6 s). Hay que medirlo con 15 minutos sin tráfico, fuera del horario del monitor | — |

**Verificación manual del 09-12-2026: Pruebas de carga de la API.** herramientas/prueba_carga.py: 20 usuarios simultáneos durante 2 minutos, alternando GET /riesgo y GET /alertas, contra Render (plan gratuito, Virginia) y Supabase (São Paulo).

| Caso | Resultado | Evidencia |
|---|---|---|
| Escenario realista (pausa aleatoria de 5 a 15 s entre acciones) | 216 solicitudes sin errores; p95 de 1,3 s y máximo de 2,0 s: cumple los 3 s | [carga_20261209.md](../../docs/evidencias/no_funcionales/carga_20261209.md), [carga_realista_20261209.md](../../docs/evidencias/no_funcionales/carga_realista_20261209.md) |
| Escenario de estrés (sin pausa) | 713 solicitudes sin errores; capacidad máxima de unas 5,8 solicitudes por segundo, con mediana de 3,4 s. El límite viene del plan gratuito de Render, la distancia entre Virginia y São Paulo y el pool de 5 conexiones (trabajo futuro) | [carga_20261209.md](../../docs/evidencias/no_funcionales/carga_20261209.md), [carga_estres_20261209.md](../../docs/evidencias/no_funcionales/carga_estres_20261209.md) |

### RNF-07 · Disponibilidad en horario de atención.

- ✅ `api/tests/test_consultas.py` · `test_salud_sin_autenticacion`
- ✅ `datos/tests/test_no_funcionales.py` · `test_disponibilidad_cuenta_solo_las_verificaciones_hechas` — Cada 10 minutos de 09:00 a 21:50 (cron-job.org) son 78 verificaciones; una caída baja el
- ✅ `datos/tests/test_no_funcionales.py` · `test_esquema_monitoreo_y_vista`
- ✅ `datos/tests/test_no_funcionales.py` · `test_flujo_de_disponibilidad`
- ✅ `datos/tests/test_no_funcionales.py` · `test_huecos_al_inicio_y_al_cierre_y_dia_en_curso`
- ✅ `datos/tests/test_no_funcionales.py` · `test_informe_de_disponibilidad`
- ✅ `datos/tests/test_no_funcionales.py` · `test_la_verificacion_de_las_21_50_cuenta_aunque_se_atrase` — El flujo corre unos segundos o minutos después del llamado: cada verificación sigue en su turno.
- ✅ `datos/tests/test_operacion.py` · `test_flujos_por_workflow_dispatch_sin_schedule[disponibilidad.yml]` — Los schedule de GitHub no se activan en el repo: cron-job.org dispara workflow_dispatch sin inputs.
- ✅ `datos/tests/test_operacion.py` · `test_flujos_por_workflow_dispatch_sin_schedule[etl_diario.yml]` — Los schedule de GitHub no se activan en el repo: cron-job.org dispara workflow_dispatch sin inputs.
- ✅ `datos/tests/test_operacion.py` · `test_flujos_por_workflow_dispatch_sin_schedule[respaldo.yml]` — Los schedule de GitHub no se activan en el repo: cron-job.org dispara workflow_dispatch sin inputs.

### RNF-09 · Compatibilidad con navegadores y dispositivos Android.


**Verificación manual del 09-12-2026: CORS de la página web publicada.** herramientas/verificar_cors.py contra la API de Render, sin credenciales, con el origen de la web publicada (https://vigiamerma.vercel.app) y un origen ajeno.

| Caso | Resultado | Evidencia |
|---|---|---|
| Origen de la web | El preflight de GET /riesgo con token responde HTTP 200 con Access-Control-Allow-Origin igual al origen de la web: el navegador puede llamar a la API | [cors_20261209.md](../../docs/evidencias/no_funcionales/cors_20261209.md) |
| Origen ajeno | El preflight responde HTTP 400 sin Access-Control-Allow-Origin: CORS no está abierto a cualquier origen | [cors_20261209.md](../../docs/evidencias/no_funcionales/cors_20261209.md) |

### RNF-10 · Respaldo y recuperación.

- ✅ `datos/tests/test_operacion.py` · `test_flujos_por_workflow_dispatch_sin_schedule[disponibilidad.yml]` — Los schedule de GitHub no se activan en el repo: cron-job.org dispara workflow_dispatch sin inputs.
- ✅ `datos/tests/test_operacion.py` · `test_flujos_por_workflow_dispatch_sin_schedule[etl_diario.yml]` — Los schedule de GitHub no se activan en el repo: cron-job.org dispara workflow_dispatch sin inputs.
- ✅ `datos/tests/test_operacion.py` · `test_flujos_por_workflow_dispatch_sin_schedule[respaldo.yml]` — Los schedule de GitHub no se activan en el repo: cron-job.org dispara workflow_dispatch sin inputs.
- ✅ `datos/tests/test_operacion.py` · `test_pasos_de_la_recarga_en_orden_y_sin_notificaciones`
- ✅ `datos/tests/test_operacion.py` · `test_respaldo_cifrado_se_restaura_con_los_mismos_conteos`
- ✅ `datos/tests/test_operacion.py` · `test_respaldo_despues_del_etl_cifrado_y_por_7_dias`

**Verificación manual del 09-12-2026: Restauración de un respaldo real de Supabase.** Artefacto cifrado de la ejecución #1 del flujo Respaldo de GitHub Actions (Supabase, después de la recarga con la base mixta), restaurado con herramientas/restaurar_respaldo.py en una base nueva de PostgreSQL 17 local.

| Caso | Resultado | Evidencia |
|---|---|---|
| Tiempo de restauración | Descifrar 0,2 s, crear la base 0,3 s, pg_restore 0,6 s y contar filas 0,1 s: 1,1 s en total, muy por debajo de las 24 horas | [restauracion_respaldo_20261209.md](../../docs/evidencias/no_funcionales/restauracion_respaldo_20261209.md) |
| Integridad | Las 25 tablas (62.838 filas) tienen los mismos conteos que conteos.txt del artefacto | [restauracion_respaldo_20261209.md](../../docs/evidencias/no_funcionales/restauracion_respaldo_20261209.md) |
| Base utilizable | Último cálculo del 09-12 con 48 en riesgo alto, controles con UR 45 e IR 0,375, usuarios y parámetros de la simulación conservados | [restauracion_respaldo_20261209.md](../../docs/evidencias/no_funcionales/restauracion_respaldo_20261209.md) |

