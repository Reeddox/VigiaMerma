"""Base mixta (RF-42): productos de una selección y movimientos simulados, reproducibles.

Solo usa la selección ficticia de conftest.py: nunca datos de la sucursal."""
from datetime import date, timedelta

import pandas as pd
import pytest

from merma_etl import generador as g
from merma_etl import generador_mixto as gm
from merma_etl.extraccion import leer_archivo

DESDE, HASTA = date(2026, 9, 1), date(2026, 10, 30)


@pytest.fixture(scope="module")
def mixta(seleccion_simulada, tmp_path_factory):
    carpeta = tmp_path_factory.mktemp("mixta")
    return carpeta, gm.generar_mixta(seleccion_simulada, carpeta, DESDE, HASTA, semilla=11)


def _productos(carpeta):
    return pd.read_excel(carpeta / "productos.xlsx", dtype=str, keep_default_na=False).set_index("sku")


def _stock(carpeta):
    return pd.concat([pd.read_csv(f, sep=";", dtype=str, keep_default_na=False, encoding="utf-8-sig")
                      for f in sorted(carpeta.glob("stock_*.csv"))], ignore_index=True)


@pytest.mark.requisito("RF-42")
def test_lee_solo_los_seleccionados_y_conserva_ceros(seleccion_simulada):  # RF-42
    sel = gm.leer_seleccion(seleccion_simulada)
    assert len(sel) == 11 and "30000012" not in set(sel["sku"])
    assert sel.set_index("sku").at["30000001", "ean"] == "0780000000017"


@pytest.mark.requisito("RF-42")
def test_completa_pescados_y_congelados_y_conserva_los_controles(mixta):  # RF-42
    carpeta, p = mixta
    assert p["productos_por_area"]["pescados"] == p["productos_por_area"]["congelados"] == gm.MINIMO_POR_AREA
    for prefijo, nombres in gm.RELLENO.values():     # alcanzan los nombres para el mínimo, sin repetir
        assert len(set(nombres)) == len(nombres) >= gm.MINIMO_POR_AREA
    productos = _productos(carpeta)
    assert {"20999999", "20999998"} <= set(productos.index)
    assert (productos["origen"] == "real").sum() == 11
    assert (productos.loc[productos.index.str.startswith(("9007", "9009")), "origen"] == "simulado").all()
    assert productos.at["30000001", "ean"] == "0780000000017"
    assert p["dias"] == (HASTA - DESDE).days + 1 and p["rechazos_esperados"] == 0


@pytest.mark.requisito("RF-20", "RF-24")
def test_controles_llevan_sus_dias_explicitos(mixta):  # RF-20, RF-24
    """Los controles conservan los días de lácteos del modo de prueba (3), aunque el área use otros."""
    carpeta, p = mixta
    productos = _productos(carpeta)
    assert productos.loc[["20999999", "20999998"], "dias_anticipacion"].tolist() == ["3", "3"]
    assert gm.DIAS_AREA["lacteos"] != 3
    ultimo = leer_archivo(carpeta / f"stock_{HASTA:%Y%m%d}.csv", "stock").set_index("sku")
    fecha_calculo = HASTA + timedelta(days=1)
    assert ultimo.at["20999999", "fecha_vencimiento"] == (fecha_calculo + timedelta(days=5 + 3)).isoformat()


@pytest.mark.requisito("RF-20")
def test_calendario_por_producto_con_respaldo_del_area(mixta):  # RF-20
    carpeta, _ = mixta
    productos = _productos(carpeta)
    assert productos.at["30000003", "dias_anticipacion"] == "20"           # días propios (tabla)
    assert productos.at["30000008", "origen_dias"] == "respaldo"
    assert productos.at["30000010", "dias_anticipacion"] == ""             # sin días: usa los del área
    assert productos.at["90090001", "dias_anticipacion"] == ""
    calendario = pd.read_excel(carpeta / "calendario_retiro.xlsx", dtype=str).set_index("categoria")
    assert calendario.at["Frutas y verduras", "dias_anticipacion"] == str(gm.DIAS_AREA["frutas_verduras"])


@pytest.mark.requisito("RF-42")
def test_vida_util_mayor_que_la_anticipacion(mixta):  # RF-42
    carpeta, _ = mixta
    for p in gm.leer_productos_simulacion(carpeta):
        assert p.vida_util > p.antic, p.sku
        # entre la recepción y el retiro alcanza a venderse una caja con la demanda media
        assert p.vida_util - p.antic >= p.ut / p.demanda, p.sku


def _recepciones(carpeta) -> pd.DataFrame:
    """Lotes recibidos durante el período: el día de su recepción aparecen con la cantidad completa
    (en la simulación, la reposición es lo último del día)."""
    s = _stock(carpeta)
    s = s[s["lote"].str.match(r"^L\d{6}$")]
    s = s[s["lote"].str[1:] == pd.to_datetime(s["fecha"]).dt.strftime("%y%m%d")]
    return s.assign(stock=s["stock"].astype(int))


@pytest.mark.requisito("RF-42")
def test_reposicion_en_cajas_completas_de_ut(mixta, seleccion_simulada, tmp_path):  # RF-42
    carpeta, _ = mixta
    ut = {p.sku: p.ut for p in gm.leer_productos_simulacion(carpeta)}
    recibidos = _recepciones(carpeta)
    assert len(recibidos) > 50
    assert all(r.stock % ut[r.sku] == 0 for r in recibidos.itertuples())
    # La opción --sin-cajas desactiva el redondeo
    gm.generar_mixta(seleccion_simulada, tmp_path, DESDE, HASTA, semilla=11, cajas=False)
    sin_cajas = _recepciones(tmp_path)
    assert any(r.stock % ut[r.sku] != 0 for r in sin_cajas.itertuples())


@pytest.mark.requisito("RF-42")
def test_ventas_ponderadas_por_unidades_del_area(mixta):  # RF-42
    """30000001 tiene 300 unidades y 30000002 tiene 100, en la misma área: vende cerca del triple."""
    carpeta, _ = mixta
    demanda = {p.sku: p.demanda for p in gm.leer_productos_simulacion(carpeta)}
    assert demanda["30000001"] / demanda["30000002"] == pytest.approx(3, rel=0.01)
    ventas = pd.concat([pd.read_csv(f, sep=";", dtype=str, encoding="utf-8-sig")
                        for f in carpeta.glob("ventas_*.csv")])
    total = ventas.assign(unidades=ventas["unidades"].astype(int)).groupby("sku")["unidades"].sum()
    assert 2.4 <= total["30000001"] / total["30000002"] <= 3.6


@pytest.mark.requisito("RF-42")
def test_misma_semilla_mismos_archivos(seleccion_simulada, tmp_path):  # RF-42
    a = gm.generar_mixta(seleccion_simulada, tmp_path / "a", DESDE, DESDE + timedelta(days=20), semilla=3)
    b = gm.generar_mixta(seleccion_simulada, tmp_path / "b", DESDE, DESDE + timedelta(days=20), semilla=3)
    c = gm.generar_mixta(seleccion_simulada, tmp_path / "c", DESDE, DESDE + timedelta(days=20), semilla=4)
    assert a == b and a["seleccion"]["sha256"] == c["seleccion"]["sha256"]
    csv = sorted(f.name for f in (tmp_path / "a").glob("*.csv"))
    assert len(csv) == 3 * 21 + 1
    for nombre in csv + ["parametros_generacion.json"]:
        assert (tmp_path / "a" / nombre).read_bytes() == (tmp_path / "b" / nombre).read_bytes(), nombre
    pd.testing.assert_frame_equal(_productos(tmp_path / "a"), _productos(tmp_path / "b"))
    assert any((tmp_path / "a" / n).read_bytes() != (tmp_path / "c" / n).read_bytes() for n in csv)


# ---------------------------------------------------------------- modo diario (parte pura)

def _producto_quieto(**cambios) -> gm.ProductoMixto:
    """Producto sin demanda ni reposición: el stock solo cambia por las acciones."""
    base = dict(sku="30000099", ean="", descripcion="Ficticio", area="lacteos", origen="simulado",
                unidades_totales=1, ut=1, costo=100, vida_util=60, demanda=0.0, sobrepedido=1.0, antic=3,
                dias_propios=None)
    return gm.ProductoMixto(**{**base, **cambios})


def _simular(acciones, dia=date(2026, 12, 1)):
    p = _producto_quieto()
    lotes = {p.sku: [[50, dia + timedelta(days=20), "LA"], [30, dia + timedelta(days=30), "LB"]]}
    return gm.simular_siguiente_dia([p], lotes, dia, acciones, semilla=1)


def _por_lote(resultado):
    return {f["lote"]: int(f["stock"]) for f in resultado["stock"]}


@pytest.mark.requisito("RF-42")
def test_retiro_atendido_baja_el_lote_y_registra_merma():  # RF-42
    sin = _simular([])
    con = _simular([gm.Accion(1, "30000099", "retiro", 5, "LB")])
    assert _por_lote(con) == {**_por_lote(sin), "LB": _por_lote(sin)["LB"] - 5}
    assert {"fecha": "2026-12-01", "sku": "30000099", "cantidad": "5", "motivo": "retiro_calendario"} in con["merma"]
    # Sin lote indicado, sale del que vence primero
    primero = _simular([gm.Accion(2, "30000099", "retiro", 4, None)])
    assert _por_lote(primero)["LA"] == _por_lote(sin)["LA"] - 4


@pytest.mark.requisito("RF-42")
def test_rebaja_vende_mas_y_reubicacion_no_cambia_nada():  # RF-42
    sin = _simular([])
    rebaja = _simular([gm.Accion(1, "30000099", "rebaja", 6)])
    vendidas = lambda r: sum(int(v["unidades"]) for v in r["ventas"])  # noqa: E731
    assert vendidas(rebaja) == vendidas(sin) + 6
    assert _por_lote(rebaja)["LA"] == _por_lote(sin)["LA"] - 6          # se vende primero lo que vence antes
    otras = _simular([gm.Accion(1, "30000099", "reubicacion", 0), gm.Accion(2, "30000099", "sin_accion", 0)])
    assert otras["stock"] == sin["stock"] and otras["merma"] == sin["merma"] and otras["aplicadas"] == []


@pytest.mark.requisito("RF-42")
def test_dia_siguiente_es_determinista():  # RF-42
    p = _producto_quieto(demanda=8.0, ut=6)
    lotes = {p.sku: [[20, date(2026, 12, 10), "LA"]]}
    a = gm.simular_siguiente_dia([p], lotes, date(2026, 12, 1), [], semilla=9)
    b = gm.simular_siguiente_dia([p], lotes, date(2026, 12, 1), [], semilla=9)
    assert a == b and lotes[p.sku] == [[20, date(2026, 12, 10), "LA"]]   # no modifica el estado recibido


def test_seleccion_con_area_desconocida(tmp_path):
    pd.DataFrame([{c: "" for c in gm.COLUMNAS_SELECCION} | {
        "sku": "30000001", "ean": "7800000000017", "descripcion": "X", "area": "electronica",
        "unidades_totales": "1", "ut": "1", "seleccionado": "si"}]).to_excel(tmp_path / "s.xlsx", index=False)
    with pytest.raises(ValueError, match="área desconocida"):
        gm.leer_seleccion(tmp_path / "s.xlsx")


def test_el_modo_de_prueba_no_cambia():
    """El modo simulado de 36 productos se mantiene para las pruebas existentes."""
    assert len(g.PRODUCTOS) + 2 == 36
