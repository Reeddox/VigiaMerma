from datetime import date

import pytest

pytestmark = pytest.mark.requisito("RF-11")

from merma_etl import normalizacion as nz


@pytest.mark.parametrize("entrada,esperado", [
    ("20010001", "20010001"), ("  20010001 ", "20010001"), ("20010001.0", "20010001"),
    ("2001 0001", "20010001"), ("ab-123", "AB-123"),
])
def test_sku_se_estandariza(entrada, esperado):
    assert nz.normalizar_sku(entrada) == esperado


@pytest.mark.parametrize("entrada", ["12", "#$%&", "x" * 25])
def test_sku_invalido(entrada):
    with pytest.raises(nz.ValorInvalido):
        nz.normalizar_sku(entrada)


@pytest.mark.parametrize("entrada", ["2026-10-05", "05/10/2026", "05-10-2026", "2026/10/05",
                                     "2026-10-05 00:00:00", "05.10.2026"])
def test_fechas_en_varios_formatos(entrada):
    assert nz.parsear_fecha(entrada) == date(2026, 10, 5)


@pytest.mark.parametrize("entrada", ["31/09/2026", "2026-02-30", "ayer", "10/2026"])
def test_fechas_invalidas(entrada):
    with pytest.raises(nz.ValorInvalido):
        nz.parsear_fecha(entrada)


@pytest.mark.parametrize("entrada,esperado", [
    ("12", 12.0), ("12,5", 12.5), ("12.5", 12.5), ("1.234,5", 1234.5), (" 7 ", 7.0), ("-3", -3.0),
])
def test_numeros_formato_chileno(entrada, esperado):
    assert nz.parsear_numero(entrada) == esperado


@pytest.mark.parametrize("entrada", ["doce", "nan", "inf", "1,2,3"])
def test_numero_invalido(entrada):
    with pytest.raises(nz.ValorInvalido):
        nz.parsear_numero(entrada)


@pytest.mark.parametrize("entrada,esperado", [
    ("Lácteos", "lacteos"), (" LÁCTEOS ", "lacteos"), ("Frutas y verduras", "frutas_verduras"),
    ("FYV", "frutas_verduras"), ("Pescados y mariscos", "pescados"), ("Panadería", "panaderia"),
])
def test_categorias(entrada, esperado):
    assert nz.normalizar_categoria(entrada) == esperado


@pytest.mark.parametrize("entrada,esperado", [
    ("VENCIDO", "vencimiento"), ("Retiro por calendario", "retiro_calendario"),
    ("Dañado", "dano_manipulacion"), ("deterioro", "deterioro"),
])
def test_motivos(entrada, esperado):
    assert nz.normalizar_motivo(entrada) == esperado


def test_encabezados_con_alias():
    assert nz.normalizar_columna("Código Producto") == "sku"
    assert nz.normalizar_columna("Fecha Venc") == "fecha_vencimiento"
    assert nz.normalizar_columna("Unidades vendidas") == "unidades"
