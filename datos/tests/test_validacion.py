

from datetime import date

import pandas as pd
import pytest

from merma_etl.validacion import Contexto, validar

pytestmark = pytest.mark.requisito("RF-10", "RF-11")

CTX = Contexto(hoy=date(2026, 10, 27), skus={"20010001", "20010002"},
               categorias={"lacteos", "quesos"}, motivos={"vencimiento", "deterioro", "otro"})


def _df(filas):
    df = pd.DataFrame(filas).astype(str)
    df.insert(0, "_fila", range(2, len(df) + 2))
    return df


def _stock(**cambios):
    return {"fecha": "2026-10-20", "sku": "20010001", "stock": "10", "fecha_vencimiento": "2026-10-30", **cambios}


def test_fila_correcta_pasa_y_queda_tipada():
    r = validar(_df([_stock()]), "stock", CTX)
    assert r.rechazos.empty
    fila = r.validos.iloc[0]
    assert fila.fecha == date(2026, 10, 20) and fila.stock == 10.0 and fila.sku == "20010001"


def test_nulos_obligatorios_se_rechazan():
    r = validar(_df([_stock(sku=""), _stock(sku="20010002", stock="")]), "stock", CTX)
    assert len(r.validos) == 0
    assert list(r.rechazos.motivo) == ["sku vacío", "stock vacío"]
    assert list(r.rechazos.fila) == [2, 3]


def test_fechas_invalidas_y_futuras():
    r = validar(_df([_stock(fecha="31/09/2026"), _stock(sku="20010002", fecha="2026-12-01")]), "stock", CTX)
    assert len(r.rechazos) == 2
    assert "fecha inválida" in r.rechazos.motivo[0]
    assert "fecha futura" in r.rechazos.motivo[1]


def test_formatos_distintos_se_estandarizan():  # RF-11
    r = validar(_df([_stock(sku=" 20010001 ", fecha="20/10/2026", fecha_vencimiento="30-10-2026", stock="10,5")]),
                "stock", CTX)
    assert r.rechazos.empty
    fila = r.validos.iloc[0]
    assert (fila.sku, fila.fecha, fila.fecha_vencimiento, fila.stock) == \
        ("20010001", date(2026, 10, 20), date(2026, 10, 30), 10.5)


def test_negativos_y_no_numericos():
    r = validar(_df([_stock(stock="-5"), _stock(sku="20010002", stock="doce")]), "stock", CTX)
    assert list(r.rechazos.motivo) == ["stock negativo", "stock: valor no numérico: 'doce'"]


def test_sku_inexistente():
    r = validar(_df([_stock(sku="29999999")]), "stock", CTX)
    assert "no existe en el maestro" in r.rechazos.motivo[0]


def test_vencimiento_obligatorio_solo_con_stock():
    r = validar(_df([_stock(fecha_vencimiento=""), _stock(sku="20010002", stock="0", fecha_vencimiento="")]),
                "stock", CTX)
    assert len(r.rechazos) == 1 and len(r.validos) == 1
    assert r.validos.iloc[0].stock == 0


def test_duplicado_exacto_conserva_el_primero():
    r = validar(_df([_stock(), _stock(sku=" 20010001"), _stock(sku="20010002")]), "stock", CTX)
    assert len(r.validos) == 2
    assert r.rechazos.motivo[0] == "registro duplicado (repite la fila 2)"


def test_clave_duplicada_con_valores_distintos_rechaza_todas():
    r = validar(_df([_stock(), _stock(stock="99"), _stock(sku="20010002")]), "stock", CTX)
    assert len(r.validos) == 1
    assert len(r.rechazos) == 2
    assert all("filas 2, 3" in m for m in r.rechazos.motivo)


def test_rechazo_guarda_los_datos_originales():
    r = validar(_df([_stock(stock="doce")]), "stock", CTX)
    assert r.rechazos.datos[0]["stock"] == "doce"


def test_merma_motivo_opcional_sinonimos_y_desconocido():
    filas = [{"folio": "m-1", "fecha": "2026-10-20", "sku": "20010001", "cantidad": "2", "motivo": ""},
             {"folio": "M-2", "fecha": "2026-10-20", "sku": "20010001", "cantidad": "1", "motivo": "VENCIDO"},
             {"folio": "M-3", "fecha": "2026-10-20", "sku": "20010001", "cantidad": "1", "motivo": "extraviado"},
             {"folio": "M-4", "fecha": "2026-10-20", "sku": "20010001", "cantidad": "0", "motivo": "deterioro"}]
    r = validar(_df(filas), "merma", CTX)
    assert list(r.validos.motivo) == ["otro", "vencimiento"]
    assert list(r.validos.folio) == ["M-1", "M-2"]
    assert list(r.rechazos.motivo) == ["motivo desconocido: extraviado", "cantidad debe ser mayor a 0"]


def test_productos_categoria_y_unidad():
    filas = [{"sku": "1001", "descripcion": "Yogur", "categoria": " LÁCTEOS ", "unidad_medida": "",
              "costo_unitario": "300", "marca": ""},
             {"sku": "1002", "descripcion": "Audífonos", "categoria": "Electrónica", "unidad_medida": "UN",
              "costo_unitario": "1", "marca": ""}]
    r = validar(_df(filas), "productos", CTX)
    assert r.validos.iloc[0].categoria == "lacteos" and r.validos.iloc[0].unidad_medida == "UN"
    assert r.rechazos.motivo[0] == "categoría desconocida: electronica"


def test_calendario_rango_de_dias():
    filas = [{"categoria": "Lácteos", "dias_anticipacion": "3"},
             {"categoria": "Flores", "dias_anticipacion": "tres"},
             {"categoria": "Quesos", "dias_anticipacion": "90"}]
    r = validar(_df(filas), "calendario_retiro", CTX)
    assert list(r.validos.categoria) == ["lacteos"]
    assert len(r.rechazos) == 2


def test_columnas_opcionales_ausentes():
    df = _df([{"sku": "1001", "descripcion": "Yogur", "categoria": "lacteos"}])
    r = validar(df, "productos", CTX)
    assert r.rechazos.empty and r.validos.iloc[0].unidad_medida == "UN"


def _producto(**cambios):
    return {"sku": "20010009", "descripcion": "Yogur ficticio", "categoria": "lacteos", **cambios}


@pytest.mark.requisito("RF-20")
def test_productos_con_calendario_propio():  # RF-20
    r = validar(_df([_producto(ean="07800000000017", dias_anticipacion="10", tipo_retiro="Yogurt",
                               origen_dias="Tabla", origen="REAL"),
                     _producto(sku="20010010")]), "productos", CTX)
    assert r.rechazos.empty
    con, sin = r.validos.iloc[0], r.validos.iloc[1]
    assert (con.ean, con.dias_anticipacion, con.origen_dias, con.origen) == ("07800000000017", 10, "tabla", "real")
    assert sin.dias_anticipacion is None and sin.ean is None      # opcionales: se usan los del área


@pytest.mark.requisito("RF-20")
@pytest.mark.parametrize("cambios,motivo", [
    (dict(dias_anticipacion="61"), "dias_anticipacion fuera de rango"),
    (dict(ean="12AB"), "EAN con formato inválido"),
    (dict(origen="ficticio"), "origen desconocido"),
    (dict(origen_dias="respaldo"), "origen_dias informado sin dias_anticipacion"),
])
def test_productos_calendario_invalido(cambios, motivo):  # RF-20
    r = validar(_df([_producto(**cambios)]), "productos", CTX)
    assert r.validos.empty and motivo in r.rechazos.motivo.iloc[0]
