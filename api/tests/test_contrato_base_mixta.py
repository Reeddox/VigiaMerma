"""Campos que agrega el paso 6c al contrato de la API (base mixta).

Solo cambios que agregan: ningún campo existente cambia ni pasa a null. Los productos sin
historial siguen fuera del listado, pero el resumen trae su cantidad (RF-21, RF-36), y el
detalle los acepta con sus indicadores en null. El detalle informa el criterio de retiro
del producto y su origen (RF-20)."""
import psycopg
import pytest
from psycopg.rows import dict_row

from .conftest import URL

CAMPOS_ANTERIORES = ["sku", "descripcion", "categoria", "unidad_medida", "stock", "lotes", "fecha_vencimiento",
                     "dhr", "ur", "ir", "nivel"]


def _bd():
    return psycopg.connect(URL, row_factory=dict_row)


@pytest.fixture
def sin_historial(base):
    """Deja temporalmente sin historial, en el último cálculo, un producto de riesgo bajo que no es
    de lácteos (para probar el filtro por área) y lo restaura al terminar."""
    with _bd() as c:
        fila = c.execute("""
            SELECT r.*, p.sku FROM dw.hechos_riesgo r JOIN dw.dim_producto p USING (producto_key)
            WHERE r.fecha_key = (SELECT max(fecha_key) FROM dw.hechos_riesgo)
              AND r.nivel = 'bajo' AND p.categoria_codigo <> 'lacteos' AND p.sku NOT LIKE '2099999%%'
            ORDER BY p.sku LIMIT 1""").fetchone()
        clave = (fila["fecha_key"], fila["producto_key"])
        lotes = c.execute("SELECT * FROM dw.hechos_riesgo_lote WHERE fecha_key = %s AND producto_key = %s",
                          clave).fetchall()
        c.execute("DELETE FROM dw.hechos_riesgo_lote WHERE fecha_key = %s AND producto_key = %s", clave)
        c.execute("""UPDATE dw.hechos_riesgo SET estado_calculo = 'sin_historial', dias_historial = 0,
                         vpd = NULL, dc = NULL, ur = NULL, ir = NULL, nivel = NULL
                     WHERE fecha_key = %s AND producto_key = %s""", clave)
    yield fila["sku"]
    with _bd() as c:
        c.execute("""UPDATE dw.hechos_riesgo SET estado_calculo = %s, dias_historial = %s,
                         vpd = %s, dc = %s, ur = %s, ir = %s, nivel = %s
                     WHERE fecha_key = %s AND producto_key = %s""",
                  (fila["estado_calculo"], fila["dias_historial"], fila["vpd"], fila["dc"], fila["ur"],
                   fila["ir"], fila["nivel"], *clave))
        for lote in lotes:
            columnas = list(lote)
            c.execute(f"INSERT INTO dw.hechos_riesgo_lote ({', '.join(columnas)}) "
                      f"VALUES ({', '.join(['%s'] * len(columnas))})", list(lote.values()))


@pytest.mark.requisito("RF-21", "RF-29")
def test_listado_agrega_estado_y_dias_de_historial(cliente, operario):  # RF-21, RF-29
    r = cliente.get("/riesgo", headers=operario).json()
    assert r["resumen"]["sin_historial"] == 0
    for p in r["productos"]:
        assert p["estado_calculo"] in ("completo", "parcial") and p["dias_historial"] > 0
        # ningún campo existente pasa a null
        assert all(p[c] is not None for c in CAMPOS_ANTERIORES if c not in ("fecha_vencimiento", "dhr")), p


@pytest.mark.requisito("RF-21", "RF-36", "RF-38")
def test_sin_historial_fuera_del_listado_pero_contado(cliente, operario, operario_lacteos, sin_historial):
    # RF-21, RF-36, RF-38
    r = cliente.get("/riesgo", headers=operario).json()
    assert r["resumen"]["sin_historial"] == 1
    assert sin_historial not in [p["sku"] for p in r["productos"]]
    assert r["total"] == r["resumen"]["alto"] + r["resumen"]["medio"] + r["resumen"]["bajo"]
    # El conteo usa el mismo filtro por área: el producto no es de lácteos
    solo_lacteos = cliente.get("/riesgo", headers=operario_lacteos).json()
    assert solo_lacteos["resumen"]["sin_historial"] == 0


@pytest.mark.requisito("RF-21", "RF-34")
def test_detalle_de_un_producto_sin_historial(cliente, operario, sin_historial):  # RF-21, RF-34
    r = cliente.get(f"/productos/{sin_historial}", headers=operario)
    assert r.status_code == 200, r.text
    d = r.json()
    assert d["estado_calculo"] == "sin_historial" and d["dias_historial"] == 0
    assert [d[c] for c in ("vpd", "dc", "ur", "ir", "nivel")] == [None] * 5
    assert d["fecha_calculo"] is not None and d["stock"] is not None
    assert d["lotes"] == []


@pytest.mark.requisito("RF-20", "RF-34")
def test_detalle_informa_el_criterio_de_retiro_y_su_origen(cliente, operario):  # RF-20, RF-34
    d = cliente.get("/productos/20999999", headers=operario).json()
    # Sin días propios: usa el calendario de su categoría
    assert d["origen_dias"] == "area" and d["tipo_retiro"] is None and d["ean"] is None
    assert d["estado_calculo"] == "completo" and d["dias_historial"] == d["dias_vpd"]

    with _bd() as c:
        p = c.execute("SELECT * FROM dw.dim_producto WHERE sku = '20999999'").fetchone()
        c.execute("""UPDATE dw.dim_producto SET ean = '0780000000017', tipo_retiro = 'Yogurt, leche cultivada',
                         origen_dias = 'tabla', origen = 'real', dias_anticipacion_producto = dias_anticipacion
                     WHERE sku = '20999999'""")
    try:
        d = cliente.get("/productos/20999999", headers=operario).json()
        assert (d["ean"], d["tipo_retiro"], d["origen_dias"], d["origen"]) == \
            ("0780000000017", "Yogurt, leche cultivada", "tabla", "real")
        assert d["dias_anticipacion"] == p["dias_anticipacion"]
    finally:
        with _bd() as c:
            c.execute("""UPDATE dw.dim_producto SET ean = %s, tipo_retiro = %s, origen_dias = %s, origen = %s,
                             dias_anticipacion_producto = %s WHERE sku = '20999999'""",
                      (p["ean"], p["tipo_retiro"], p["origen_dias"], p["origen"], p["dias_anticipacion_producto"]))
