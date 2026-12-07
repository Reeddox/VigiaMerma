"""Notificaciones push al personal de sala con Firebase Cloud Messaging (RF-40).

La app suscribe a cada usuario operativo a un tema por cada una de sus áreas
(``area_lacteos``, ``area_carnes``, ...), así que basta enviar al tema del área: no se
guardan tokens de los teléfonos en la base.

El envío es opcional y nunca hace fallar la operación que lo origina:
- sin la variable FIREBASE_CREDENCIALES (ruta de la clave de la cuenta de servicio),
  no se envía nada;
- si Firebase responde con un error, queda en el log y se sigue.

El texto de las notificaciones no lleva datos sensibles (ni usuarios ni costos).
"""
from __future__ import annotations

import logging
import re

from .config import config

log = logging.getLogger("vigiamerma.notificaciones")

PREFIJO_TEMA = "area_"
# Caracteres que FCM acepta en el nombre de un tema
_TEMA_VALIDO = re.compile(r"[a-zA-Z0-9\-_.~%]+")
# Firebase limita el título y el cuerpo; se recortan para que el envío no falle por largo
LARGO_TITULO = 65
LARGO_MENSAJE = 240

_app_firebase = None


def tema_de_area(area: str) -> str:
    """Tema de FCM al que se suscriben los operativos del área: ``area_<código>``."""
    tema = PREFIJO_TEMA + area
    if not area or not _TEMA_VALIDO.fullmatch(tema):
        raise ValueError(f"Código de área inválido para un tema de FCM: {area!r}")
    return tema


def configuradas() -> bool:
    """``True`` si hay credenciales de Firebase, es decir, si se envían notificaciones."""
    return bool(config.firebase_credenciales)


def _app():
    """Inicia Firebase la primera vez que se necesita (no al arrancar la API)."""
    global _app_firebase
    if _app_firebase is None:
        import firebase_admin
        from firebase_admin import credentials
        _app_firebase = firebase_admin.initialize_app(
            credentials.Certificate(config.firebase_credenciales), name="vigiamerma-api")
    return _app_firebase


def _enviar(mensajes: list) -> int:
    """Envía los mensajes a Firebase y devuelve cuántos aceptó. Las pruebas lo reemplazan."""
    from firebase_admin import messaging
    respuesta = messaging.send_each(mensajes, app=_app())
    for r in respuesta.responses:
        if not r.success:
            log.warning("Firebase rechazó una notificación: %s", r.exception)
    return respuesta.success_count


def _mensaje(tema: str, titulo: str, cuerpo: str, datos: dict[str, str]):
    from firebase_admin import messaging
    return messaging.Message(
        topic=tema,
        notification=messaging.Notification(title=titulo[:LARGO_TITULO], body=cuerpo[:LARGO_MENSAJE]),
        # La app abre la pestaña Alertas al tocar la notificación
        data={"pestana": "alertas", **datos},
        android=messaging.AndroidConfig(
            priority="high", notification=messaging.AndroidNotification(channel_id="alertas")),
    )


def enviar_a_areas(areas: list[str], titulo: str, cuerpo: str, datos: dict[str, str] | None = None) -> int:
    """Envía la misma notificación al tema de cada área. Devuelve cuántas se enviaron.

    Nunca lanza una excepción: sin credenciales devuelve 0 y un error queda en el log."""
    if not areas:
        return 0
    if not configuradas():
        log.debug("Sin FIREBASE_CREDENCIALES: no se envía la notificación %r", titulo)
        return 0
    try:
        mensajes = [_mensaje(tema_de_area(a), titulo, cuerpo, datos or {}) for a in areas]
        enviadas = _enviar(mensajes)
        log.info("Notificación %r enviada a %d de %d áreas", titulo, enviadas, len(areas))
        return enviadas
    except Exception:  # noqa: BLE001 - un error de envío nunca debe romper la operación
        log.warning("No se pudo enviar la notificación %r a %s", titulo, areas, exc_info=True)
        return 0


def enviar_a_area(area: str, titulo: str, cuerpo: str, datos: dict[str, str] | None = None) -> bool:
    """Envía una notificación al tema de un área. ``True`` si Firebase la aceptó."""
    return enviar_a_areas([area], titulo, cuerpo, datos) == 1
