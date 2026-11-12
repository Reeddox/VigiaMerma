import pandas as pd
import pytest

from merma_etl.extraccion import ErrorArchivo, detectar_tipo, leer_archivo, listar_archivos

pytestmark = pytest.mark.requisito("RF-06", "RF-07", "RF-08")


def test_detecta_tipo_por_nombre(tmp_path):
    casos = {"stock_20261026.csv": "stock", "Ventas 2026-10-26.xlsx": "ventas", "merma_x.csv": "merma",
             "productos.xlsx": "productos", "maestro_productos.csv": "productos",
             "calendario_retiro.xlsx": "calendario_retiro", "notas.txt": None, "otro.csv": None,
             "~$stock_1.xlsx": None}
    for nombre, tipo in casos.items():
        assert detectar_tipo(tmp_path / nombre) == tipo, nombre


def test_orden_de_carga(tmp_path):
    for n in ["ventas_1.csv", "merma_1.csv", "stock_1.csv", "productos.xlsx", "calendario_retiro.xlsx"]:
        (tmp_path / n).write_text("x")
    assert [t for _, t in listar_archivos(tmp_path)] == ["calendario_retiro", "productos", "stock", "ventas", "merma"]


def test_csv_punto_y_coma_conserva_todas_las_filas(tmp_path):
    ruta = tmp_path / "stock_1.csv"
    ruta.write_text("Fecha;Código;Stock disponible;Vencimiento\n2026-10-20;001;1,5;2026-10-30\n"
                    "2026-10-20;002;;\n", encoding="utf-8-sig")
    df = leer_archivo(ruta, "stock")
    assert list(df.columns) == ["_fila", "fecha", "sku", "stock", "fecha_vencimiento"]
    assert len(df) == 2
    assert df.loc[0, "sku"] == "001" and df.loc[0, "stock"] == "1,5"   # texto crudo, sin perder ceros
    assert list(df["_fila"]) == [2, 3]


def test_csv_con_coma_y_latin1(tmp_path):
    ruta = tmp_path / "ventas_1.csv"
    ruta.write_bytes("fecha,sku,unidades\n2026-10-20,001,3\n".encode("latin-1"))
    assert len(leer_archivo(ruta, "ventas")) == 1


def test_excel_y_filas_en_blanco(tmp_path):
    ruta = tmp_path / "ventas_1.xlsx"
    pd.DataFrame({"fecha": ["2026-10-20", None], "sku": ["20010001", None], "unidades": [3, None]}) \
        .to_excel(ruta, index=False)
    df = leer_archivo(ruta, "ventas")
    assert len(df) == 1 and df.loc[0, "unidades"] == "3"


def test_faltan_columnas_obligatorias(tmp_path):
    ruta = tmp_path / "ventas_1.csv"
    ruta.write_text("fecha;sku\n2026-10-20;1\n")
    with pytest.raises(ErrorArchivo, match="unidades"):
        leer_archivo(ruta, "ventas")


def test_archivo_vacio(tmp_path):
    ruta = tmp_path / "ventas_1.csv"
    ruta.write_text("")
    with pytest.raises(ErrorArchivo):
        leer_archivo(ruta, "ventas")
