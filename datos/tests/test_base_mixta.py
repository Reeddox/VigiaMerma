"""Base mixta cargada en PostgreSQL: calendario por producto, estado del cálculo, modo diario
y cumplimiento de alertas. Solo con la selección ficticia de conftest.py.

Las pruebas comparten la base (fixture de módulo) y se ejecutan en el orden del archivo:
las que la modifican van al final."""
from datetime import date, timedelta

import pandas as pd
import psycopg
import pytest

from merma_etl import carga
from merma_etl import generador_mixto as gm
from merma_etl.db import aplicar_esquema, eliminar_esquema
from merma_etl.pipeline import ejecutar_etl

from .conftest import HOY

pytestmark = pytest.mark.integracion

DESDE, HASTA = date(2026, 9, 1), date(2026, 10, 15)
CALCULO = HASTA + timedelta(days=1)          # 16-10: fecha de cálculo de la carga histórica
FK = int(CALCULO.strftime("%Y%m%d"))


@pytest.fixture(scope="module")
def bd(url_bd, seleccion_simulada, tmp_path_factory):
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    carpeta = tmp_path_factory.mktemp("entrada_mixta")
    parametros = gm.generar_mixta(seleccion_simulada, carpeta, DESDE, HASTA, semilla=11)
    resumen = ejecutar_etl(url_bd, carpeta, hoy=HOY)
    return url_bd, carpeta, parametros, resumen


def _uno(url, sql, params=None):
    with psycopg.connect(url) as c:
        return c.execute(sql, params).fetchone()


def _todos(url, sql, params=None):
    with psycopg.connect(url) as c:
        return c.execute(sql, params).fetchall()


@pytest.mark.requisito("RF-42")
def test_carga_mixta_sin_rechazos(bd):  # RF-42
    url, _, p, resumen = bd
    assert resumen.estado == "exitoso" and resumen.registros_rechazados == 0
    assert resumen.fecha_calculo == CALCULO
    origen = dict(_todos(url, "SELECT origen, count(*) FROM dw.dim_producto GROUP BY origen"))
    assert origen == p["productos_por_origen"] == {"real": 11, "simulado": 2 * gm.MINIMO_POR_AREA + 1}
    assert _uno(url, "SELECT ean FROM dw.dim_producto WHERE sku = '30000001'")[0] == "0780000000017"


@pytest.mark.requisito("RF-20", "RF-24")
def test_controles_dan_los_resultados_del_informe(bd):  # RF-20, RF-24
    url = bd[0]
    control = _uno(url, "SELECT dias_anticipacion, stock, vpd, dhr, dc, ur, ir FROM dw.v_riesgo_actual "
                        "WHERE sku = '20999999'")
    assert [float(v) for v in control] == [3, 120, 15, 5, 8, 45, 0.375]
    fefo = _uno(url, "SELECT ur, ir, nivel FROM dw.v_riesgo_actual WHERE sku = '20999998'")
    assert (float(fefo[0]), float(fefo[1]), fefo[2]) == (10, 0.1111, "bajo")


@pytest.mark.requisito("RF-20")
def test_calendario_por_producto_con_respaldo_del_area(bd):  # RF-20
    url = bd[0]
    filas = {r[0]: r[1:] for r in _todos(url, """
        SELECT sku, dias_anticipacion, origen_dias, dias_anticipacion_producto, dias_anticipacion_area
        FROM dw.v_producto WHERE sku IN ('30000003', '30000008', '30000010', '90090001', '20999999')""")}
    assert filas["30000003"] == (20, "tabla", 20, 10)        # días propios mandan sobre los del área
    assert filas["30000008"] == (5, "respaldo", 5, 5)
    assert filas["30000010"] == (2, "area", None, 2)        # sin días propios: los de frutas y verduras
    assert filas["90090001"] == (20, "area", None, 20)
    assert filas["20999999"] == (3, None, 3, 10)
    # El índice usa los mismos días que la vista
    assert _uno(url, "SELECT r.dias_anticipacion FROM dw.hechos_riesgo r JOIN dw.dim_producto p USING (producto_key) "
                     "WHERE p.sku = '30000003' AND r.fecha_key = %s", (FK,))[0] == 20


@pytest.mark.requisito("RF-21")
def test_historial_completo_en_la_carga_mixta(bd):  # RF-21
    url = bd[0]
    estados = _todos(url, "SELECT estado_calculo, count(*), bool_and(dias_historial = dias_vpd)::text "
                          "FROM dw.hechos_riesgo WHERE fecha_key = %s GROUP BY 1", (FK,))
    assert estados == [("completo", 12 + 2 * gm.MINIMO_POR_AREA, "true")]


def _alerta(conn, sku, fecha_key, atendida_en, accion="retiro", unidades=1, creada_en=None) -> int:
    """Crea (o reutiliza) la alerta automática del producto en esa fecha y la deja atendida."""
    pk = conn.execute("SELECT producto_key FROM dw.dim_producto WHERE sku = %s", (sku,)).fetchone()[0]
    conn.execute("""INSERT INTO app.alerta (producto_key, fecha_key, indice_riesgo, unidades_riesgo)
                    VALUES (%s, %s, 0.9, 10) ON CONFLICT (producto_key, fecha_key) WHERE origen = 'automatica'
                    DO NOTHING""", (pk, fecha_key))
    return conn.execute("""UPDATE app.alerta SET estado = 'atendida', accion = %s, unidades_accion = %s,
                                  atendida_en = %s::timestamptz, creada_en = coalesce(%s::timestamptz, creada_en)
                           WHERE producto_key = %s AND fecha_key = %s AND origen = 'automatica'
                           RETURNING alerta_id""",
                        (accion, unidades, atendida_en, creada_en, pk, fecha_key)).fetchone()[0]


def _stock_lote_que_vence_primero(url, sku, fecha):
    return _uno(url, """SELECT i.lote, i.stock FROM dw.hechos_inventario i JOIN dw.dim_producto p USING (producto_key)
                        WHERE p.sku = %s AND i.fecha_key = %s AND i.stock > 0
                        ORDER BY i.fecha_vencimiento_key, i.lote LIMIT 1""", (sku, int(fecha.strftime("%Y%m%d"))))


@pytest.fixture(scope="module")
def dia_siguiente(bd):
    """Atiende tres alertas con un retiro y genera y carga el 16-10:
       A: alerta del 16-10 atendida el 16-10       → se aplica;
       B: alerta antigua (10-10) atendida el 16-10 → se aplica (cuenta el día de atención);
       C: alerta del 16-10 atendida el 15-10       → no se aplica al 16-10."""
    url, carpeta, _, _ = bd
    antes = {s: _stock_lote_que_vence_primero(url, s, HASTA) for s in ("30000001", "30000004")}
    with psycopg.connect(url) as conn:
        a = _alerta(conn, "30000001", FK, "2026-10-16 10:00 America/Santiago", unidades=2,
                    creada_en="2026-10-16 06:00 America/Santiago")
        b = _alerta(conn, "30000004", 20261010, "2026-10-16 23:30 America/Santiago", unidades=1)
        c = _alerta(conn, "30000006", FK, "2026-10-15 12:00 America/Santiago", unidades=3)
        conn.commit()
    r = gm.generar_dia(url, carpeta, fecha=CALCULO)
    resumen = ejecutar_etl(url, carpeta, hoy=HOY)
    return {"ids": (a, b, c), "resultado": r, "resumen": resumen, "antes": antes}


@pytest.mark.requisito("RF-42")
def test_retiro_atendido_baja_el_stock_y_crea_la_merma_al_dia_siguiente(bd, dia_siguiente):  # RF-42
    url = bd[0]
    a, b, c = dia_siguiente["ids"]
    r = dia_siguiente["resultado"]
    assert r["fecha"] == CALCULO and r["ultimo_cierre"] == HASTA
    assert sorted(x.alerta_id for x in r["aplicadas"]) == sorted([a, b])     # C se atendió otro día
    assert dia_siguiente["resumen"].archivos_procesados == 3                   # solo los archivos nuevos
    assert dia_siguiente["resumen"].fecha_calculo == CALCULO + timedelta(days=1)
    for sku, unidades in (("30000001", 2), ("30000004", 1)):
        lote, stock_antes = dia_siguiente["antes"][sku]
        retiros = [float(f[0]) for f in _todos(url, """
            SELECT m.cantidad FROM dw.hechos_merma m JOIN dw.dim_producto p USING (producto_key)
            JOIN dw.dim_motivo mo USING (motivo_key)
            WHERE p.sku = %s AND m.fecha_key = %s AND mo.codigo = 'retiro_calendario'""", (sku, FK))]
        assert unidades in retiros, sku
        despues = _uno(url, """SELECT coalesce(sum(i.stock), 0) FROM dw.hechos_inventario i
                              JOIN dw.dim_producto p USING (producto_key)
                              WHERE p.sku = %s AND i.fecha_key = %s AND i.lote = %s""", (sku, FK, lote))[0]
        assert float(despues) <= float(stock_antes) - unidades, sku


@pytest.mark.requisito("RF-41")
def test_vista_de_cumplimiento(bd, dia_siguiente):  # RF-41
    url = bd[0]
    a, b, c = dia_siguiente["ids"]
    with psycopg.connect(url) as conn:   # D: automática atendida después del cálculo siguiente
        d = _alerta(conn, "30000009", FK, "2099-01-01 00:00 America/Santiago")
        conn.commit()
    filas = {r[0]: r[1:] for r in _todos(url, """
        SELECT alerta_id, resultado, accion, area, origen, minutos_respuesta FROM app.v_cumplimiento_alertas""")}
    assert filas[a][:4] == ("atendida", "retiro", "lacteos", "automatica") and float(filas[a][4]) == 240
    assert filas[b][0] == filas[c][0] == "atendida"
    assert filas[d][0] == "no_atendida"
    resultados = _todos(url, """SELECT fecha_key, estado = 'atendida', resultado, count(*)
                                FROM app.v_cumplimiento_alertas GROUP BY 1, 2, 3""")
    ultimo = int((CALCULO + timedelta(days=1)).strftime("%Y%m%d"))
    for fecha_key, atendida, resultado, _ in resultados:
        if not atendida:   # automática sin atender: abierta solo si es del último cálculo
            assert resultado == ("abierta" if fecha_key == ultimo else "no_atendida")
    assert any(r[2] == "no_atendida" and not r[1] for r in resultados)


@pytest.mark.requisito("RF-21", "RF-36")
def test_estados_parcial_y_sin_historial(bd, dia_siguiente):  # RF-21, RF-36
    """Se recalcula con fechas posteriores al último cierre: la ventana queda con menos días
    de inventario (parcial) o sin ninguno (sin historial). Luego se borran esos cálculos."""
    url = bd[0]
    ultimo = CALCULO   # último cierre cargado (16-10)
    parcial, sin = ultimo + timedelta(days=5), ultimo + timedelta(days=20)
    try:
        with psycopg.connect(url) as conn:
            carga.calcular_indice(conn, None, parcial)
            carga.calcular_indice(conn, None, sin)
            conn.commit()
        fk_p, fk_s = (int(f.strftime("%Y%m%d")) for f in (parcial, sin))
        # n = 7: ventana del 14 al 20-10, con inventario el 14, el 15 y el 16 → 3 días
        fila = _uno(url, """SELECT r.estado_calculo, r.dias_historial, r.vpd FROM dw.hechos_riesgo r
                           JOIN dw.dim_producto p USING (producto_key)
                           WHERE p.sku = '30000001' AND r.fecha_key = %s""", (fk_p,))
        vendidas = _uno(url, """SELECT coalesce(sum(v.unidades), 0) FROM dw.hechos_ventas v
                               JOIN dw.dim_producto p USING (producto_key)
                               WHERE p.sku = '30000001' AND v.fecha_key IN (20261014, 20261015, 20261016)""")[0]
        assert (fila[0], fila[1]) == ("parcial", 3) and float(fila[2]) == pytest.approx(float(vendidas) / 3, abs=1e-3)
        # Sin historial: indicadores vacíos, fuera de v_riesgo y sin alertas
        assert _uno(url, """SELECT count(*), count(vpd), count(ur), count(ir), count(nivel),
                                   min(estado_calculo) FROM dw.hechos_riesgo WHERE fecha_key = %s""",
                    (fk_s,)) == (12 + 2 * gm.MINIMO_POR_AREA, 0, 0, 0, 0, "sin_historial")
        assert _uno(url, "SELECT count(*) FROM dw.v_riesgo WHERE fecha_key = %s", (fk_s,))[0] == 0
        assert _uno(url, "SELECT count(*) FROM app.alerta WHERE fecha_key = %s", (fk_s,))[0] == 0
        # La regla de la base: solo sin_historial puede dejar los indicadores vacíos
        with psycopg.connect(url) as conn, pytest.raises(psycopg.errors.CheckViolation) as exc:
            conn.execute("UPDATE dw.hechos_riesgo SET estado_calculo = 'completo', dias_historial = dias_vpd "
                         "WHERE fecha_key = %s", (fk_s,))
        assert exc.value.diag.constraint_name == "ck_riesgo_sin_historial"
    finally:
        with psycopg.connect(url) as conn:
            for f in (parcial, sin):
                fk = int(f.strftime("%Y%m%d"))
                conn.execute("DELETE FROM app.alerta WHERE fecha_key = %s", (fk,))
                conn.execute("DELETE FROM dw.hechos_riesgo_lote WHERE fecha_key = %s", (fk,))
                conn.execute("DELETE FROM dw.hechos_riesgo WHERE fecha_key = %s", (fk,))


@pytest.mark.requisito("RF-20")
def test_cambio_de_calendario_no_pisa_los_dias_propios(bd, tmp_path):  # RF-20
    url = bd[0]
    pd.DataFrame([{"categoria": "Lácteos", "dias_anticipacion": "7"},
                  {"categoria": "Frutas y verduras", "dias_anticipacion": "4"}]).to_excel(
        tmp_path / "calendario_retiro.xlsx", index=False)
    ejecutar_etl(url, tmp_path, hoy=HOY)
    dias = dict(_todos(url, "SELECT sku, dias_anticipacion FROM dw.dim_producto "
                            "WHERE sku IN ('30000001', '30000010', '20999999')"))
    assert dias == {"30000001": 10, "30000010": 4, "20999999": 3}
    vista = dict(_todos(url, "SELECT sku, dias_anticipacion FROM dw.v_producto "
                             "WHERE sku IN ('30000001', '30000010', '20999999')"))
    assert vista == dias
