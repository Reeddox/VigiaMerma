"""Notificaciones push al personal de sala con Firebase Cloud Messaging (RF-40).

Después de calcular el índice, el ETL envía una sola notificación por área que tenga
alertas automáticas nuevas, p. ej. «3 productos en riesgo alto en Lácteos», al tema
``area_<código>`` al que la app suscribe a los operativos de esa área.

El envío es opcional y nunca hace fallar la carga:
- sin la variable FIREBASE_CREDENCIALES (ruta de la clave de la cuenta de servicio),
  no se envía nada;
- si Firebase responde con un error, queda en el log y la carga sigue.
"""
from __future__ import annotations

import logging
import re

from .config import credenciales_firebase

log = logging.getLogger("merma_etl.notificaciones")

PREFIJO_TEMA = "area_"
_TEMA_VALIDO = re.compile(r"[a-zA-Z0-9\-_.~%]+")   # caracteres que FCM acepta en un tema

_app_firebase = None


def tema_de_area(area: str) -> str:
    """Tema de FCM del área: ``area_<código>`` (el mismo que usan la API y la app)."""
    tema = PREFIJO_TEMA + area
    if not area or not _TEMA_VALIDO.fullmatch(tema):
        raise ValueError(f"Código de área inválido para un tema de FCM: {area!r}")
    return tema


def texto_riesgo_alto(cantidad: int, nombre_area: str) -> str:
    """«1 producto en riesgo alto en Carnes» / «3 productos en riesgo alto en Lácteos»."""
    productos = "producto" if cantidad == 1 else "productos"
    return f"{cantidad} {productos} en riesgo alto en {nombre_area}"


def _app():
    """Inicia Firebase la primera vez que se necesita."""
    global _app_firebase
    if _app_firebase is None:
        import firebase_admin
        from firebase_admin import credentials
        _app_firebase = firebase_admin.initialize_app(
            credentials.Certificate(credenciales_firebase()), name="vigiamerma-etl")
    return _app_firebase


def _enviar(mensajes: list) -> int:
    """Envía los mensajes a Firebase y devuelve cuántos aceptó. Las pruebas lo reemplazan."""
    from firebase_admin import messaging
    respuesta = messaging.send_each(mensajes, app=_app())
    for r in respuesta.responses:
        if not r.success:
            log.warning("Firebase rechazó una notificación: %s", r.exception)
    return respuesta.success_count


def _mensaje(area: str, titulo: str, cuerpo: str):
    from firebase_admin import messaging
    return messaging.Message(
        topic=tema_de_area(area),
        notification=messaging.Notification(title=titulo, body=cuerpo),
        data={"pestana": "alertas", "tipo": "riesgo_alto"},   # la app abre la pestaña Alertas
        android=messaging.AndroidConfig(
            priority="high", notification=messaging.AndroidNotification(channel_id="alertas")),
    )


def notificar_riesgo_alto(nuevas_por_area: list[tuple[str, str, int]]) -> int:
    """Una notificación por área con alertas automáticas nuevas: [(código, nombre, cantidad)].

    Devuelve cuántas aceptó Firebase. Nunca lanza una excepción."""
    nuevas = [(codigo, nombre, n) for codigo, nombre, n in nuevas_por_area if n > 0]
    if not nuevas:
        return 0
    if not credenciales_firebase():
        log.debug("Sin FIREBASE_CREDENCIALES: no se envían notificaciones")
        return 0
    try:
        mensajes = [_mensaje(codigo, "Productos en riesgo alto", texto_riesgo_alto(n, nombre))
                    for codigo, nombre, n in nuevas]
        enviadas = _enviar(mensajes)
        log.info("Notificaciones de riesgo alto enviadas: %d de %d áreas", enviadas, len(nuevas))
        return enviadas
    except Exception:  # noqa: BLE001 - un error de envío nunca debe hacer fallar la carga
        log.warning("No se pudieron enviar las notificaciones de riesgo alto", exc_info=True)
        return 0
