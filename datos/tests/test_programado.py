"""Carga programada (RF-13): días pendientes, puesta al día y parámetros de la simulación en la base.

Solo con la selección ficticia de conftest.py. Las pruebas de integración comparten la base
(fixture de módulo) y se ejecutan en el orden del archivo."""
from datetime import date, timedelta

import psycopg
import pytest

from merma_etl import generador_mixto as gm
from merma_etl import notificaciones
from merma_etl.db import aplicar_esquema, eliminar_esquema
from merma_etl.pipeline import ejecutar_etl
from merma_etl.programado import debe_notificar, dias_pendientes, ponerse_al_dia

from .conftest import HOY

DESDE, HASTA = date(2026, 9, 1), date(2026, 10, 10)


# ------------------------------------------------------------------ días pendientes (sin base)

@pytest.mark.requisito("RF-13")
@pytest.mark.parametrize("ultimo, hoy, esperados", [
    (date(2026, 12, 7), date(2026, 12, 8), []),                                   # al día
    (date(2026, 12, 6), date(2026, 12, 8), [date(2026, 12, 7)]),                  # solo ayer
    (date(2026, 12, 3), date(2026, 12, 8), [date(2026, 12, d) for d in range(4, 8)]),  # recuperación
    (date(2026, 11, 29), date(2026, 12, 2), [date(2026, 11, 30), date(2026, 12, 1)]),  # cambio de mes
    (date(2026, 12, 8), date(2026, 12, 8), []),                                   # ya cargado hoy
])
def test_dias_pendientes_hasta_ayer(ultimo, hoy, esperados):  # RF-13
    assert dias_pendientes(ultimo, hoy) == esperados


def test_dias_pendientes_sin_carga_inicial():
    with pytest.raises(ValueError, match="no tiene inventario"):
        dias_pendientes(None, date(2026, 12, 8))


@pytest.mark.requisito("RF-13", "RF-40")
def test_solo_notifica_el_dia_actual():  # RF-13, RF-40
    hoy = date(2026, 12, 8)
    assert debe_notificar(date(2026, 12, 7), hoy)
    assert not debe_notificar(date(2026, 12, 6), hoy)
    assert not debe_notificar(date(2026, 12, 5), hoy)


# ------------------------------------------------------------------ con base de pruebas

@pytest.fixture(scope="module")
def bd(url_bd, seleccion_simulada, tmp_path_factory):
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    carpeta = tmp_path_factory.mktemp("entrada_programada")
    gm.generar_mixta(seleccion_simulada, carpeta, DESDE, HASTA, semilla=7)
    ejecutar_etl(url_bd, carpeta, hoy=HOY, notificar=False)
    gm.registrar_simulacion(url_bd, carpeta)
    return url_bd, carpeta


@pytest.fixture
def avisos(monkeypatch):
    """Registra las llamadas a las notificaciones de riesgo alto, sin Firebase."""
    llamadas = []
    monkeypatch.setattr(notificaciones, "notificar_riesgo_alto", lambda nuevas: llamadas.append(nuevas) or 1)
    return llamadas


def _uno(url, sql, params=None):
    with psycopg.connect(url) as c:
        return c.execute(sql, params).fetchone()


@pytest.mark.integracion
@pytest.mark.requisito("RF-42")
def test_simulacion_registrada_en_su_esquema(bd):  # RF-42
    url, carpeta = bd
    with psycopg.connect(url) as c:
        parametros, productos = gm.leer_simulacion_base(c)
    assert parametros["semilla"] == 7
    assert parametros["seleccion"]["archivo"] == "seleccion_simulada.xlsx"   # sin la ruta local
    assert productos == sorted(gm.leer_productos_simulacion(carpeta), key=lambda p: p.sku)
    # registrar de nuevo reemplaza, no duplica
    gm.registrar_simulacion(url, carpeta)
    assert _uno(url, "SELECT count(*) FROM simulacion.producto")[0] == len(productos)
    assert _uno(url, "SELECT count(*) FROM simulacion.parametro")[0] == 1


@pytest.mark.integracion
@pytest.mark.requisito("RF-42")
def test_dia_desde_la_base_igual_que_desde_la_carpeta(bd, tmp_path):  # RF-42
    url, carpeta = bd
    desde_carpeta = gm.generar_dia(url, carpeta, salida=tmp_path / "carpeta")
    desde_base = gm.generar_dia(url, None, salida=tmp_path / "base")
    assert desde_carpeta["fecha"] == desde_base["fecha"] == HASTA + timedelta(days=1)
    for nombre in sorted(p.name for p in (tmp_path / "carpeta").iterdir()):
        assert (tmp_path / "carpeta" / nombre).read_bytes() == (tmp_path / "base" / nombre).read_bytes(), nombre


@pytest.mark.integracion
def test_generar_dia_sin_carpeta_exige_salida(bd):
    with pytest.raises(ValueError, match="salida"):
        gm.generar_dia(bd[0])


@pytest.mark.integracion
@pytest.mark.requisito("RF-40")
def test_cargar_sin_notificaciones(bd, avisos, tmp_path):  # RF-40
    url = bd[0]
    r = ejecutar_etl(url, tmp_path, hoy=HOY, notificar=False)   # carpeta vacía: solo recalcula
    assert r.estado == "exitoso" and r.notificaciones_enviadas == 0
    assert avisos == []


@pytest.mark.integracion
@pytest.mark.requisito("RF-13", "RF-24", "RF-40")
def test_ponerse_al_dia_carga_los_pendientes_y_notifica_solo_hoy(bd, avisos):  # RF-13, RF-24, RF-40
    url = bd[0]
    hoy = HASTA + timedelta(days=5)          # pendientes: 11, 12, 13 y 14 de octubre
    r = ponerse_al_dia(url, hoy=hoy, origen="programada")
    assert [d.fecha for d in r.dias] == [HASTA + timedelta(days=k) for k in range(1, 5)]
    assert all(d.estado == "exitoso" and d.rechazados == 0 for d in r.dias)
    assert [d.notificado for d in r.dias] == [False, False, False, True]
    assert len(avisos) == 1                  # solo la carga del día actual
    assert _uno(url, "SELECT max(fecha_key) FROM dw.hechos_riesgo")[0] == int(hoy.strftime("%Y%m%d"))
    assert _uno(url, "SELECT count(*) FROM app.etl_ejecucion WHERE origen = 'programada'")[0] == 4
    # Los controles siguen dando los resultados del informe en cada cálculo (RF-24)
    for fecha in [HASTA + timedelta(days=k) for k in range(2, 6)]:
        control = _uno(url, "SELECT ur, ir FROM dw.v_riesgo WHERE sku = '20999999' AND fecha_calculo = %s", (fecha,))
        fefo = _uno(url, "SELECT ur, ir FROM dw.v_riesgo WHERE sku = '20999998' AND fecha_calculo = %s", (fecha,))
        assert [float(v) for v in control] == [45, 0.375], fecha
        assert [float(v) for v in fefo] == [10, 0.1111], fecha

    # Una segunda ejecución el mismo día no repite nada
    filas = _uno(url, "SELECT count(*) FROM dw.hechos_inventario")[0]
    otra = ponerse_al_dia(url, hoy=hoy)
    assert otra.dias == [] and len(avisos) == 1
    assert _uno(url, "SELECT count(*) FROM dw.hechos_inventario")[0] == filas


@pytest.mark.integracion
@pytest.mark.requisito("RF-13")
def test_ponerse_al_dia_sin_notificaciones(bd, avisos):  # RF-13
    url = bd[0]
    hoy = HASTA + timedelta(days=7)          # pendientes: 15 y 16 de octubre
    r = ponerse_al_dia(url, hoy=hoy, notificar=False)
    assert len(r.dias) == 2 and not any(d.notificado for d in r.dias)
    assert avisos == []


@pytest.mark.integracion
@pytest.mark.requisito("RF-42")
def test_el_esquema_simulacion_se_puede_eliminar(bd):  # RF-42
    """Ningún otro esquema depende de simulacion: se borra sin tocar el DW (con datos reales)."""
    url = bd[0]
    objetos = """SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
                 WHERE n.nspname IN ('dw', 'app', 'staging')"""
    antes = (_uno(url, objetos)[0], _uno(url, "SELECT count(*) FROM dw.hechos_riesgo")[0])
    with psycopg.connect(url, autocommit=True) as c:
        c.execute("DROP SCHEMA simulacion CASCADE")
    assert _uno(url, "SELECT to_regnamespace('simulacion')")[0] is None
    assert (_uno(url, objetos)[0], _uno(url, "SELECT count(*) FROM dw.hechos_riesgo")[0]) == antes
    aplicar_esquema(url)                              # se recrea vacío al volver a aplicar
    assert _uno(url, "SELECT count(*) FROM simulacion.producto")[0] == 0


@pytest.mark.requisito("RF-42")
def test_el_dia_no_depende_del_orden_de_los_lotes(seleccion_simulada, tmp_path):  # RF-42
    """La base entrega los lotes sin un orden garantizado: el resultado debe ser el mismo."""
    import pandas as pd

    gm.generar_mixta(seleccion_simulada, tmp_path, DESDE, HASTA, semilla=7)
    productos = gm.leer_productos_simulacion(tmp_path)
    stock = pd.read_csv(tmp_path / f"stock_{HASTA:%Y%m%d}.csv", sep=";", dtype=str, keep_default_na=False,
                        encoding="utf-8-sig")
    lotes: dict[str, list] = {}
    for r in stock[stock.stock.astype(int) > 0].itertuples():
        lotes.setdefault(r.sku, []).append([int(r.stock), date.fromisoformat(r.fecha_vencimiento), r.lote])
    assert any(len(v) > 1 for v in lotes.values())     # hay productos con varios lotes
    dia = HASTA + timedelta(days=1)
    en_orden = gm.simular_siguiente_dia(productos, lotes, dia, [], 7)
    al_reves = gm.simular_siguiente_dia(productos, {s: v[::-1] for s, v in lotes.items()}, dia, [], 7)
    assert en_orden == al_reves
