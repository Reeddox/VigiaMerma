-- =============================================================
-- 13 · Descripciones del esquema app
--   Completa los comentarios de las tablas y columnas de app que no los tenían,
--   con el mismo estilo que los de dw. erwin los importa como definiciones y
--   python -m merma_etl exportar-modelo los lleva a docs/modelo-datos/diccionario_app.md.
-- Solo comentarios: no cambia tablas ni datos. Idempotente. Va después de 04, 09 y 10,
-- así que también vale cuando reiniciar-dw recrea app.alerta.
-- =============================================================

-- ------------------------------------------------------------- rol
COMMENT ON TABLE  app.rol IS 'Roles de la aplicación: operativo (personal de sala), jefatura y administrador. Definen qué puede ver y hacer cada usuario.';
COMMENT ON COLUMN app.rol.rol_id IS 'Llave sustituta del rol (autoincremental).';
COMMENT ON COLUMN app.rol.nombre IS 'Nombre del rol (llave de negocio): operativo, jefatura o administrador.';
COMMENT ON COLUMN app.rol.descripcion IS 'Qué hace el rol en la aplicación.';

-- ------------------------------------------------------------- usuario
COMMENT ON TABLE  app.usuario IS 'Usuarios de la aplicación y de la API. Un usuario inactivo no puede iniciar sesión, y su sesión abierta deja de valer.';
COMMENT ON COLUMN app.usuario.usuario_id IS 'Llave sustituta del usuario (autoincremental).';
COMMENT ON COLUMN app.usuario.username IS 'Nombre de usuario para iniciar sesión (llave de negocio). Se compara sin distinguir mayúsculas.';
COMMENT ON COLUMN app.usuario.nombre IS 'Nombre completo de la persona.';
COMMENT ON COLUMN app.usuario.email IS 'Correo electrónico (opcional, único).';
COMMENT ON COLUMN app.usuario.password_hash IS 'Hash bcrypt de la contraseña; la contraseña nunca se guarda en texto plano (RNF-02).';
COMMENT ON COLUMN app.usuario.rol_id IS 'Rol del usuario.';
COMMENT ON COLUMN app.usuario.activo IS 'Falso si el usuario fue desactivado: no puede iniciar sesión. Los usuarios se desactivan, no se borran.';
COMMENT ON COLUMN app.usuario.creado_en IS 'Fecha y hora de creación del usuario.';
COMMENT ON COLUMN app.usuario.ultimo_acceso IS 'Fecha y hora del último inicio de sesión exitoso. Vacío si nunca ha entrado.';

-- ------------------------------------------------------------- usuario_area
COMMENT ON COLUMN app.usuario_area.usuario_id IS 'Usuario al que se asigna el área.';
COMMENT ON COLUMN app.usuario_area.categoria_id IS 'Área (categoría) asignada.';
COMMENT ON COLUMN app.usuario_area.asignada_por IS 'Usuario de jefatura o administración que asignó el área. Vacío si ese usuario se eliminó.';
COMMENT ON COLUMN app.usuario_area.asignada_en IS 'Fecha y hora de la asignación.';

-- ------------------------------------------------------------- categoria
COMMENT ON TABLE  app.categoria IS 'Categorías (áreas) de productos perecibles, con su calendario de retiro y el período n de la VPD. Se unen con el DW por la llave de negocio codigo = dw.dim_producto.categoria_codigo.';
COMMENT ON COLUMN app.categoria.categoria_id IS 'Llave sustituta de la categoría (autoincremental).';
COMMENT ON COLUMN app.categoria.codigo IS 'Código de la categoría (llave de negocio), en minúsculas y con guion bajo (ej.: lacteos).';
COMMENT ON COLUMN app.categoria.nombre IS 'Nombre de la categoría para mostrar (ej.: Lácteos).';
COMMENT ON COLUMN app.categoria.activo IS 'Falso si la categoría no se usa: el ETL rechaza productos de categorías inactivas y la aplicación no la ofrece como área.';
COMMENT ON COLUMN app.categoria.actualizado_en IS 'Fecha y hora del último cambio de los días de anticipación (lo registra el ETL al cargar el calendario de retiro).';

-- ------------------------------------------------------------- umbral_riesgo
COMMENT ON COLUMN app.umbral_riesgo.categoria_id IS 'Categoría a la que aplican los umbrales (una fila por categoría).';
COMMENT ON COLUMN app.umbral_riesgo.umbral_medio IS 'IR desde el cual el nivel es medio (entre 0 y 1, menor que el umbral alto).';
COMMENT ON COLUMN app.umbral_riesgo.umbral_alto IS 'IR desde el cual el nivel es alto y se genera una alerta (entre 0 y 1).';
COMMENT ON COLUMN app.umbral_riesgo.actualizado_en IS 'Fecha y hora del último cambio de los umbrales.';
COMMENT ON COLUMN app.umbral_riesgo.actualizado_por IS 'Usuario que hizo el último cambio de los umbrales. Vacío si conservan los valores iniciales.';

-- ------------------------------------------------------------- alerta
COMMENT ON TABLE  app.alerta IS 'Alertas de productos en riesgo: las crea el ETL cuando el nivel es alto (automáticas) o las envía la jefatura con una instrucción (RF-39). El personal las revisa y las atiende registrando la acción (RF-41).';
COMMENT ON COLUMN app.alerta.alerta_id IS 'Llave sustituta de la alerta (autoincremental).';
COMMENT ON COLUMN app.alerta.producto_key IS 'Producto en riesgo (dimensión producto del DW).';
COMMENT ON COLUMN app.alerta.fecha_key IS 'Fecha de cálculo del índice que originó la alerta (dimensión tiempo del DW).';
COMMENT ON COLUMN app.alerta.indice_riesgo IS 'IR del producto en esa fecha de cálculo (entre 0 y 1).';
COMMENT ON COLUMN app.alerta.unidades_riesgo IS 'UR del producto en esa fecha de cálculo: unidades que habría que retirar si no se actúa.';
COMMENT ON COLUMN app.alerta.estado IS 'pendiente: sin revisar; revisada: alguien la vio; atendida: se registró la acción realizada.';
COMMENT ON COLUMN app.alerta.usuario_id IS 'Usuario que hizo el último cambio de estado (la revisó o la atendió). Vacío mientras está pendiente.';
COMMENT ON COLUMN app.alerta.creada_en IS 'Fecha y hora de creación de la alerta.';
COMMENT ON COLUMN app.alerta.actualizada_en IS 'Fecha y hora del último cambio (estado, instrucción o nuevo cálculo del índice).';
COMMENT ON COLUMN app.alerta.comentario IS 'Comentario de la jefatura que acompaña la instrucción (opcional).';
COMMENT ON COLUMN app.alerta.enviada_por IS 'Usuario de jefatura o administración que envió la instrucción. Vacío si no hay instrucción.';
COMMENT ON COLUMN app.alerta.enviada_en IS 'Fecha y hora en que se envió la instrucción. Vacío si no hay instrucción.';
COMMENT ON COLUMN app.alerta.unidades_accion IS 'Unidades retiradas, rebajadas o reubicadas al atender. Con sin_accion es 0 o vacío.';
COMMENT ON COLUMN app.alerta.comentario_atencion IS 'Comentario del trabajador al atender la alerta (opcional).';

-- ------------------------------------------------------------- registro_acceso
COMMENT ON COLUMN app.registro_acceso.acceso_id IS 'Llave sustituta del intento (autoincremental).';
COMMENT ON COLUMN app.registro_acceso.fecha IS 'Fecha y hora del intento de inicio de sesión.';
COMMENT ON COLUMN app.registro_acceso.username IS 'Nombre de usuario ingresado, en minúsculas (aunque no exista).';
COMMENT ON COLUMN app.registro_acceso.usuario_id IS 'Usuario al que corresponde el nombre ingresado. Vacío si no existe ningún usuario con ese nombre.';
COMMENT ON COLUMN app.registro_acceso.exito IS 'Verdadero si la contraseña era correcta y el usuario estaba activo.';
COMMENT ON COLUMN app.registro_acceso.ip IS 'Dirección IP de origen de la solicitud, tal como la recibe la API (IPv4 o IPv6).';
COMMENT ON COLUMN app.registro_acceso.agente IS 'Encabezado User-Agent del cliente (app, navegador o herramienta), hasta 300 caracteres.';

-- ------------------------------------------------------------- etl_ejecucion
COMMENT ON TABLE  app.etl_ejecucion IS 'Bitácora del ETL (RF-12): una fila por ejecución, con su estado y totales. Resumen en app.v_bitacora_etl.';
COMMENT ON COLUMN app.etl_ejecucion.ejecucion_id IS 'Llave sustituta de la ejecución (autoincremental). Los hechos del DW la guardan en ejecucion_id, sin llave foránea.';
COMMENT ON COLUMN app.etl_ejecucion.inicio IS 'Fecha y hora de inicio.';
COMMENT ON COLUMN app.etl_ejecucion.fin IS 'Fecha y hora de término. Vacío mientras está en curso.';
COMMENT ON COLUMN app.etl_ejecucion.origen IS 'manual: la ejecutó una persona; programada: la ejecutó la carga diaria automática.';
COMMENT ON COLUMN app.etl_ejecucion.estado IS 'en_curso; exitoso: sin rechazos; con_rechazos: hubo registros rechazados; con_errores: algún archivo no se pudo leer; fallido: la ejecución se interrumpió y se deshizo.';
COMMENT ON COLUMN app.etl_ejecucion.archivos_procesados IS 'Archivos leídos y cargados en esta ejecución.';
COMMENT ON COLUMN app.etl_ejecucion.archivos_omitidos IS 'Archivos que no se cargaron porque ya se habían procesado antes (mismo hash SHA-256, RF-13).';
COMMENT ON COLUMN app.etl_ejecucion.registros_leidos IS 'Filas de datos leídas de los archivos procesados.';
COMMENT ON COLUMN app.etl_ejecucion.registros_validos IS 'Filas que pasaron la validación.';
COMMENT ON COLUMN app.etl_ejecucion.registros_rechazados IS 'Filas rechazadas por la validación (detalle en app.etl_rechazo).';
COMMENT ON COLUMN app.etl_ejecucion.registros_insertados IS 'Filas válidas nuevas en la base (en productos y calendario de retiro, también las que cambiaron).';
COMMENT ON COLUMN app.etl_ejecucion.registros_existentes IS 'Filas válidas que ya estaban en la base con la misma llave, por lo que no se agregaron.';
COMMENT ON COLUMN app.etl_ejecucion.fecha_calculo IS 'Fecha de corte del índice de riesgo calculado en esta ejecución.';
COMMENT ON COLUMN app.etl_ejecucion.productos_evaluados IS 'Productos a los que se calculó el índice.';
COMMENT ON COLUMN app.etl_ejecucion.alertas_generadas IS 'Productos que quedaron en riesgo alto en el cálculo.';
COMMENT ON COLUMN app.etl_ejecucion.mensaje IS 'Errores de archivo o causa de la falla. Vacío si no hubo.';

-- ------------------------------------------------------------- etl_archivo
COMMENT ON TABLE  app.etl_archivo IS 'Archivos procesados por el ETL: una fila por archivo cargado, con su hash para no cargarlo dos veces (RF-13).';
COMMENT ON COLUMN app.etl_archivo.archivo_id IS 'Llave sustituta del archivo (autoincremental).';
COMMENT ON COLUMN app.etl_archivo.ejecucion_id IS 'Ejecución que procesó el archivo.';
COMMENT ON COLUMN app.etl_archivo.nombre IS 'Nombre del archivo.';
COMMENT ON COLUMN app.etl_archivo.tipo IS 'Tipo de archivo: calendario_retiro, productos, stock, ventas o merma.';
COMMENT ON COLUMN app.etl_archivo.hash_sha256 IS 'Hash SHA-256 del contenido (único): un archivo con el mismo contenido se omite.';
COMMENT ON COLUMN app.etl_archivo.filas_leidas IS 'Filas de datos leídas del archivo.';
COMMENT ON COLUMN app.etl_archivo.filas_validas IS 'Filas que pasaron la validación.';
COMMENT ON COLUMN app.etl_archivo.filas_rechazadas IS 'Filas rechazadas (detalle en app.etl_rechazo).';
COMMENT ON COLUMN app.etl_archivo.filas_insertadas IS 'Filas válidas nuevas en la base (en productos y calendario de retiro, también las que cambiaron).';
COMMENT ON COLUMN app.etl_archivo.procesado_en IS 'Fecha y hora en que se procesó.';

-- ------------------------------------------------------------- etl_rechazo
COMMENT ON TABLE  app.etl_rechazo IS 'Registros rechazados por el ETL (RF-10, RF-11): una fila por registro con su motivo, o por archivo si no se pudo leer.';
COMMENT ON COLUMN app.etl_rechazo.rechazo_id IS 'Llave sustituta del rechazo (autoincremental).';
COMMENT ON COLUMN app.etl_rechazo.ejecucion_id IS 'Ejecución en que se produjo el rechazo.';
COMMENT ON COLUMN app.etl_rechazo.archivo IS 'Nombre del archivo de origen.';
COMMENT ON COLUMN app.etl_rechazo.tipo IS 'Tipo de archivo: calendario_retiro, productos, stock, ventas o merma.';
COMMENT ON COLUMN app.etl_rechazo.fila IS 'Número de fila en el archivo (1 = encabezado). Vacío si se rechazó el archivo completo.';
COMMENT ON COLUMN app.etl_rechazo.motivo IS 'Motivo del rechazo (ej.: fecha futura, SKU que no existe en el maestro, registro duplicado).';
COMMENT ON COLUMN app.etl_rechazo.datos IS 'Valores originales de la fila rechazada, como documento JSON. Vacío si se rechazó el archivo completo.';
