from datetime import date, timedelta

import pandas as pd
import pytest

from merma_etl import indice as ix

HOY = date(2026, 10, 27)


# ---------- Fórmulas (RF-20 a RF-24) ----------

@pytest.mark.requisito("RF-22", "RF-24")
def test_ejemplo_del_informe():
    """stock 120, VPD 15, DHR 5 → UR = 45, IR = 0,375 (y DC = 8)."""
    ur = ix.unidades_en_riesgo(120, 15, 5)
    assert ur == 45
    assert ix.indice_riesgo(ur, 120) == pytest.approx(0.375)
    assert ix.dias_cobertura(120, 15) == 8


@pytest.mark.requisito("RF-21")
def test_vpd():
    assert ix.venta_promedio_diaria(105, 7) == 15
    with pytest.raises(ValueError):
        ix.venta_promedio_diaria(10, 0)


@pytest.mark.requisito("RF-20")
def test_dhr_aplica_anticipacion_de_la_categoria():
    venc = date(2026, 11, 5)
    assert ix.dias_hasta_retiro(venc, 3, HOY) == 6   # 5 nov − 3 días − 27 oct
    assert ix.dias_hasta_retiro(venc, 0, HOY) == 9


@pytest.mark.requisito("RF-24")
def test_sin_riesgo_si_se_alcanza_a_vender():
    assert ix.unidades_en_riesgo(50, 15, 5) == 0
    assert ix.indice_riesgo(0, 50) == 0


@pytest.mark.requisito("RF-24")
def test_dhr_vencido_deja_todo_el_stock_en_riesgo():
    ur = ix.unidades_en_riesgo(40, 10, -2)
    assert ur == 40
    assert ix.indice_riesgo(ur, 40) == 1


@pytest.mark.requisito("RF-22", "RF-24")
def test_sin_ventas_todo_en_riesgo_y_cobertura_indefinida():
    assert ix.dias_cobertura(30, 0) is None
    assert ix.indice_riesgo(ix.unidades_en_riesgo(30, 0, 4), 30) == 1


@pytest.mark.requisito("RF-24")
def test_stock_cero_no_tiene_riesgo():
    assert ix.indice_riesgo(0, 0) == 0


@pytest.mark.parametrize("ir,nivel", [(0, "bajo"), (0.249, "bajo"), (0.25, "medio"), (0.375, "medio"),
                                      (0.5, "alto"), (1, "alto")])
@pytest.mark.requisito("RF-26")
def test_clasificacion_por_umbrales(ir, nivel):
    assert ix.clasificar(ir, 0.25, 0.5) == nivel


@pytest.mark.requisito("RF-26")
def test_cambiar_umbral_cambia_la_clasificacion():  # RF-26
    assert ix.clasificar(0.375, 0.25, 0.5) == "medio"
    assert ix.clasificar(0.375, 0.20, 0.35) == "alto"


@pytest.mark.parametrize("medio,alto", [(0.5, 0.5), (0.6, 0.4), (0, 0.5), (0.2, 1.2)])
@pytest.mark.requisito("RF-26")
def test_umbrales_incoherentes(medio, alto):
    with pytest.raises(ValueError):
        ix.clasificar(0.3, medio, alto)


# ---------- Cálculo sobre DataFrames ----------

def _productos(inventario, ventas, fecha):
    return ix.calcular_indicadores(inventario, ventas, fecha).productos

def _inventario(**cambios):
    base = {"producto_key": 1, "stock": 120, "fecha_vencimiento": HOY + timedelta(days=8),
            "dias_anticipacion": 3, "dias_vpd": 7, "umbral_medio": 0.25, "umbral_alto": 0.5}
    return pd.DataFrame([{**base, **cambios}])


def _ventas(producto, unidades_por_dia, dias):
    return pd.DataFrame([{"producto_key": producto, "fecha": HOY - timedelta(days=d), "unidades": unidades_por_dia}
                         for d in range(1, dias + 1)])


@pytest.mark.requisito("RF-20", "RF-21", "RF-22", "RF-24", "RF-26")
def test_calculo_completo_del_ejemplo():
    r = _productos(_inventario(), _ventas(1, 15, 7), HOY).iloc[0]
    assert (r.vpd, r.dhr, r.dc, r.ur, r.ir, r.nivel) == (15, 5, 8, 45, 0.375, "medio")
    assert r.dias_hasta_vencimiento == 8


@pytest.mark.requisito("RF-21")
def test_ventana_vpd_usa_solo_los_ultimos_n_dias():
    ventas = pd.concat([_ventas(1, 15, 7),
                        pd.DataFrame([{"producto_key": 1, "fecha": HOY - timedelta(days=8), "unidades": 500},
                                      {"producto_key": 1, "fecha": HOY, "unidades": 500}])])
    r = _productos(_inventario(), ventas, HOY).iloc[0]
    assert r.vpd == 15  # ignora el día 8 hacia atrás y el mismo día de cálculo


@pytest.mark.requisito("RF-21")
def test_dias_sin_ventas_cuentan_como_cero():
    ventas = _ventas(1, 15, 7).iloc[:4]   # solo 4 de 7 días con ventas
    r = _productos(_inventario(), ventas, HOY).iloc[0]
    assert r.vpd == pytest.approx(60 / 7, abs=1e-3)


@pytest.mark.requisito("RF-25")
def test_cambiar_n_de_la_categoria_recalcula_la_vpd():  # RF-25
    ventas = pd.concat([_ventas(1, 15, 7), pd.DataFrame(
        [{"producto_key": 1, "fecha": HOY - timedelta(days=d), "unidades": 0} for d in range(8, 15)])])
    con_7 = _productos(_inventario(dias_vpd=7), ventas, HOY).iloc[0]
    con_14 = _productos(_inventario(dias_vpd=14), ventas, HOY).iloc[0]
    assert con_7.vpd == 15 and con_14.vpd == 7.5
    assert con_14.ir > con_7.ir


@pytest.mark.requisito("RF-29")
def test_ordena_de_mayor_a_menor_indice():
    inv = pd.concat([_inventario(producto_key=1), _inventario(producto_key=2, stock=40),
                     _inventario(producto_key=3, stock=300)])
    ventas = pd.concat([_ventas(1, 15, 7), _ventas(2, 15, 7), _ventas(3, 15, 7)])
    r = _productos(inv, ventas, HOY)
    assert list(r.producto_key) == [3, 1, 2]
    assert r.ir.between(0, 1).all()


@pytest.mark.requisito("RF-24")
def test_producto_sin_stock_ni_vencimiento():
    r = _productos(_inventario(stock=0, fecha_vencimiento=None), _ventas(1, 5, 7), HOY).iloc[0]
    assert (r.ur, r.ir, r.nivel) == (0, 0, "bajo")
    assert pd.isna(r.dhr)


# ---------- Reparto FEFO entre lotes ----------

@pytest.mark.requisito("RF-24")
def test_fefo_un_lote_equivale_a_la_formula_del_informe():
    assert ix.repartir_fefo([(120, 5)], 15) == [(75, 45)]


@pytest.mark.requisito("RF-24")
def test_fefo_la_demanda_va_primero_al_lote_que_vence_antes():
    # lote A: 30 u., DHR 1 → vende 20, retira 10; lote B: 60 u., DHR 4 → vende las 60 restantes
    assert ix.repartir_fefo([(30, 1), (60, 4)], 20) == [(20, 10), (60, 0)]


@pytest.mark.requisito("RF-24")
def test_fefo_lote_ya_vencido_no_absorbe_demanda():
    assert ix.repartir_fefo([(10, -1), (50, 3)], 10) == [(0, 10), (30, 20)]


@pytest.mark.requisito("RF-24")
def test_fefo_sin_ventas_todo_en_riesgo():
    assert ix.repartir_fefo([(10, 2), (5, 6)], 0) == [(0, 10), (0, 5)]


def _inventario_lotes(lotes, **cambios):
    base = {"producto_key": 1, "dias_anticipacion": 3, "dias_vpd": 7, "umbral_medio": 0.25, "umbral_alto": 0.5}
    return pd.DataFrame([{**base, "lote": l, "stock": st, "fecha_vencimiento": HOY + timedelta(days=dhr + 3),
                          **cambios} for l, st, dhr in lotes])


@pytest.mark.requisito("RF-24", "RF-27")
def test_producto_con_dos_lotes_suma_el_riesgo_de_cada_lote():
    r = ix.calcular_indicadores(_inventario_lotes([("B", 60, 4), ("A", 30, 1)]), _ventas(1, 20, 7), HOY)
    p = r.productos.iloc[0]
    assert (p.stock, p.lotes, p.ur, p.ir, p.dhr, p.nivel) == (90, 2, 10, 0.1111, 1, "bajo")
    assert p.fecha_vencimiento == HOY + timedelta(days=4)          # el lote que vence primero
    assert list(r.lotes.lote) == ["A", "B"]                         # ordenados por vencimiento
    assert list(r.lotes.ur) == [10, 0] and list(r.lotes.unidades_vendibles) == [20, 60]
    assert (r.lotes.ur + r.lotes.unidades_vendibles == r.lotes.stock).all()


@pytest.mark.requisito("RF-24")
def test_sin_separar_lotes_el_riesgo_se_sobreestima():
    """Con un solo vencimiento (el más próximo) el mismo producto parece de riesgo alto."""
    agregado = _productos(_inventario_lotes([("TOTAL", 90, 1)]), _ventas(1, 20, 7), HOY).iloc[0]
    assert (agregado.ur, agregado.nivel) == (70, "alto")


@pytest.mark.requisito("RF-24")
def test_lotes_sin_stock_no_se_consideran():
    r = ix.calcular_indicadores(_inventario_lotes([("A", 0, 1), ("B", 40, 2)]), _ventas(1, 10, 7), HOY)
    assert r.productos.iloc[0].lotes == 1 and list(r.lotes.lote) == ["B"]


# ---------- Estado del cálculo según el historial (RF-21, RF-36) ----------

def _dias_inventario(producto, dias):
    """Días con registro de inventario, contando hacia atrás desde el día anterior al cálculo."""
    return pd.DataFrame([{"producto_key": producto, "fecha": HOY - timedelta(days=d)} for d in range(1, dias + 1)],
                        columns=["producto_key", "fecha"])


@pytest.mark.requisito("RF-21")
def test_historial_completo_da_el_mismo_resultado():  # RF-21
    r = ix.calcular_indicadores(_inventario(), _ventas(1, 15, 7), HOY, _dias_inventario(1, 7)).productos.iloc[0]
    assert (r.estado_calculo, r.dias_historial, r.vpd, r.ur, r.ir) == ("completo", 7, 15, 45, 0.375)


@pytest.mark.requisito("RF-21")
def test_historial_parcial_usa_los_dias_disponibles():  # RF-21
    """Producto con 3 días en sala: la VPD divide por 3, no por n = 7."""
    r = ix.calcular_indicadores(_inventario(), _ventas(1, 15, 3), HOY, _dias_inventario(1, 3)).productos.iloc[0]
    assert (r.estado_calculo, r.dias_historial, r.vpd) == ("parcial", 3, 15)
    assert (r.ur, r.ir, r.nivel) == (45, 0.375, "medio")


@pytest.mark.requisito("RF-21")
def test_ventas_de_dias_sin_inventario_no_cuentan():  # RF-21
    ventas = pd.concat([_ventas(1, 15, 3), pd.DataFrame([{"producto_key": 1, "fecha": HOY - timedelta(days=5),
                                                          "unidades": 300}])])
    r = ix.calcular_indicadores(_inventario(), ventas, HOY, _dias_inventario(1, 3)).productos.iloc[0]
    assert r.vpd == 15


@pytest.mark.requisito("RF-21", "RF-36")
def test_sin_historial_no_tiene_indice_ni_nivel():  # RF-21, RF-36
    calculo = ix.calcular_indicadores(_inventario(), _ventas(1, 15, 7), HOY, _dias_inventario(1, 0))
    r = calculo.productos.iloc[0]
    assert (r.estado_calculo, r.dias_historial, r.stock, r.dhr) == ("sin_historial", 0, 120, 5)
    assert all(pd.isna(r[c]) for c in ("vpd", "dc", "ur", "ir", "nivel"))
    assert calculo.lotes.empty                                   # sin reparto por lote


@pytest.mark.requisito("RF-21", "RF-29")
def test_sin_historial_va_al_final_del_listado():  # RF-21, RF-29
    inventario = pd.concat([_inventario(producto_key=1), _inventario(producto_key=2)])
    dias = pd.concat([_dias_inventario(1, 0), _dias_inventario(2, 7)])
    r = ix.calcular_indicadores(inventario, _ventas(2, 1, 7), HOY, dias).productos
    assert list(r.producto_key) == [2, 1] and list(r.estado_calculo) == ["completo", "sin_historial"]
