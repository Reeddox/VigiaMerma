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


def escribir_seleccion_simulada(ruta):
    """Selección de productos con el formato del paso 6a, con productos ficticios (nunca datos
    de la sucursal). Incluye un EAN con cero inicial, productos con días propios (tabla y
    respaldo), uno sin días (usa los de su área), uno no seleccionado y un solo pescado."""
    import pandas as pd
    filas = [
        # sku, ean, descripcion, area, dias, origen_dias, unidades, ut, seleccionado
        ("30000001", "0780000000017", "Yogur ficticio frutilla 125 g", "lacteos", "10", "tabla", "300", "12", "si"),
        ("30000002", "7800000000024", "Yogur ficticio natural 125 g", "lacteos", "10", "tabla", "100", "12", "si"),
        ("30000003", "7800000000031", "Mantequilla ficticia 250 g", "lacteos", "20", "tabla", "60", "10", "si"),
        ("30000004", "7800000000048", "Queso ficticio laminado 250 g", "quesos", "10", "tabla", "120", "8", "si"),
        ("30000005", "7800000000055", "Quesillo ficticio 400 g", "quesos", "2", "tabla", "40", "6", "si"),
        ("30000006", "7800000000062", "Pan ficticio de molde 600 g", "panaderia", "2", "tabla", "90", "6", "si"),
        ("30000007", "7800000000079", "Galletas ficticias 200 g", "pasteleria", "10", "tabla", "80", "12", "si"),
        ("30000008", "7800000000086", "Lasaña ficticia 400 g", "platos_preparados", "5", "respaldo", "30", "6", "si"),
        ("30000009", "7800000000093", "Carne molida ficticia 500 g", "carnes", "2", "tabla", "200", "10", "si"),
        ("30000010", "7800000000109", "Ensalada ficticia 180 g", "frutas_verduras", "", "", "150", "12", "si"),
        ("30000011", "7800000000116", "Salmón ficticio 250 g", "pescados", "2", "tabla", "40", "6", "si"),
        ("30000012", "7800000000123", "Producto ficticio descartado", "lacteos", "10", "tabla", "999", "12", "no"),
    ]
    df = pd.DataFrame([{"sku": s, "ean": e, "descripcion": d, "area": a, "confianza": "alta",
                        "tipo_retiro": "Fila ficticia" if dias else "", "dias_anticipacion": dias,
                        "origen_dias": o, "unidades_totales": u, "ut": ut, "seleccionado": sel,
                        "observaciones": ""} for s, e, d, a, dias, o, u, ut, sel in filas])
    df.to_excel(ruta, index=False)
    return ruta


@pytest.fixture(scope="session")
def seleccion_simulada(tmp_path_factory):
    return escribir_seleccion_simulada(tmp_path_factory.mktemp("seleccion") / "seleccion_simulada.xlsx")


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
