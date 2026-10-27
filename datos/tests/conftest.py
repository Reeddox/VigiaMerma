import os
from datetime import date
from urllib.parse import urlparse

import pytest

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
