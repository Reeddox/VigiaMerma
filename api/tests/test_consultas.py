"""Listado priorizado, productos, historial y alertas."""
import time

import pytest


@pytest.mark.requisito("RF-29")
def test_listado_ordenado_de_mayor_a_menor_indice(cliente, operario):  # RF-29
    r = cliente.get("/riesgo", headers=operario).json()
    assert r["fecha_calculo"] == "2026-10-27"
    assert r["actualizado_en"].endswith("-03:00")  # hora de Chile
    irs = [p["ir"] for p in r["productos"]]
    assert irs == sorted(irs, reverse=True) and len(irs) == 36
    assert r["resumen"]["alto"] + r["resumen"]["medio"] + r["resumen"]["bajo"] == 36
    assert all({"nivel", "dhr", "sku", "descripcion"} <= p.keys() for p in r["productos"])


@pytest.mark.requisito("RF-29")
def test_filtros_del_listado(cliente, operario):
    altos = cliente.get("/riesgo", params={"nivel": "alto"}, headers=operario).json()
    assert altos["productos"] and {p["nivel"] for p in altos["productos"]} == {"alto"}
    assert len(altos["productos"]) == altos["resumen"]["alto"]
    dos = cliente.get("/riesgo", params=[("nivel", "alto"), ("nivel", "medio")], headers=operario).json()
    assert {p["nivel"] for p in dos["productos"]} <= {"alto", "medio"}
    lacteos = cliente.get("/riesgo", params={"categoria": "lacteos"}, headers=operario).json()
    assert {p["categoria"] for p in lacteos["productos"]} == {"Lácteos"}
    assert cliente.get("/riesgo", params={"nivel": "critico"}, headers=operario).status_code == 422


@pytest.mark.requisito("RF-03", "RF-04", "RF-27", "RF-34")
def test_detalle_del_producto_de_control(cliente, operario):  # RF-27, RF-34, RF-03, RF-04
    d = cliente.get("/productos/20999999", headers=operario).json()
    assert (d["stock"], d["vpd"], d["dhr"], d["dc"], d["ur"], d["ir"], d["nivel"]) == \
        (120, 15, 5, 8, 45, 0.375, "medio")
    assert d["fecha_vencimiento"] == "2026-11-04" and d["dias_hasta_vencimiento"] == 8
    assert d["fecha_retiro"] == "2026-11-01" and d["dias_anticipacion"] == 3 and d["dias_vpd"] == 7
    assert d["categoria"] == "Lácteos"
    assert [(l["lote"], l["ur"]) for l in d["lotes"]] == [("LC-001", 45)]


@pytest.mark.requisito("RF-27", "RF-34", "RF-24")
def test_detalle_muestra_cada_lote_con_sus_unidades_a_retirar(cliente, operario):
    d = cliente.get("/productos/20999998", headers=operario).json()
    assert (d["stock"], d["ur"], d["nivel"], d["dhr"]) == (90, 10, "bajo", 1)
    assert [(l["lote"], l["dhr"], l["unidades_vendibles"], l["ur"]) for l in d["lotes"]] == \
        [("LC-A", 1, 20, 10), ("LC-B", 4, 60, 0)]
    assert d["lotes"][0]["fecha_retiro"] == "2026-10-28"


@pytest.mark.requisito("RF-05", "RNF-03")
def test_historial_de_producto_con_varios_lotes_no_duplica_ventas(cliente, operario):
    h = cliente.get("/productos/20999998/historial", headers=operario).json()
    assert all(d["ventas"] == 20 and d["stock"] == 90 for d in h["dias"])


@pytest.mark.requisito("RF-02")
def test_producto_inexistente(cliente, operario):
    assert cliente.get("/productos/00000000", headers=operario).status_code == 404


@pytest.mark.parametrize("q,sku", [("20999999", "20999999"), ("yogur control", "20999999"),
                                   ("LECHE ENTERA", "20010001"), ("lacteos", None), ("salmon", "20070001")])
@pytest.mark.requisito("RF-02")
def test_busqueda_por_sku_o_nombre(cliente, operario, q, sku):  # RF-02
    r = cliente.get("/productos", params={"q": q}, headers=operario).json()
    if sku:
        assert r[0]["sku"] == sku
    else:
        assert r == []


@pytest.mark.requisito("RF-02")
def test_busqueda_por_categoria(cliente, operario):
    r = cliente.get("/productos", params={"categoria": "quesos"}, headers=operario).json()
    assert len(r) == 4 and all(p["categoria"] == "Quesos" for p in r)


@pytest.mark.requisito("RF-05")
def test_historial_del_producto(cliente, operario):  # RF-05
    h = cliente.get("/productos/20999999/historial", headers=operario).json()
    assert h["hasta"] == "2026-10-26" and h["desde"] == "2026-09-27" and len(h["dias"]) == 30
    assert all(d["ventas"] == 15 and d["stock"] == 120 for d in h["dias"])
    corto = cliente.get("/productos/20999999/historial", params={"desde": "2026-10-20", "hasta": "2026-10-26"},
                        headers=operario).json()
    assert len(corto["dias"]) == 7
    assert cliente.get("/productos/20999999/historial", params={"desde": "2026-10-26", "hasta": "2026-10-01"},
                       headers=operario).status_code == 422


@pytest.mark.requisito("RF-36")
def test_alertas_coinciden_con_riesgo_alto(cliente, operario):  # RF-36
    # Las alertas automáticas del último cálculo son exactamente los productos de riesgo alto
    # (otras pruebas agregan alertas de la jefatura, que no cuentan aquí).
    r = cliente.get("/riesgo", params={"nivel": "alto"}, headers=operario).json()
    alertas = [a for a in cliente.get("/alertas", headers=operario).json()
               if a["origen"] == "automatica" and a["fecha"] == r["fecha_calculo"]]
    assert {a["sku"] for a in alertas} == {p["sku"] for p in r["productos"]}
    assert all(a["estado"] == "pendiente" for a in alertas if a["atendida_por"] is None)


@pytest.mark.requisito("RF-36")
def test_marcar_alerta_como_atendida(cliente, operario):
    alerta = cliente.get("/alertas", headers=operario).json()[0]
    r = cliente.patch(f"/alertas/{alerta['alerta_id']}", json={"estado": "atendida", "accion": "retiro"},
                      headers=operario)
    assert r.status_code == 200
    assert r.json()["estado"] == "atendida" and r.json()["atendida_por"] == "Operario"
    pendientes = cliente.get("/alertas", params={"estado": "pendiente"}, headers=operario).json()
    assert alerta["alerta_id"] not in {a["alerta_id"] for a in pendientes}
    assert cliente.patch("/alertas/999999", json={"estado": "atendida"}, headers=operario).status_code == 404
    assert cliente.patch(f"/alertas/{alerta['alerta_id']}", json={"estado": "borrada"},
                         headers=operario).status_code == 422


@pytest.mark.requisito("RNF-06")
def test_tiempo_de_respuesta(cliente, operario):  # RNF-06 (en local; en la nube se mide aparte)
    inicio = time.perf_counter()
    for ruta in ("/riesgo", "/productos/20999999", "/alertas", "/productos?q=leche"):
        assert cliente.get(ruta, headers=operario).status_code == 200
    assert time.perf_counter() - inicio < 3


@pytest.mark.requisito("RNF-07")
def test_salud_sin_autenticacion(cliente):
    r = cliente.get("/salud").json()
    assert r["estado"] == "ok" and r["ultima_carga"] is not None
