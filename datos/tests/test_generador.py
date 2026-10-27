import json
from datetime import date

import pandas as pd

from merma_etl.extraccion import leer_archivo, listar_archivos
from merma_etl.generador import generar


def test_genera_archivos_y_manifiesto(datos_prueba):
    carpeta, m = datos_prueba
    archivos = listar_archivos(carpeta)
    assert len(archivos) == 2 + 3 * 45
    assert (carpeta / "errores_inyectados.json").exists()
    assert m["rechazos_esperados"] == sum(e["rechazos"] for e in m["errores"]) > 10
    assert {e["efecto"] for e in m["errores"]} == {"rechazo", "estandarizado"}


def test_es_determinista(tmp_path):
    a = generar(tmp_path / "a", date(2026, 10, 26), dias=20, semilla=3)
    b = generar(tmp_path / "b", date(2026, 10, 26), dias=20, semilla=3)
    assert a == b
    assert (tmp_path / "a" / "ventas_20261020.csv").read_bytes() == (tmp_path / "b" / "ventas_20261020.csv").read_bytes()


def test_sin_errores(tmp_path):
    m = generar(tmp_path, date(2026, 10, 26), dias=15, semilla=1, con_errores=False)
    assert m["errores"] == [] and m["rechazos_esperados"] == 0


def test_producto_de_control_en_el_ultimo_cierre(datos_prueba):
    carpeta, m = datos_prueba
    df = leer_archivo(carpeta / "stock_20261026.csv", "stock")
    control = df[df.sku == "20999999"].iloc[0]
    assert control.stock == "120"
    # vencimiento = fecha de cálculo (27-oct) + DHR 5 + anticipación de lácteos 3
    assert control.fecha_vencimiento == "2026-11-04"


def test_errores_apuntan_a_filas_reales(datos_prueba):
    carpeta, m = datos_prueba
    for e in m["errores"]:
        ruta = carpeta / e["archivo"]
        tipo = listar_archivos(carpeta) and next(t for r, t in listar_archivos(carpeta) if r.name == e["archivo"])
        df = leer_archivo(ruta, tipo)
        assert e["fila"] in set(df["_fila"]), e


def test_formato_excel(tmp_path):
    generar(tmp_path, date(2026, 10, 26), dias=10, semilla=1, formato="xlsx")
    assert (tmp_path / "stock_20261026.xlsx").exists()
    assert not list(tmp_path.glob("*.csv"))
