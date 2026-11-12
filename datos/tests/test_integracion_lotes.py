"""Inventario por lote, riesgo FEFO e integración entre hechos sin duplicaciones."""
import shutil
from datetime import date

import psycopg
import pytest

from merma_etl.db import aplicar_esquema, eliminar_esquema
from merma_etl.generador import generar
from merma_etl.pipeline import ejecutar_etl

from .conftest import FECHA_FIN, HOY

pytestmark = pytest.mark.integracion


@pytest.fixture(scope="module")
def bd(url_bd, datos_prueba, tmp_path_factory):
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    carpeta, manifiesto = datos_prueba
    entrada = tmp_path_factory.mktemp("entrada_lotes")
    for f in carpeta.iterdir():
        shutil.copy(f, entrada)
    ejecutar_etl(url_bd, entrada, hoy=HOY)
    return url_bd, manifiesto


def _uno(url, sql, params=None):
    with psycopg.connect(url) as c:
        return c.execute(sql, params).fetchone()


@pytest.mark.requisito("RF-17")
def test_inventario_guarda_cada_lote(bd):
    url, _ = bd
    con_varios = _uno(url, """SELECT count(*) FROM (SELECT 1 FROM dw.hechos_inventario WHERE stock > 0
                              GROUP BY fecha_key, producto_key HAVING count(*) > 1) x""")[0]
    assert con_varios > 0
    lotes = _uno(url, """SELECT string_agg(lote || ':' || stock::int, ',' ORDER BY lote)
                         FROM dw.hechos_inventario i JOIN dw.dim_producto p USING (producto_key)
                         WHERE p.sku = '20999998' AND fecha_key = 20261026""")[0]
    assert lotes == "LC-A:30,LC-B:60"


@pytest.mark.requisito("RF-11")
def test_lote_estandarizado(bd):
    url, m = bd
    error = next(e for e in m["errores"] if e["campo"] == "lote")
    assert _uno(url, "SELECT count(*) FROM dw.hechos_inventario WHERE lote <> upper(lote) OR lote LIKE '% %'")[0] == 0
    assert _uno(url, "SELECT count(*) FROM staging.stock WHERE archivo = %s AND fila = %s",
                (error["archivo"], error["fila"]))[0] == 1


@pytest.mark.requisito("RF-24", "RF-27")
def test_control_fefo_por_lote(bd):
    url, m = bd
    esperado = m["producto_control_fefo"]
    fila = _uno(url, "SELECT stock, lotes, dhr, ur, ir, nivel FROM dw.v_riesgo_actual WHERE sku = '20999998'")
    assert (float(fila[0]), fila[1], fila[2], float(fila[3]), float(fila[4]), fila[5]) == \
        (90, 2, 1, esperado["ur_esperado"], esperado["ir_esperado"], esperado["nivel_esperado"])
    with psycopg.connect(url) as c:
        lotes = c.execute("""SELECT lote, dhr, unidades_vendibles::int, ur::int FROM dw.v_riesgo_lote
                             WHERE sku = '20999998' ORDER BY fecha_vencimiento""").fetchall()
    assert lotes == [("LC-A", 1, 20, 10), ("LC-B", 4, 60, 0)]


@pytest.mark.requisito("RF-24")
def test_riesgo_del_producto_cuadra_con_sus_lotes(bd):
    url, _ = bd
    descuadres = _uno(url, """
        SELECT count(*) FROM dw.hechos_riesgo r
        LEFT JOIN (SELECT fecha_key, producto_key, sum(stock) s, sum(ur) u, count(*) n
                   FROM dw.hechos_riesgo_lote GROUP BY 1, 2) l USING (fecha_key, producto_key)
        WHERE r.stock <> coalesce(l.s, 0) OR r.ur <> coalesce(l.u, 0) OR r.lotes <> coalesce(l.n, 0)""")[0]
    assert descuadres == 0


@pytest.mark.requisito("RF-14", "RNF-03")
def test_integracion_entre_hechos_conserva_los_totales(bd):
    """La vista producto × día suma cada hecho por separado: ningún total cambia al cruzarlos."""
    url, _ = bd
    vista = _uno(url, "SELECT sum(stock), sum(unidades_vendidas), sum(merma_cantidad), sum(merma_costo), "
                      "count(*), count(DISTINCT (fecha_key, producto_key)) FROM dw.v_producto_dia")
    hechos = _uno(url, "SELECT (SELECT sum(stock) FROM dw.hechos_inventario), "
                       "(SELECT sum(unidades) FROM dw.hechos_ventas), "
                       "(SELECT sum(cantidad) FROM dw.hechos_merma), (SELECT sum(costo_total) FROM dw.hechos_merma)")
    assert vista[:4] == hechos
    assert vista[4] == vista[5]  # una fila por producto y día


@pytest.mark.requisito("RNF-03")
def test_cruce_directo_duplicaria_las_ventas(bd):
    """Evidencia del problema que evita la vista: unir ventas con inventario por lote infla las ventas."""
    url, _ = bd
    ingenuo, real = _uno(url, """
        SELECT (SELECT sum(v.unidades) FROM dw.hechos_ventas v JOIN dw.hechos_inventario i
                ON i.fecha_key = v.fecha_key AND i.producto_key = v.producto_key),
               (SELECT sum(unidades) FROM dw.hechos_ventas v
                WHERE EXISTS (SELECT 1 FROM dw.hechos_inventario i
                              WHERE i.fecha_key = v.fecha_key AND i.producto_key = v.producto_key))""")
    assert ingenuo > real


@pytest.mark.requisito("RF-06", "RF-17")
def test_archivo_sin_columna_lote(url_bd, tmp_path):
    """Si la sucursal exporta solo el total por producto, cada vencimiento se trata como un lote."""
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    generar(tmp_path, FECHA_FIN, dias=15, semilla=3, con_lotes=False)
    r = ejecutar_etl(url_bd, tmp_path, hoy=HOY)
    assert r.estado == "con_rechazos"
    fila = _uno(url_bd, """SELECT i.lote, r.ur, r.nivel FROM dw.hechos_inventario i
                           JOIN dw.dim_producto p USING (producto_key)
                           JOIN dw.hechos_riesgo r ON r.producto_key = i.producto_key AND r.fecha_key = 20261027
                           WHERE p.sku = '20999998' AND i.fecha_key = 20261026""")
    # Sin detalle de lotes, el producto FEFO queda con un solo vencimiento (el más próximo)
    assert fila == ("V20261031", 70, "alto")
