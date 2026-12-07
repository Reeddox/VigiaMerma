"""Prepara una base de pruebas con el esquema y los datos de prueba del ETL (../datos)."""
import os
import sys
from datetime import date
from pathlib import Path
from urllib.parse import urlparse

import pytest

RAIZ = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(RAIZ / "datos"))

URL = os.getenv("TEST_DATABASE_URL")
if not URL:
    pytest.skip("defina TEST_DATABASE_URL (ver .env.example) para ejecutar las pruebas de la API",
                allow_module_level=True)
if "test" not in urlparse(URL).path:
    pytest.exit("Por seguridad, TEST_DATABASE_URL debe apuntar a una base con 'test' en el nombre", returncode=2)

# La configuración de la API se lee al importar: se define antes
os.environ["DATABASE_URL"] = URL
os.environ["JWT_SECRETO"] = "clave-de-pruebas-que-no-se-usa-en-produccion-123456"
os.environ.pop("CORS_ORIGENES", None)
# Las pruebas nunca usan Firebase real: vacía tiene prioridad sobre la ruta del .env (RF-40)
os.environ["FIREBASE_CREDENCIALES"] = ""

CLAVE = "ClaveSegura123"
FECHA_FIN = date(2026, 10, 26)


@pytest.fixture(scope="session")
def base(tmp_path_factory):
    from merma_etl.db import aplicar_esquema, eliminar_esquema
    from merma_etl.generador import generar
    from merma_etl.pipeline import ejecutar_etl

    eliminar_esquema(URL)
    aplicar_esquema(URL)
    carpeta = tmp_path_factory.mktemp("entrada")
    generar(carpeta, FECHA_FIN, dias=30, semilla=11)
    ejecutar_etl(URL, carpeta, hoy=date(2026, 10, 27))

    import psycopg
    from psycopg.rows import dict_row

    from app.esquemas import UsuarioNuevo
    from app.rutas.usuarios import crear_usuario, reemplazar_areas
    # "operario" tiene las 9 áreas (como el operario omnicanal), así que ve todo; los otros dos
    # operativos sirven para probar el filtrado por área (RF-38).
    usuarios = [("operario", "operativo", "todas"), ("jefa", "jefatura", []), ("admin", "administrador", []),
                ("operario_lacteos", "operativo", ["lacteos"]), ("operario_sin_areas", "operativo", [])]
    with psycopg.connect(URL, row_factory=dict_row) as conn:
        todas = [r["codigo"] for r in conn.execute("SELECT codigo FROM app.categoria")]
        for username, rol, areas in usuarios:
            u = crear_usuario(conn, UsuarioNuevo(username=username, nombre=username.title(), rol=rol, clave=CLAVE))
            reemplazar_areas(conn, u["usuario_id"], todas if areas == "todas" else areas, asignada_por=None)
    return URL


@pytest.fixture(scope="session")
def cliente(base):
    from fastapi.testclient import TestClient

    from app.main import app
    with TestClient(app) as c:
        yield c


def _token(cliente, usuario):
    r = cliente.post("/auth/login", data={"username": usuario, "password": CLAVE})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


@pytest.fixture(scope="session")
def operario(cliente):
    return _token(cliente, "operario")


@pytest.fixture(scope="session")
def jefa(cliente):
    return _token(cliente, "jefa")


@pytest.fixture(scope="session")
def admin(cliente):
    return _token(cliente, "admin")


@pytest.fixture(scope="session")
def operario_lacteos(cliente):
    return _token(cliente, "operario_lacteos")


@pytest.fixture(scope="session")
def operario_sin_areas(cliente):
    return _token(cliente, "operario_sin_areas")


# ---------------------------------------------------------------- matriz de trazabilidad
# Si se define TRAZABILIDAD_JSON, se guarda el resultado de cada prueba con los
# requerimientos que verifica (marca @pytest.mark.requisito). Lo usa herramientas/trazabilidad.py.
_RESULTADOS: list[dict] = []


@pytest.hookimpl(hookwrapper=True)
def pytest_runtest_makereport(item, call):
    salida = yield
    reporte = salida.get_result()
    if reporte.when == "call" or (reporte.when == "setup" and reporte.outcome != "passed"):
        requisitos = sorted({r for marca in item.iter_markers("requisito") for r in marca.args})
        doc = (getattr(item, "function", None).__doc__ or "").strip().splitlines()
        _RESULTADOS.append({"prueba": item.nodeid, "requisitos": requisitos, "resultado": reporte.outcome,
                            "descripcion": doc[0] if doc else ""})


def pytest_sessionfinish(session, exitstatus):
    import json
    ruta = os.getenv("TRAZABILIDAD_JSON")
    if ruta:
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(_RESULTADOS, f, ensure_ascii=False, indent=1)
