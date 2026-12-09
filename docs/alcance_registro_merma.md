# Alcance del sistema: registro de merma, acciones y permisos

Este documento describe lo que el sistema hace **hoy** (10-12-2026), verificado contra el código. Cada punto indica dónde comprobarlo.

## 1. Registro de merma

**VigiaMerma no registra la merma: la lee.** La merma se registra en el sistema de la sucursal y llega al ETL en el archivo diario de merma.

| Paso | Qué ocurre | Dónde |
|---|---|---|
| Registro | El personal de la sucursal registra la merma en el sistema de la tienda; VigiaMerma recibe su exportación diaria | `datos/merma_etl/extraccion.py` (tipo de archivo `merma`) |
| Contenido del archivo | Una fila por registro: `folio` (único), `fecha`, `sku`, `cantidad` y `motivo` (opcional) | `datos/merma_etl/validacion.py`, `ESPECIFICACION["merma"]` |
| Validación | Rechaza el folio repetido dentro del archivo, la fecha futura, el SKU inexistente y la cantidad 0 o negativa. Sin motivo, se usa «otro»; un motivo desconocido se rechaza. Los rechazos quedan en la bitácora (`app.etl_rechazo`) | `validacion.py`, `_reglas_merma` |
| Carga | Cada registro válido queda en `dw.hechos_merma`, valorizado como cantidad × costo unitario del producto. Un folio que ya se había cargado se ignora, así que repetir la carga no duplica la merma | `datos/merma_etl/carga.py`, `cargar_validos` |
| Motivos | `vencimiento`, `retiro_calendario`, `deterioro`, `dano_manipulacion` y `rotura_envase` (prevenibles); `falla_frio` y `otro` (no prevenibles) | `dw.dim_motivo` (`datos/sql/06_semillas.sql`) |

- **Ni la app ni la API tienen un endpoint para registrar merma.** La app la muestra en el detalle («Últimos 30 días») y en el historial del producto (`GET /productos/{sku}/historial`).
- **En la base mixta, la merma es simulada:** el generador produce el mismo archivo de merma que entregaría la sucursal (ver `docs/evidencias/datos/diccionario_base_mixta.md`).

## 2. Alertas y acciones (retiro, rebaja, reubicación)

### Cómo se crean las alertas

- **Automáticas (RF-36):** en cada cálculo, el ETL crea una alerta por cada producto en riesgo **alto**. Las excepciones:
  - no la crea si el producto ya tiene una instrucción de la jefatura sin atender;
  - borra las automáticas pendientes que dejaron de ser de riesgo alto;
  - un producto sin historial no tiene nivel y no genera alerta.

  Ver `datos/merma_etl/carga.py`, `calcular_indice`.
- **Instrucciones de la jefatura (RF-39):** `POST /alertas`, con una instrucción (`retirar`, `rebajar`, `reubicar` o `revisar`), un lote opcional y un comentario. La alerta llega al área del producto. Ver `api/app/rutas/alertas.py`.
- **Notificaciones push (RF-40):**
  - el ETL envía una por área cuando hay alertas automáticas nuevas;
  - la API envía una al área cuando la jefatura manda una instrucción;
  - solo las reciben los teléfonos de usuarios operativos, suscritos a los temas de sus áreas.

  Ver `datos/merma_etl/notificaciones.py`, `api/app/notificaciones.py` y `app/lib/servicios/notificaciones.dart`.

### Estados de una alerta

| Estado en la base | Cómo se llega | Lo que muestra la app |
|---|---|---|
| `pendiente` | Al crearse | *Por hacer* |
| `revisada` | Cuando un **operativo** abre la alerta (la app la marca sola) o con `PATCH /alertas/{id}` | *Por hacer*, con «Vista por …» |
| `atendida` | Botón *Listo*: `PATCH /alertas/{id}` con la acción realizada | *Hechas* |

Si la jefatura o el administrador abren la alerta, no se marca como vista, para que «Vista por» signifique que alguien del área la vio (`app/lib/pantallas/pantalla_alertas.dart`).

### Qué se registra al atender

`PATCH /alertas/{id}` con `estado = atendida` exige la **acción**: `retiro`, `rebaja`, `reubicacion` o `sin_accion`. Además acepta las **unidades** (0 o vacío si la acción es `sin_accion`) y un **comentario**. Se guardan en `app.alerta`:
- `accion`, `unidades_accion` y `comentario_atencion`;
- `usuario_id`, de quién la atendió;
- `atendida_en`, que completa un trigger.

Ver `api/app/rutas/alertas.py` y `datos/sql/09_areas_alertas.sql`. La vista `app.v_cumplimiento_alertas` (RF-41) informa si cada alerta se atendió antes del cálculo siguiente y en cuántos minutos.

### Qué efecto tienen el retiro y la rebaja

**La acción registrada no modifica el stock ni la merma del almacén de datos.** Es el registro de lo que hizo el personal: sirve para el cumplimiento de alertas (RF-41).

- **Operación real:** el retiro físico se registra como merma en el sistema de la sucursal, y la rebaja se refleja en las ventas. Ambos llegan a VigiaMerma por los archivos del día siguiente.
- **Base mixta, modo diario:** como no hay sistema de la sucursal, el generador simula ese efecto al generar el día en que se atendió la alerta (según `atendida_en`, en hora de Chile). Ver `datos/merma_etl/generador_mixto.py`, `simular_dia`.
  - `retiro`: baja las unidades del lote de la alerta, o en orden FEFO, y las registra como merma `retiro_calendario`;
  - `rebaja`: vende esas unidades además de la demanda normal;
  - `reubicacion` y `sin_accion`: no cambian nada.

## 3. Roles y permisos

**Filtro por área (RF-38):**
- El rol **operativo** ve solo sus áreas. Sin áreas asignadas, no ve productos ni alertas.
- La **jefatura** y el **administrador** ven todas las áreas.

Ver `api/app/seguridad.py`, `areas_visibles`.

| Función | Operativo | Jefatura | Administrador | Dónde |
|---|---|---|---|---|
| Iniciar sesión y ver su usuario | ✅ | ✅ | ✅ | `rutas/auth.py` |
| Listado de riesgo (`GET /riesgo`) | Solo sus áreas | Todas | Todas | `rutas/riesgo.py` |
| Buscar productos (`GET /productos`) | Solo sus áreas | Todas | Todas | `rutas/productos.py` |
| Detalle e historial de un producto (`GET /productos/{sku}`, `/historial`) | Solo de sus áreas (si no, 403) | Todos | Todos | `rutas/productos.py` |
| Ver alertas (`GET /alertas`) | Solo sus áreas | Todas, con filtro por área | Todas, con filtro por área | `rutas/alertas.py` |
| Marcar vista o atender una alerta (`PATCH /alertas/{id}`) | Solo de sus áreas (si no, 403) | Cualquiera | Cualquiera | `rutas/alertas.py` |
| Enviar una instrucción a un área (`POST /alertas`) | ❌ (403) | ✅ (en la app: *Enviar alerta al área*) | ✅ | `rutas/alertas.py`, `pantalla_detalle.dart` |
| Aviso general a un área o a todas (`POST /notificaciones`) | ❌ | ✅ (por la API o la web; la app no tiene esta pantalla) | ✅ | `rutas/notificaciones.py` |
| Recibir notificaciones push | ✅ (de sus áreas) | ❌ | ❌ | `servicios/notificaciones.dart` |
| Ver usuarios (`GET /usuarios`) | ❌ | ✅ | ✅ | `rutas/usuarios.py` |
| Asignar áreas (`PUT /usuarios/{id}/areas`) | ❌ | ✅ (en la app: *Áreas del personal*) | ✅ | `rutas/usuarios.py`, `menu_usuario.dart` |
| Crear usuarios; cambiar rol, clave o estado (`POST`/`PATCH /usuarios`) | ❌ | ❌ | ✅ (por la API; no puede desactivarse ni quitarse el rol a sí mismo) | `rutas/usuarios.py` |
| Cambiar umbrales de riesgo | ❌ | ❌ | ❌ (no hay endpoint: se cambian en la base y se recalcula con `python -m merma_etl indice`) | `app.umbral_riesgo` |

**Terminal (fuera de los roles).** Quien tiene acceso a la base (el equipo técnico) usa `python -m app.cli` para:
- crear usuarios, listarlos y cambiar claves;
- asignar áreas;
- desactivar y activar usuarios. No permite desactivar al último administrador activo.

Ver `api/app/cli.py`.

**Corregido en el paso 6e:** el detalle y el historial de un producto no filtraban por área. Un operativo podía abrir por la API cualquier producto si conocía su SKU. Ahora un producto de otra área responde `403` («El producto no es de sus áreas»), igual que una alerta de otra área. Ver `api/tests/test_areas_alertas.py`, `test_detalle_e_historial_solo_de_sus_areas`.

### Observaciones (comportamiento actual, sin cambios)

1. **«Vista» se guarda como `revisada`.** Es el mismo estado de la base, con otro nombre en la app.
2. **Un usuario desactivado sigue suscrito a las notificaciones de sus áreas** hasta que vuelve a abrir la app. Al abrirla, la API rechaza su token, la app cierra la sesión y se desuscribe.

## 4. Trabajo futuro

| Tema | Situación actual | Propuesta |
|---|---|---|
| **Escáner de códigos de barras** | La búsqueda es por SKU o nombre, escritos a mano (`GET /productos?q=`). El EAN ya está en la base y en el detalle | Leer el EAN con la cámara para abrir el producto directamente |
| **Recuperación de contraseña por correo** | Las claves se guardan como hash bcrypt y no se pueden recuperar. Las cambia el administrador (`PATCH /usuarios/{id}` o `python -m app.cli cambiar-clave`). No hay envío de correos | Enlace de un solo uso enviado al correo del usuario (`app.usuario.email`), con vencimiento corto |
