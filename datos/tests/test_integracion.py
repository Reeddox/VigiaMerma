"""Pruebas contra PostgreSQL real. Requieren TEST_DATABASE_URL (ver README)."""
import shutil
from datetime import date

import psycopg
import pytest

from merma_etl import carga
from merma_etl.db import aplicar_esquema, eliminar_esquema
from merma_etl.pipeline import ejecutar_etl

from .conftest import HOY

pytestmark = pytest.mark.integracion


@pytest.fixture(scope="module")
def bd(url_bd, datos_prueba, tmp_path_factory):
    """Base recién creada y una primera carga completa de los datos de prueba."""
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    carpeta, manifiesto = datos_prueba
    entrada = tmp_path_factory.mktemp("entrada_integracion")
    for f in carpeta.iterdir():
        shutil.copy(f, entrada)
    resumen = ejecutar_etl(url_bd, entrada, origen="programada", hoy=HOY)
    return {"url": url_bd, "entrada": entrada, "manifiesto": manifiesto, "resumen": resumen}


def _uno(url, sql, params=None):
    with psycopg.connect(url) as c:
        return c.execute(sql, params).fetchone()


def _todos(url, sql, params=None):
    with psycopg.connect(url) as c:
        return c.execute(sql, params).fetchall()


@pytest.mark.requisito("RF-14")
def test_esquema_es_idempotente(bd):
    aplicar_esquema(bd["url"])
    assert _uno(bd["url"], "SELECT count(*) FROM app.categoria")[0] == 9
    tablas = {r[0] for r in _todos(bd["url"], "SELECT table_schema || '.' || table_name FROM "
                                             "information_schema.tables WHERE table_schema IN ('dw','app','staging')")}
    for t in ["dw.hechos_inventario", "dw.hechos_ventas", "dw.hechos_merma", "dw.hechos_riesgo", "dw.dim_producto",
              "dw.dim_tiempo", "dw.dim_motivo", "app.usuario", "app.rol", "app.categoria",
              "app.umbral_riesgo", "app.alerta", "app.etl_ejecucion", "app.registro_acceso", "staging.stock"]:
        assert t in tablas


@pytest.mark.requisito("RF-10", "RNF-03")
def test_rechaza_exactamente_los_errores_inyectados(bd):  # RF-10
    r, m = bd["resumen"], bd["manifiesto"]
    assert r.estado == "con_rechazos"
    assert r.registros_rechazados == m["rechazos_esperados"]
    rechazos = {(a, f) for a, f in _todos(bd["url"], "SELECT archivo, fila FROM app.etl_rechazo")}
    for e in m["errores"]:
        assert ((e["archivo"], e["fila"]) in rechazos) == (e["efecto"] == "rechazo"), e


@pytest.mark.requisito("RF-06")
def test_staging_tiene_las_mismas_filas_que_la_fuente(bd):  # RF-06
    filas_archivos = _uno(bd["url"], "SELECT sum(filas_leidas) FROM app.etl_archivo WHERE tipo = 'stock'")[0]
    assert _uno(bd["url"], "SELECT count(*) FROM staging.stock")[0] == filas_archivos


@pytest.mark.requisito("RF-12")
def test_bitacora_registra_la_ejecucion(bd):  # RF-12
    e = _uno(bd["url"], "SELECT estado, origen, registros_leidos, registros_rechazados, fin IS NOT NULL, "
                        "fecha_calculo FROM app.etl_ejecucion WHERE ejecucion_id = %s", (bd["resumen"].ejecucion_id,))
    r = bd["resumen"]
    assert e == ("con_rechazos", "programada", r.registros_leidos, r.registros_rechazados, True, date(2026, 10, 27))


@pytest.mark.requisito("RF-11", "RF-15")
def test_valores_estandarizados_llegan_al_dw(bd):  # RF-11
    assert _uno(bd["url"], "SELECT count(*) FROM dw.dim_producto WHERE sku <> trim(sku) OR sku LIKE '%.0'")[0] == 0
    assert _uno(bd["url"], "SELECT categoria_nombre FROM dw.dim_producto WHERE sku = '20010001'")[0] == "Lácteos"
    assert _uno(bd["url"], "SELECT count(*) FROM dw.dim_producto")[0] == bd["manifiesto"]["productos"]


@pytest.mark.requisito("RF-16")
def test_dimension_tiempo_permite_agrupar(bd):  # RF-16
    filas = _todos(bd["url"], """
        SELECT t.anio, t.mes, t.semana_iso, sum(v.unidades) FROM dw.hechos_ventas v
        JOIN dw.dim_tiempo t USING (fecha_key) GROUP BY 1, 2, 3""")
    assert len(filas) >= 6


@pytest.mark.requisito("RF-20", "RF-21", "RF-22", "RF-24")
def test_producto_de_control_coincide_con_el_calculo_manual(bd):  # RF-21, RF-22, RF-24
    fila = _uno(bd["url"], "SELECT stock, vpd, dhr, dc, ur, ir, nivel FROM dw.v_riesgo_actual WHERE sku = '20999999'")
    assert tuple(float(x) if x is not None and not isinstance(x, str) else x for x in fila) == \
        (120.0, 15.0, 5.0, 8.0, 45.0, 0.375, "medio")


@pytest.mark.requisito("RF-24", "RF-26")
def test_todos_los_productos_tienen_indice_entre_0_y_1(bd):
    n, minimo, maximo = _uno(bd["url"], "SELECT count(*), min(ir), max(ir) FROM dw.v_riesgo_actual")
    assert n == bd["manifiesto"]["productos"]
    assert 0 <= minimo <= maximo <= 1


@pytest.mark.requisito("RF-36")
def test_alertas_solo_para_riesgo_alto(bd):  # RF-36
    altos = _uno(bd["url"], "SELECT count(*) FROM dw.v_riesgo_actual WHERE nivel = 'alto'")[0]
    alertas = _uno(bd["url"], "SELECT count(*) FROM app.alerta WHERE fecha_key = 20261027")[0]
    assert altos == alertas == bd["resumen"].alertas_generadas > 0


@pytest.mark.requisito("RF-08", "RF-19")
def test_merma_valorizada(bd):
    sin_costo = _uno(bd["url"], "SELECT count(*) FROM dw.hechos_merma WHERE costo_total IS NULL")[0]
    assert sin_costo == 0


@pytest.mark.requisito("RF-07", "RF-18")
def test_ventas_asociadas_a_producto_y_fecha_por_periodo(bd):
    unidades = _uno(bd["url"], """
        SELECT sum(v.unidades) FROM dw.hechos_ventas v JOIN dw.dim_producto p USING (producto_key)
        JOIN dw.dim_tiempo t USING (fecha_key)
        WHERE p.sku = '20999999' AND t.fecha BETWEEN '2026-10-20' AND '2026-10-26'""")[0]
    assert unidades == 15 * 7


@pytest.mark.requisito("RF-09", "RF-15")
def test_categoria_con_criterio_de_retiro_consultable(bd):
    filas = _todos(bd["url"], "SELECT codigo, dias_anticipacion FROM app.categoria ORDER BY codigo")
    assert len(filas) == 9 and dict(filas)["lacteos"] == 3
    assert _uno(bd["url"], "SELECT categoria, dias_anticipacion FROM dw.v_producto WHERE sku = '20999999'") == \
        ("Lácteos", 3)


@pytest.mark.requisito("RF-08", "RF-19")
def test_merma_por_producto_categoria_y_periodo(bd):
    por_categoria = _todos(bd["url"], """
        SELECT p.categoria_nombre, m.codigo, sum(h.cantidad)
        FROM dw.hechos_merma h JOIN dw.dim_producto p USING (producto_key)
        JOIN dw.dim_motivo m USING (motivo_key) JOIN dw.dim_tiempo t USING (fecha_key)
        WHERE t.fecha BETWEEN '2026-10-01' AND '2026-10-26' GROUP BY 1, 2""")
    assert por_categoria and all(c is not None and m is not None and q > 0 for c, m, q in por_categoria)


@pytest.mark.requisito("RF-23")
def test_tasa_historica_de_merma(bd):
    filas = _todos(bd["url"], "SELECT unidades_vendidas, merma_cantidad, tasa_merma FROM dw.v_tasa_merma_mensual "
                              "WHERE volumen_manejado > 0")
    assert filas
    for vendidas, merma, tasa in filas:
        assert float(tasa) == pytest.approx(float(merma) / float(vendidas + merma), abs=1e-4)
    # el control nunca tiene merma
    assert _uno(bd["url"], "SELECT max(tasa_merma) FROM dw.v_tasa_merma_mensual WHERE sku = '20999999'")[0] == 0


@pytest.mark.requisito("RNF-03")
def test_totales_del_almacen_coinciden_con_las_fuentes(bd):
    """Suma de las filas válidas de los archivos = suma en el almacén (descontando rechazos)."""
    from merma_etl import carga
    from merma_etl.extraccion import leer_archivo, listar_archivos
    from merma_etl.validacion import validar
    with psycopg.connect(bd["url"]) as c:
        ctx = carga.obtener_contexto(c, HOY)
    fuente = {"stock": 0.0, "ventas": 0.0, "merma": 0.0}
    medida = {"stock": "stock", "ventas": "unidades", "merma": "cantidad"}
    for ruta, tipo in listar_archivos(bd["entrada"]):
        if tipo in fuente:
            validos = validar(leer_archivo(ruta, tipo), tipo, ctx).validos
            fuente[tipo] += float(sum(validos[medida[tipo]]))
    almacen = _uno(bd["url"], "SELECT (SELECT sum(stock) FROM dw.hechos_inventario), "
                              "(SELECT sum(unidades) FROM dw.hechos_ventas), (SELECT sum(cantidad) FROM dw.hechos_merma)")
    for tipo, total in zip(fuente, almacen):
        assert float(total) == pytest.approx(fuente[tipo], abs=1e-3), tipo


@pytest.mark.requisito("RF-13")
def test_repetir_la_carga_no_duplica(bd):  # RF-13
    antes = _uno(bd["url"], "SELECT (SELECT count(*) FROM dw.hechos_ventas), (SELECT count(*) FROM dw.hechos_merma)")
    r = ejecutar_etl(bd["url"], bd["entrada"], hoy=HOY)
    despues = _uno(bd["url"], "SELECT (SELECT count(*) FROM dw.hechos_ventas), (SELECT count(*) FROM dw.hechos_merma)")
    assert antes == despues
    assert r.archivos_procesados == 0 and r.archivos_omitidos > 0 and r.registros_insertados == 0
    assert r.estado == "exitoso"


@pytest.mark.requisito("RF-13")
def test_archivo_nuevo_con_filas_repetidas_solo_agrega_lo_nuevo(bd, tmp_path):  # RF-13
    nuevo = tmp_path / "ventas_20261026_reenvio.csv"
    texto = (bd["entrada"] / "ventas_20261026.csv").read_text(encoding="utf-8-sig")
    nuevo.write_text(texto + "2026-10-26;20090003;2\n", encoding="utf-8-sig")
    ya_estaba = _uno(bd["url"], "SELECT count(*) FROM dw.hechos_ventas v JOIN dw.dim_producto p USING (producto_key) "
                                "WHERE p.sku = '20090003' AND fecha_key = 20261026")[0]
    r = ejecutar_etl(bd["url"], tmp_path, hoy=HOY)
    assert r.registros_insertados == (0 if ya_estaba else 1)
    assert r.registros_existentes == r.registros_validos - r.registros_insertados


@pytest.mark.requisito("RF-10", "RF-12")
def test_archivo_con_columnas_faltantes_queda_en_bitacora(bd, tmp_path):
    (tmp_path / "ventas_malo.csv").write_text("fecha;sku\n2026-10-26;20010001\n")
    r = ejecutar_etl(bd["url"], tmp_path, hoy=HOY)
    assert r.estado == "con_errores"
    assert _uno(bd["url"], "SELECT count(*) FROM app.etl_rechazo WHERE archivo = 'ventas_malo.csv' AND fila IS NULL")[0] == 1


@pytest.mark.requisito("RF-26", "RF-36")
def test_cambio_de_umbral_cambia_la_clasificacion_y_las_alertas(bd):  # RF-26
    url = bd["url"]
    with psycopg.connect(url) as c:
        c.execute("UPDATE app.umbral_riesgo SET umbral_medio = 0.2, umbral_alto = 0.35 "
                  "WHERE categoria_id = (SELECT categoria_id FROM app.categoria WHERE codigo = 'lacteos')")
        carga.calcular_indice(c, None)
    assert _uno(url, "SELECT nivel FROM dw.v_riesgo_actual WHERE sku = '20999999'")[0] == "alto"
    assert _uno(url, "SELECT count(*) FROM app.alerta a JOIN dw.dim_producto p USING (producto_key) "
                     "WHERE p.sku = '20999999'")[0] == 1
    with psycopg.connect(url) as c:
        c.execute("UPDATE app.umbral_riesgo SET umbral_medio = 0.25, umbral_alto = 0.5")
        carga.calcular_indice(c, None)
    assert _uno(url, "SELECT nivel FROM dw.v_riesgo_actual WHERE sku = '20999999'")[0] == "medio"
    assert _uno(url, "SELECT count(*) FROM app.alerta a JOIN dw.dim_producto p USING (producto_key) "
                     "WHERE p.sku = '20999999'")[0] == 0


@pytest.mark.requisito("RF-25")
def test_cambio_de_n_recalcula_la_vpd(bd):  # RF-25
    url = bd["url"]
    with psycopg.connect(url) as c:
        c.execute("UPDATE app.categoria SET dias_vpd = 14 WHERE codigo = 'lacteos'")
        carga.calcular_indice(c, None)
    try:
        # el control vende 15 todos los días: la VPD no cambia, pero sí el n usado
        assert _uno(url, "SELECT vpd, dias_vpd FROM dw.hechos_riesgo i JOIN dw.dim_producto p "
                         "USING (producto_key) WHERE p.sku = '20999999' AND fecha_key = 20261027") == (15, 14)
        vpd_7, vpd_14 = (_uno(url, "SELECT sum(unidades) FILTER (WHERE fecha_key BETWEEN 20261020 AND 20261026) / 7.0, "
                                   "sum(unidades) FILTER (WHERE fecha_key BETWEEN 20261013 AND 20261026) / 14.0 "
                                   "FROM dw.hechos_ventas v JOIN dw.dim_producto p USING (producto_key) "
                                   "WHERE p.sku = '20010001'"))
        assert vpd_7 != vpd_14
        assert float(_uno(url, "SELECT vpd FROM dw.v_riesgo_actual WHERE sku = '20010001'")[0]) == \
            pytest.approx(float(vpd_14), abs=1e-3)
    finally:
        with psycopg.connect(url) as c:
            c.execute("UPDATE app.categoria SET dias_vpd = 7 WHERE codigo = 'lacteos'")
            carga.calcular_indice(c, None)


@pytest.mark.requisito("RF-20")
def test_recalcular_con_fecha_pasada(bd):
    with psycopg.connect(bd["url"]) as c:
        fecha, n, _ = carga.calcular_indice(c, None, date(2026, 10, 20))
    assert fecha == date(2026, 10, 20) and n == bd["manifiesto"]["productos"]
