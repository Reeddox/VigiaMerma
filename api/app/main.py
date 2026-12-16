"""API de VigiaMerma (FastAPI).

Ejecutar en local:  uvicorn app.main:app --reload
Documentación interactiva: http://localhost:8000/docs
"""
from __future__ import annotations

from contextlib import asynccontextmanager

import psycopg
from fastapi import Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware

from . import __version__
from .config import config
from .db import abrir_pool, cerrar_pool, obtener_conexion
from .esquemas import Salud
from .rutas import alertas, areas, auth, importaciones, notificaciones, productos, riesgo, usuarios


@asynccontextmanager
async def ciclo_de_vida(_app: FastAPI):
    config.validar()
    abrir_pool(config.database_url, config.pool_max)
    yield
    cerrar_pool()


app = FastAPI(
    title="VigiaMerma API",
    version=__version__,
    description="Gestión preventiva de merma en productos perecibles · Tottus Los Carrera.\n\n"
                "Para probar: **Authorize** con un usuario, o `POST /auth/login`.",
    lifespan=ciclo_de_vida,
)

if config.origenes_cors:  # solo hace falta para clientes web (la app Android no lo necesita)
    app.add_middleware(CORSMiddleware, allow_origins=config.origenes_cors,
                       allow_methods=["GET", "POST", "PATCH", "PUT"], allow_headers=["Authorization", "Content-Type"])

for modulo in (auth, riesgo, productos, alertas, notificaciones, areas, usuarios, importaciones):
    app.include_router(modulo.router)


@app.get("/salud", response_model=Salud, tags=["Sistema"], summary="Estado del servicio (sin autenticación)")
def salud(conn: psycopg.Connection = Depends(obtener_conexion)):
    """Usado por Render para saber si el servicio está vivo. No expone datos del negocio."""
    fila = conn.execute("SELECT max(fin) AS f FROM app.etl_ejecucion WHERE estado <> 'fallido'").fetchone()
    ultima = fila["f"].astimezone(config.zona_horaria) if fila["f"] else None
    return Salud(estado="ok", base_datos="ok", ultima_carga=ultima)
