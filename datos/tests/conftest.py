import os
from datetime import date
from urllib.parse import urlparse

import pytest

# Las pruebas nunca usan Firebase real: vacía tiene prioridad sobre la ruta del .env (RF-40)
os.environ["FIREBASE_CREDENCIALES"] = ""

FECHA_FIN = date(2026, 10, 26)          # último día de datos de prueba
HOY = date(2026, 10, 27)                # "hoy" para validar fechas futuras


def _url_prueba() -> str | None:
    url = os.getenv("TEST_DATABASE_URL")
    if not url:
        return None
    nombre_bd = urlparse(url).path.lstrip("/")
    if "test" not in nombre_bd:
        pytest.exit(f"TEST_DATABASE_URL apunta a '{nombre_bd}'. Por seguridad la base de pruebas debe "
                    "tener 'test' en su nombre (las pruebas borran los esquemas).", returncode=2)
    return url


@pytest.fixture(scope="session")
def url_bd():
    url = _url_prueba()
    if url is None:
        pytest.skip("defina TEST_DATABASE_URL para ejecutar las pruebas de integración")
    return url


@pytest.fixture(scope="session")
def datos_prueba(tmp_path_factory):
    from merma_etl.generador import generar
    carpeta = tmp_path_factory.mktemp("entrada")
    manifiesto = generar(carpeta, FECHA_FIN, dias=45, semilla=7)
    return carpeta, manifiesto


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
