from datetime import date, timedelta

import pandas as pd
import pytest

from merma_etl import indice as ix

HOY = date(2026, 10, 27)


# ---------- Fórmulas (RF-20 a RF-24) ----------

def test_ejemplo_del_informe():
    """stock 120, VPD 15, DHR 5 → UR = 45, IR = 0,375 (y DC = 8)."""
    ur = ix.unidades_en_riesgo(120, 15, 5)
    assert ur == 45
    assert ix.indice_riesgo(ur, 120) == pytest.approx(0.375)
    assert ix.dias_cobertura(120, 15) == 8


def test_vpd():
    assert ix.venta_promedio_diaria(105, 7) == 15
    with pytest.raises(ValueError):
        ix.venta_promedio_diaria(10, 0)


def test_dhr_aplica_anticipacion_de_la_categoria():
    venc = date(2026, 11, 5)
    assert ix.dias_hasta_retiro(venc, 3, HOY) == 6   # 5 nov − 3 días − 27 oct
    assert ix.dias_hasta_retiro(venc, 0, HOY) == 9


def test_sin_riesgo_si_se_alcanza_a_vender():
    assert ix.unidades_en_riesgo(50, 15, 5) == 0
    assert ix.indice_riesgo(0, 50) == 0


def test_dhr_vencido_deja_todo_el_stock_en_riesgo():
    ur = ix.unidades_en_riesgo(40, 10, -2)
    assert ur == 40
    assert ix.indice_riesgo(ur, 40) == 1


def test_sin_ventas_todo_en_riesgo_y_cobertura_indefinida():
    assert ix.dias_cobertura(30, 0) is None
    assert ix.indice_riesgo(ix.unidades_en_riesgo(30, 0, 4), 30) == 1


def test_stock_cero_no_tiene_riesgo():
    assert ix.indice_riesgo(0, 0) == 0


@pytest.mark.parametrize("ir,nivel", [(0, "bajo"), (0.249, "bajo"), (0.25, "medio"), (0.375, "medio"),
                                      (0.5, "alto"), (1, "alto")])
def test_clasificacion_por_umbrales(ir, nivel):
    assert ix.clasificar(ir, 0.25, 0.5) == nivel


def test_cambiar_umbral_cambia_la_clasificacion():  # RF-26
    assert ix.clasificar(0.375, 0.25, 0.5) == "medio"
    assert ix.clasificar(0.375, 0.20, 0.35) == "alto"


@pytest.mark.parametrize("medio,alto", [(0.5, 0.5), (0.6, 0.4), (0, 0.5), (0.2, 1.2)])
def test_umbrales_incoherentes(medio, alto):
    with pytest.raises(ValueError):
        ix.clasificar(0.3, medio, alto)


# ---------- Cálculo sobre DataFrames ----------

def _inventario(**cambios):
    base = {"producto_key": 1, "stock": 120, "fecha_vencimiento": HOY + timedelta(days=8),
            "dias_anticipacion": 3, "dias_vpd": 7, "umbral_medio": 0.25, "umbral_alto": 0.5}
    return pd.DataFrame([{**base, **cambios}])


def _ventas(producto, unidades_por_dia, dias):
    return pd.DataFrame([{"producto_key": producto, "fecha": HOY - timedelta(days=d), "unidades": unidades_por_dia}
                         for d in range(1, dias + 1)])


def test_calculo_completo_del_ejemplo():
    r = ix.calcular_indicadores(_inventario(), _ventas(1, 15, 7), HOY).iloc[0]
    assert (r.vpd, r.dhr, r.dc, r.ur, r.ir, r.nivel) == (15, 5, 8, 45, 0.375, "medio")
    assert r.dias_hasta_vencimiento == 8


def test_ventana_vpd_usa_solo_los_ultimos_n_dias():
    ventas = pd.concat([_ventas(1, 15, 7),
                        pd.DataFrame([{"producto_key": 1, "fecha": HOY - timedelta(days=8), "unidades": 500},
                                      {"producto_key": 1, "fecha": HOY, "unidades": 500}])])
    r = ix.calcular_indicadores(_inventario(), ventas, HOY).iloc[0]
    assert r.vpd == 15  # ignora el día 8 hacia atrás y el mismo día de cálculo


def test_dias_sin_ventas_cuentan_como_cero():
    ventas = _ventas(1, 15, 7).iloc[:4]   # solo 4 de 7 días con ventas
    r = ix.calcular_indicadores(_inventario(), ventas, HOY).iloc[0]
    assert r.vpd == pytest.approx(60 / 7, abs=1e-3)


def test_cambiar_n_de_la_categoria_recalcula_la_vpd():  # RF-25
    ventas = pd.concat([_ventas(1, 15, 7), pd.DataFrame(
        [{"producto_key": 1, "fecha": HOY - timedelta(days=d), "unidades": 0} for d in range(8, 15)])])
    con_7 = ix.calcular_indicadores(_inventario(dias_vpd=7), ventas, HOY).iloc[0]
    con_14 = ix.calcular_indicadores(_inventario(dias_vpd=14), ventas, HOY).iloc[0]
    assert con_7.vpd == 15 and con_14.vpd == 7.5
    assert con_14.ir > con_7.ir


def test_ordena_de_mayor_a_menor_indice():
    inv = pd.concat([_inventario(producto_key=1), _inventario(producto_key=2, stock=40),
                     _inventario(producto_key=3, stock=300)])
    ventas = pd.concat([_ventas(1, 15, 7), _ventas(2, 15, 7), _ventas(3, 15, 7)])
    r = ix.calcular_indicadores(inv, ventas, HOY)
    assert list(r.producto_key) == [3, 1, 2]
    assert r.ir.between(0, 1).all()


def test_producto_sin_stock_ni_vencimiento():
    r = ix.calcular_indicadores(_inventario(stock=0, fecha_vencimiento=None), _ventas(1, 5, 7), HOY).iloc[0]
    assert (r.ur, r.ir, r.nivel) == (0, 0, "bajo")
    assert pd.isna(r.dhr)
