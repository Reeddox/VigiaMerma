"""Carga programada de la base mixta (RF-13): genera y carga los días que falten.

La ejecuta todos los días el flujo .github/workflows/etl_diario.yml:

* Los días pendientes van desde el día siguiente al último cierre cargado hasta ayer,
  en hora de Chile. Si una ejecución falló, la siguiente se pone al día. Un día ya
  cargado no se repite, porque el próximo día se calcula siempre desde la base.
* Cada día se genera en una carpeta temporal que se borra al terminar: los archivos
  tienen SKU reales y no deben quedar en el equipo que ejecuta el flujo.
* Solo notifica la carga del día actual, es decir, la de ayer, que deja el índice de hoy.
  Los días de recuperación se cargan sin notificaciones push.
"""
from __future__ import annotations

import logging
import tempfile
from dataclasses import dataclass, field
from datetime import date, timedelta
from pathlib import Path

from .config import hoy as hoy_local

log = logging.getLogger(__name__)


def dias_pendientes(ultimo_cierre: date | None, hoy: date) -> list[date]:
    """Días por generar: desde el siguiente al último cierre hasta ayer (inclusive)."""
    if ultimo_cierre is None:
        raise ValueError("la base no tiene inventario cargado: cargue primero la base mixta histórica")
    ayer = hoy - timedelta(days=1)
    n = (ayer - ultimo_cierre).days
    return [ultimo_cierre + timedelta(days=k) for k in range(1, n + 1)]


def debe_notificar(dia: date, hoy: date) -> bool:
    """Solo se notifica la carga del cierre de ayer (la del día actual)."""
    return dia == hoy - timedelta(days=1)


@dataclass
class DiaCargado:
    fecha: date
    ejecucion_id: int
    estado: str
    registros: int
    rechazados: int
    alertas: int
    acciones_aplicadas: int
    notificado: bool
    notificaciones: int


@dataclass
class ResumenPuestaAlDia:
    ultimo_cierre_inicial: date | None = None
    dias: list[DiaCargado] = field(default_factory=list)

    @property
    def registros(self) -> int:
        return sum(d.registros for d in self.dias)

    @property
    def rechazados(self) -> int:
        return sum(d.rechazados for d in self.dias)


def ponerse_al_dia(url: str, hoy: date | None = None, origen: str = "programada",
                   notificar: bool = True) -> ResumenPuestaAlDia:
    """Genera y carga, en orden, todos los días pendientes.

    Si un día falla, se detiene (lanza la excepción): la próxima ejecución lo retoma."""
    import psycopg

    from .generador_mixto import generar_dia, ultimo_cierre
    from .pipeline import ejecutar_etl

    hoy = hoy or hoy_local()
    with psycopg.connect(url) as conn:
        ultimo = ultimo_cierre(conn)
    resumen = ResumenPuestaAlDia(ultimo_cierre_inicial=ultimo)
    for dia in dias_pendientes(ultimo, hoy):
        aviso = notificar and debe_notificar(dia, hoy)
        with tempfile.TemporaryDirectory(prefix="vigiamerma_") as tmp:
            g = generar_dia(url, None, dia, salida=Path(tmp))
            r = ejecutar_etl(url, Path(tmp), origen, hoy=hoy, notificar=aviso)
        log.info("Día %s cargado en la ejecución %s (%s)", dia, r.ejecucion_id, r.estado)
        resumen.dias.append(DiaCargado(
            fecha=dia, ejecucion_id=r.ejecucion_id, estado=r.estado, registros=r.registros_leidos,
            rechazados=r.registros_rechazados, alertas=r.alertas_generadas,
            acciones_aplicadas=len(g["aplicadas"]), notificado=aviso, notificaciones=r.notificaciones_enviadas))
        if r.estado == "fallido":
            break
    return resumen
