"""Importación de Excel desde el portal web (jefatura y administrador).

La API recibe el archivo, lo guarda en Supabase Storage y activa el flujo «Importación» de GitHub
Actions, que lo pasa por el mismo ETL de siempre. El portal consulta el avance en
GET /importaciones/{id}. Contrato para el portal: docs/importacion/contrato_portal.md.
"""
from __future__ import annotations

import json
from datetime import timedelta
from pathlib import Path

import psycopg
from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile, status
from fastapi.responses import FileResponse, JSONResponse

from .. import importacion as imp
from ..db import obtener_conexion
from ..seguridad import requiere_rol

router = APIRouter(prefix="/importaciones", tags=["Importaciones"])

_jefatura_o_admin = requiere_rol("jefatura", "administrador")
PLANTILLA = Path(__file__).resolve().parents[1] / "estaticos" / "plantilla_importacion.xlsx"


def _estado(servicios: imp.Servicios, id_importacion: str) -> dict | None:
    contenido = servicios.storage.leer(imp.ruta_estado(id_importacion))
    if contenido is None:
        return None
    try:
        return json.loads(contenido)
    except ValueError:
        return None


def _no_disponible(exc: imp.ErrorServicio) -> HTTPException:
    return HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, str(exc))


@router.get("/cierre", summary="Último cierre cargado y fecha de cálculo de una importación")
def cierre(_u: dict = Depends(_jefatura_o_admin), _s: imp.Servicios = Depends(imp.obtener_servicios),
           conn: psycopg.Connection = Depends(obtener_conexion)):
    """ultimo_cierre: fecha del último stock cargado (mismo criterio que el ETL diario). Una
    importación acepta fechas hasta ese día, y recalcula el índice de fecha_calculo = ultimo_cierre + 1."""
    ultimo = conn.execute("SELECT max(t.fecha) AS f FROM dw.hechos_inventario i "
                          "JOIN dw.dim_tiempo t USING (fecha_key)").fetchone()["f"]
    return {"ultimo_cierre": ultimo, "fecha_calculo": ultimo + timedelta(days=1) if ultimo else None}


@router.get("/plantilla", summary="Plantilla en blanco (.xlsx)")
def plantilla(_u: dict = Depends(_jefatura_o_admin), _s: imp.Servicios = Depends(imp.obtener_servicios)):
    return FileResponse(PLANTILLA, media_type=imp.TIPO_XLSX, filename="plantilla_importacion_vigiamerma.xlsx")


@router.get("", summary="Historial de importaciones, de la más reciente a la más antigua")
def historial(limite: int = Query(20, ge=1, le=100), _u: dict = Depends(_jefatura_o_admin),
              servicios: imp.Servicios = Depends(imp.obtener_servicios)):
    momento = imp.ahora()
    try:
        filas = []
        for id_importacion in servicios.storage.listar_ids()[:limite]:
            estado = _estado(servicios, id_importacion)
            if estado is not None:
                filas.append(imp.resumen(imp.como_se_ve(estado, momento)))
    except imp.ErrorServicio as exc:
        raise _no_disponible(exc) from None
    return filas


@router.post("", status_code=status.HTTP_202_ACCEPTED, summary="Subir un Excel para importar",
             responses={409: {"description": "Hay otra importación en curso"}})
def subir(archivo: UploadFile = File(..., description="Archivo .xlsx de hasta 5 MB"),
          usuario: dict = Depends(_jefatura_o_admin),
          servicios: imp.Servicios = Depends(imp.obtener_servicios),
          conn: psycopg.Connection = Depends(obtener_conexion)):
    nombre = Path(archivo.filename or "").name[:200]
    if not nombre.lower().endswith(".xlsx"):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Solo se aceptan archivos Excel .xlsx")
    contenido = archivo.file.read(imp.TAMANO_MAXIMO + 1)
    if len(contenido) > imp.TAMANO_MAXIMO:
        raise HTTPException(413, "El archivo supera el máximo de 5 MB")
    if not contenido.startswith(imp.FIRMA_ZIP):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "El archivo no es un Excel .xlsx válido")

    # Una sola importación a la vez (ver CLAVE_BLOQUEO_IMPORTACION). GitHub deja solo una
    # ejecución esperando por grupo de concurrencia: una tercera podría cancelar la que espera,
    # que podría ser el ETL diario.
    en_curso = HTTPException(status.HTTP_409_CONFLICT, "Hay una importación en curso; espera a que termine")
    if not conn.execute("SELECT pg_try_advisory_xact_lock(%s) AS ok", (imp.CLAVE_BLOQUEO_IMPORTACION,)).fetchone()["ok"]:
        raise en_curso
    momento = imp.ahora()
    try:
        for id_previo in servicios.storage.listar_ids()[:imp.RECIENTES_A_REVISAR]:
            previo = _estado(servicios, id_previo)
            if imp.bloquea(previo, momento):
                raise en_curso
            if previo and imp.sin_avance(previo, momento):  # se deja registrada como fallida
                servicios.storage.subir(imp.ruta_estado(id_previo),
                                        _json(imp.marcar_fallida(previo, imp.MENSAJE_SIN_AVANCE, momento)),
                                        "application/json")
    except imp.ErrorServicio as exc:
        raise _no_disponible(exc) from None

    id_importacion = imp.nuevo_id(momento)
    estado = imp.estado_inicial(id_importacion, usuario["username"], nombre, momento)
    try:
        servicios.storage.subir(imp.ruta_archivo(id_importacion), contenido, imp.TIPO_XLSX)
        servicios.storage.subir(imp.ruta_estado(id_importacion), _json(estado), "application/json")
        servicios.github.activar(id_importacion)
    except imp.ErrorServicio as exc:
        _registrar_fallo(servicios, estado, str(exc))
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE,
                            f"No se pudo iniciar la importación: {exc}. Intenta de nuevo en unos minutos.") from None
    return JSONResponse({"id": id_importacion, "estado": estado["estado"]}, status_code=status.HTTP_202_ACCEPTED)


@router.get("/{id_importacion}", summary="Estado y resultado de una importación")
def detalle(id_importacion: str, _u: dict = Depends(_jefatura_o_admin),
            servicios: imp.Servicios = Depends(imp.obtener_servicios)):
    if not imp.PATRON_ID.match(id_importacion):
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe la importación")
    try:
        estado = _estado(servicios, id_importacion)
    except imp.ErrorServicio as exc:
        raise _no_disponible(exc) from None
    if estado is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No existe la importación")
    return imp.como_se_ve(estado, imp.ahora())


def _json(datos: dict) -> bytes:
    return json.dumps(datos, ensure_ascii=False, default=str).encode("utf-8")


def _registrar_fallo(servicios: imp.Servicios, estado: dict, motivo: str) -> None:
    """Deja la importación como fallida y borra el Excel, si se alcanzó a subir. Es el mejor
    esfuerzo: si el almacenamiento tampoco responde, no hay dónde dejarlo."""
    fallida = imp.marcar_fallida(estado, f"No se pudo iniciar la importación: {motivo}", imp.ahora())
    try:
        servicios.storage.subir(imp.ruta_estado(estado["id"]), _json(fallida), "application/json")
    except imp.ErrorServicio:
        pass
    try:
        servicios.storage.borrar([imp.ruta_archivo(estado["id"])])
    except imp.ErrorServicio:
        pass
