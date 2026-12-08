"""Orquestación de una ejecución del ETL (manual o programada).

Por cada archivo de la carpeta de entrada, en orden de carga:
  1. Si ya se procesó (mismo hash SHA-256) se omite → solo datos nuevos (RF-13).
  2. Se copia tal cual a staging (RF-06 a RF-08).
  3. Se valida y estandariza; los rechazos quedan en app.etl_rechazo (RF-10, RF-11).
  4. Los válidos se cargan al DW sin duplicar (ON CONFLICT DO NOTHING).
  5. Se registra el archivo. Cada archivo es una transacción independiente.
Al final se calcula el índice de riesgo, se generan alertas y se cierra la bitácora (RF-12).
Luego se envía una notificación push por área con alertas automáticas nuevas (RF-40); si
el envío falla, la carga no falla.
"""
from __future__ import annotations

import logging
from dataclasses import asdict, dataclass, field
from datetime import date
from pathlib import Path

from . import carga, notificaciones
from .config import hoy as hoy_local
from .db import conectar
from .extraccion import ErrorArchivo, hash_archivo, leer_archivo, listar_archivos
from .validacion import validar

log = logging.getLogger("merma_etl")


@dataclass
class ResumenEjecucion:
    ejecucion_id: int = 0
    estado: str = "en_curso"
    archivos_procesados: int = 0
    archivos_omitidos: int = 0
    registros_leidos: int = 0
    registros_validos: int = 0
    registros_rechazados: int = 0
    registros_insertados: int = 0
    registros_existentes: int = 0
    fecha_calculo: date | None = None
    productos_evaluados: int = 0
    alertas_generadas: int = 0
    notificaciones_enviadas: int = 0
    errores_archivo: list[str] = field(default_factory=list)

    def contadores(self) -> dict:
        d = asdict(self)
        # notificaciones_enviadas no es una columna de la bitácora: se informa solo en la consola
        for k in ("ejecucion_id", "estado", "errores_archivo", "notificaciones_enviadas"):
            d.pop(k)
        return d


def ejecutar_etl(url: str, carpeta: Path, origen: str = "manual", hoy: date | None = None,
                 fecha_calculo: date | None = None, notificar: bool = True) -> ResumenEjecucion:
    """Carga los archivos de `carpeta`, calcula el índice y, si `notificar`, envía las
    notificaciones push de las alertas nuevas (RF-40). Con notificar=False las alertas se
    crean igual, pero no se avisa (p. ej. al cargar días atrasados)."""
    hoy = hoy or hoy_local()
    resumen = ResumenEjecucion()
    with conectar(url) as conn:
        resumen.ejecucion_id = carga.iniciar_ejecucion(conn, origen)
        log.info("Ejecución %s iniciada (%s) sobre %s", resumen.ejecucion_id, origen, carpeta)
        try:
            carga.limpiar_staging(conn)
            for ruta, tipo in listar_archivos(Path(carpeta)):
                _procesar_archivo(conn, ruta, tipo, hoy, resumen)

            resumen.fecha_calculo, resumen.productos_evaluados, resumen.alertas_generadas = \
                carga.calcular_indice(conn, resumen.ejecucion_id, fecha_calculo)
            nuevas = carga.alertas_nuevas_por_area(conn, resumen.fecha_calculo)
            conn.commit()

            if resumen.errores_archivo:
                resumen.estado = "con_errores"
            elif resumen.registros_rechazados:
                resumen.estado = "con_rechazos"
            else:
                resumen.estado = "exitoso"
            mensaje = "; ".join(resumen.errores_archivo) or None
            carga.finalizar_ejecucion(conn, resumen.ejecucion_id, resumen.estado, resumen.contadores(), mensaje)
            # Después de guardar todo: un error aquí nunca deshace la carga (RF-40)
            if notificar:
                resumen.notificaciones_enviadas = notificaciones.notificar_riesgo_alto(nuevas)
        except Exception as exc:
            conn.rollback()
            resumen.estado = "fallido"
            carga.finalizar_ejecucion(conn, resumen.ejecucion_id, "fallido", resumen.contadores(),
                                      f"{type(exc).__name__}: {exc}")
            log.exception("La ejecución %s falló", resumen.ejecucion_id)
            raise
    log.info("Ejecución %s terminada: %s", resumen.ejecucion_id, resumen.estado)
    return resumen


def _procesar_archivo(conn, ruta: Path, tipo: str, hoy: date, resumen: ResumenEjecucion) -> None:
    huella = hash_archivo(ruta)
    if carga.archivo_ya_procesado(conn, huella):
        resumen.archivos_omitidos += 1
        log.debug("Omitido (ya cargado): %s", ruta.name)
        return
    try:
        crudo = leer_archivo(ruta, tipo)
    except ErrorArchivo as exc:
        resumen.errores_archivo.append(str(exc))
        conn.execute("INSERT INTO app.etl_rechazo (ejecucion_id, archivo, tipo, fila, motivo) "
                     "VALUES (%s, %s, %s, NULL, %s)", (resumen.ejecucion_id, ruta.name, tipo, str(exc)))
        conn.commit()
        log.warning("Archivo no procesado: %s", exc)
        return

    carga.copiar_a_staging(conn, tipo, crudo, ruta.name, resumen.ejecucion_id)
    ctx = carga.obtener_contexto(conn, hoy)  # se relee: el archivo anterior pudo agregar productos
    resultado = validar(crudo, tipo, ctx)
    carga.registrar_rechazos(conn, resumen.ejecucion_id, ruta.name, tipo, resultado.rechazos)
    insertados = carga.cargar_validos(conn, tipo, resultado.validos, resumen.ejecucion_id)
    carga.registrar_archivo(conn, resumen.ejecucion_id, ruta.name, tipo, huella, resultado.leidos,
                            len(resultado.validos), len(resultado.rechazos), insertados)
    conn.commit()

    resumen.archivos_procesados += 1
    resumen.registros_leidos += resultado.leidos
    resumen.registros_validos += len(resultado.validos)
    resumen.registros_rechazados += len(resultado.rechazos)
    resumen.registros_insertados += insertados
    resumen.registros_existentes += len(resultado.validos) - insertados
    log.info("%-28s leídos=%4d válidos=%4d rechazados=%3d nuevos=%4d", ruta.name, resultado.leidos,
             len(resultado.validos), len(resultado.rechazos), insertados)
