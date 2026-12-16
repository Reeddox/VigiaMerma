"""Importación de Excel desde el portal web: Supabase Storage, GitHub Actions y estados.

Flujo: portal → API → Storage (bucket privado) → GitHub Actions (importacion.yml) → el mismo ETL
de siempre → resultado en Storage → portal.

Por cada importación el bucket guarda:
  <id>/archivo.xlsx   el Excel subido; el flujo lo borra siempre al terminar
  <id>/estado.json    estado y resultado; se conserva y sirve como historial

Solo la API y el flujo acceden al bucket, con la clave de servicio de Supabase, que vive en el
servidor y nunca se entrega al portal. Las importaciones no usan tablas propias: el historial
son los estado.json, y la carga queda registrada en la bitácora del ETL como cualquier otra.
"""
from __future__ import annotations

import re
import secrets
import string
from dataclasses import dataclass
from datetime import datetime, timedelta

import httpx
from fastapi import HTTPException, status

from .config import config

BUCKET = "importaciones"
FLUJO = "importacion.yml"

# Id: fecha y hora de Chile + 4 caracteres aleatorios (p. ej. 20261217-110312-ab12). Ordenar los
# id como texto los ordena por fecha. El flujo valida el mismo formato antes de usarlo.
PATRON_ID = re.compile(r"^\d{8}-\d{6}-[a-z0-9]{4}$")

EN_CURSO = ("en_cola", "procesando")
FINALES = ("terminado", "terminado_con_rechazos", "rechazado", "ya_procesado", "fallido")
# Una importación en curso sin cambios en estado.json por más de este tiempo se da por fallida:
# el flujo tiene un tiempo máximo de 15 minutos, así que ya no va a avanzar.
MINUTOS_SIN_AVANCE = 15
MENSAJE_SIN_AVANCE = ("La importación no avanzó en 15 minutos y se dio por fallida. "
                      "Revisa el flujo Importación en GitHub Actions y vuelve a subir el archivo.")
# Cuántas importaciones recientes se revisan para decidir si hay una en curso (solo puede
# haber una a la vez, así que basta con las últimas).
RECIENTES_A_REVISAR = 5

# Clave del bloqueo consultivo de PostgreSQL (pg_try_advisory_xact_lock) que toma POST
# /importaciones mientras revisa si hay otra en curso, sube el archivo y activa el flujo. Evita que
# dos solicitudes simultáneas pasen la revisión a la vez. Es un número fijo arbitrario, exclusivo
# de este uso: los 8 bytes ASCII de "VMIMPORT" leídos como entero (cabe en un bigint positivo).
# El bloqueo vive solo en memoria de la base y se libera al terminar la transacción de la
# solicitud: no crea tablas ni deja datos.
CLAVE_BLOQUEO_IMPORTACION = int.from_bytes(b"VMIMPORT", "big")  # = 6218707256877208148

TAMANO_MAXIMO = 5 * 1024 * 1024  # 5 MB
FIRMA_ZIP = b"PK\x03\x04"         # un .xlsx es un ZIP
TIPO_XLSX = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"


class ErrorServicio(Exception):
    """Storage o GitHub no respondieron como se esperaba. El mensaje es apto para el usuario."""


# ---------------------------------------------------------------- Storage

class Storage:
    """Cliente mínimo de la API REST de Supabase Storage (con la clave de servicio)."""

    def __init__(self, url: str, clave: str, bucket: str = BUCKET, cliente: httpx.Client | None = None):
        self.base = f"{url}/storage/v1"
        self.bucket = bucket
        self.cliente = cliente or httpx.Client(timeout=30)
        self.cabeceras = {"Authorization": f"Bearer {clave}", "apikey": clave}

    def _pedir(self, metodo: str, ruta: str, **kw) -> httpx.Response:
        try:
            return self.cliente.request(metodo, f"{self.base}{ruta}", headers={**self.cabeceras,
                                                                                **kw.pop("headers", {})}, **kw)
        except httpx.HTTPError as exc:
            raise ErrorServicio(f"No se pudo conectar con el almacenamiento ({type(exc).__name__})") from None

    def subir(self, ruta: str, contenido: bytes, tipo: str) -> None:
        r = self._pedir("POST", f"/object/{self.bucket}/{ruta}", content=contenido,
                        headers={"Content-Type": tipo, "x-upsert": "true"})
        if r.status_code not in (200, 201):
            raise ErrorServicio(f"El almacenamiento rechazó el archivo (HTTP {r.status_code})")

    def leer(self, ruta: str) -> bytes | None:
        r = self._pedir("GET", f"/object/authenticated/{self.bucket}/{ruta}")
        if r.status_code == 200:
            return r.content
        if r.status_code in (400, 404):  # Supabase responde 400 o 404 cuando el objeto no existe
            return None
        raise ErrorServicio(f"No se pudo leer del almacenamiento (HTTP {r.status_code})")

    def listar_ids(self) -> list[str]:
        """Id de las importaciones (carpetas del bucket), de la más reciente a la más antigua."""
        r = self._pedir("POST", f"/object/list/{self.bucket}",
                        json={"prefix": "", "limit": 1000, "offset": 0,
                              "sortBy": {"column": "name", "order": "desc"}})
        if r.status_code != 200:
            raise ErrorServicio(f"No se pudo listar el almacenamiento (HTTP {r.status_code})")
        return sorted((e["name"] for e in r.json() if PATRON_ID.match(e.get("name", ""))), reverse=True)

    def borrar(self, rutas: list[str]) -> None:
        r = self._pedir("DELETE", f"/object/{self.bucket}", json={"prefixes": rutas})
        if r.status_code not in (200, 204):
            raise ErrorServicio(f"No se pudo borrar del almacenamiento (HTTP {r.status_code})")


# ---------------------------------------------------------------- GitHub

class GitHub:
    """Activa el flujo de importación con workflow_dispatch (token fine-grained, Actions: write)."""

    def __init__(self, token: str, repo: str, ref: str, cliente: httpx.Client | None = None):
        self.url = f"https://api.github.com/repos/{repo}/actions/workflows/{FLUJO}/dispatches"
        self.ref = ref
        self.cliente = cliente or httpx.Client(timeout=30)
        self.cabeceras = {"Accept": "application/vnd.github+json", "Authorization": f"Bearer {token}",
                          "X-GitHub-Api-Version": "2022-11-28"}

    def activar(self, id_importacion: str) -> None:
        try:
            r = self.cliente.post(self.url, headers=self.cabeceras,
                                  json={"ref": self.ref, "inputs": {"id": id_importacion}})
        except httpx.HTTPError as exc:
            raise ErrorServicio(f"No se pudo conectar con GitHub ({type(exc).__name__})") from None
        if r.status_code not in (200, 204):
            raise ErrorServicio(f"GitHub no activó el flujo de importación (HTTP {r.status_code})")


@dataclass
class Servicios:
    storage: Storage
    github: GitHub


def obtener_servicios() -> Servicios:
    """Dependencia de FastAPI. Sin las variables de entorno de la importación responde 503,
    sin afectar al resto de la API."""
    if not config.importacion_configurada:
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, "Importación no configurada")
    return Servicios(Storage(config.supabase_url, config.supabase_service_key),
                     GitHub(config.github_token_importacion, config.github_repo, config.github_ref))


# ---------------------------------------------------------------- estados

def ahora() -> datetime:
    return datetime.now(config.zona_horaria)


def nuevo_id(momento: datetime) -> str:
    sufijo = "".join(secrets.choice(string.ascii_lowercase + string.digits) for _ in range(4))
    return f"{momento:%Y%m%d-%H%M%S}-{sufijo}"


def ruta_archivo(id_importacion: str) -> str:
    return f"{id_importacion}/archivo.xlsx"


def ruta_estado(id_importacion: str) -> str:
    return f"{id_importacion}/estado.json"


def estado_inicial(id_importacion: str, usuario: str, archivo: str, momento: datetime) -> dict:
    marca = momento.isoformat(timespec="seconds")
    return {"id": id_importacion, "estado": "en_cola", "etapa": "recibido", "usuario": usuario,
            "archivo": archivo, "creado_en": marca, "actualizado_en": marca,
            "mensaje": "Archivo recibido. La importación está en cola.", "avisos": []}


def sin_avance(estado: dict, momento: datetime) -> bool:
    """True si está en curso pero lleva más de MINUTOS_SIN_AVANCE sin actualizarse."""
    if estado.get("estado") not in EN_CURSO:
        return False
    try:
        actualizado = datetime.fromisoformat(estado["actualizado_en"])
    except (KeyError, TypeError, ValueError):
        return True  # un estado ilegible no debe bloquear las importaciones
    if actualizado.tzinfo is None:
        actualizado = actualizado.replace(tzinfo=config.zona_horaria)
    return momento - actualizado > timedelta(minutes=MINUTOS_SIN_AVANCE)


def bloquea(estado: dict | None, momento: datetime) -> bool:
    """Una importación bloquea otra si está en cola o procesando y sigue avanzando."""
    return bool(estado) and estado.get("estado") in EN_CURSO and not sin_avance(estado, momento)


def como_se_ve(estado: dict, momento: datetime) -> dict:
    """Estado para mostrar: una en curso sin avance se muestra como fallida (sin escribirla)."""
    if sin_avance(estado, momento):
        return {**estado, "estado": "fallido", "mensaje": MENSAJE_SIN_AVANCE}
    return estado


def marcar_fallida(estado: dict, mensaje: str, momento: datetime) -> dict:
    return {**estado, "estado": "fallido", "mensaje": mensaje, "actualizado_en": momento.isoformat(timespec="seconds")}


def resumen(estado: dict) -> dict:
    """Fila del historial: lo esencial de estado.json, con los conteos sumados."""
    hojas = estado.get("hojas") or {}
    totales = {k: sum(int(h.get(k) or 0) for h in hojas.values())
               for k in ("recibidas", "cargadas", "rechazadas", "nuevas")}
    claves = ("id", "estado", "etapa", "usuario", "archivo", "creado_en", "actualizado_en", "mensaje",
              "ejecucion_id", "fecha_calculo")
    return {**{k: estado.get(k) for k in claves}, "totales": totales if hojas else None,
            "alertas": len(estado.get("alertas") or [])}
