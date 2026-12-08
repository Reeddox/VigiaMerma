"""Funciones de estandarización de valores (RF-11).

Cada función recibe el texto crudo del archivo y devuelve el valor
estandarizado, o lanza ValorInvalido con un mensaje legible.
Los valores vacíos se tratan aparte (ver `es_vacio`).
"""
from __future__ import annotations

import re
import unicodedata
from datetime import date, datetime

FORMATOS_FECHA = ("%Y-%m-%d", "%d/%m/%Y", "%d-%m-%Y", "%Y/%m/%d", "%d.%m.%Y")

ALIAS_COLUMNAS = {
    "codigo": "sku", "cod_producto": "sku", "codigo_producto": "sku",
    "unidades_vendidas": "unidades", "cantidad_vendida": "unidades",
    "stock_disponible": "stock", "existencia": "stock",
    "vencimiento": "fecha_vencimiento", "fecha_venc": "fecha_vencimiento",
    "dias_retiro": "dias_anticipacion", "anticipacion": "dias_anticipacion",
    "unidad": "unidad_medida", "costo": "costo_unitario",
    "cantidad_merma": "cantidad", "motivo_merma": "motivo",
}

ALIAS_CATEGORIAS = {
    "lacteo": "lacteos",
    "queso": "quesos",
    "pan": "panaderia",
    "frutas_y_verduras": "frutas_verduras",
    "fyv": "frutas_verduras",
    "pescados_y_mariscos": "pescados",
    "comida_preparada": "platos_preparados",
    "carne": "carnes",
    "congelado": "congelados",
}

ALIAS_MOTIVOS = {
    "vencido": "vencimiento", "producto_vencido": "vencimiento", "venc": "vencimiento",
    "retiro": "retiro_calendario", "retiro_por_calendario": "retiro_calendario",
    "deteriorado": "deterioro", "mal_estado": "deterioro",
    "dano": "dano_manipulacion", "danado": "dano_manipulacion", "manipulacion": "dano_manipulacion",
    "roto": "rotura_envase", "rotura": "rotura_envase", "envase_roto": "rotura_envase",
    "cadena_de_frio": "falla_frio", "quiebre_de_frio": "falla_frio", "quiebre_cadena_frio": "falla_frio",
}

_PATRON_SKU = re.compile(r"^[0-9A-Z\-]{3,20}$")


class ValorInvalido(ValueError):
    """El valor no se puede interpretar."""


def es_vacio(valor) -> bool:
    if valor is None:
        return True
    texto = str(valor).strip()
    return texto == "" or texto.lower() in {"nan", "none", "null", "nat"}


def a_codigo(texto: str) -> str:
    """'Frutas y Verduras ' -> 'frutas_y_verduras' (sin tildes, minúsculas)."""
    sin_tildes = unicodedata.normalize("NFKD", str(texto)).encode("ascii", "ignore").decode()
    return re.sub(r"[^a-z0-9]+", "_", sin_tildes.lower()).strip("_")


def normalizar_columna(nombre: str) -> str:
    codigo = a_codigo(nombre)
    return ALIAS_COLUMNAS.get(codigo, codigo)


def normalizar_sku(valor) -> str:
    texto = re.sub(r"\s+", "", str(valor)).upper()
    texto = re.sub(r"^(\d+)\.0+$", r"\1", texto)  # 20010005.0 (Excel) -> 20010005
    if not _PATRON_SKU.match(texto):
        raise ValorInvalido(f"SKU con formato inválido: '{valor}'")
    return texto


_PATRON_LOTE = re.compile(r"^[0-9A-Z._/-]{1,30}$")
LOTE_SIN_STOCK = "SIN-STOCK"


def normalizar_lote(valor) -> str:
    """'  l-2610 ' -> 'L-2610'. Código del lote tal como lo informa la sucursal."""
    texto = re.sub(r"\s+", "", str(valor)).upper()
    texto = re.sub(r"^(\d+)\.0+$", r"\1", texto)
    if not _PATRON_LOTE.match(texto):
        raise ValorInvalido(f"lote con formato inválido: '{valor}'")
    return texto


def lote_por_vencimiento(vencimiento: date | None) -> str:
    """Si el archivo no trae lote, cada fecha de vencimiento distinta se trata como un lote."""
    return f"V{vencimiento:%Y%m%d}" if vencimiento else LOTE_SIN_STOCK


def parsear_fecha(valor) -> date:
    if isinstance(valor, datetime):
        return valor.date()
    if isinstance(valor, date):
        return valor
    texto = str(valor).strip()
    texto = re.split(r"[ T]", texto, maxsplit=1)[0]  # quita la hora de celdas Excel
    for formato in FORMATOS_FECHA:
        try:
            return datetime.strptime(texto, formato).date()
        except ValueError:
            continue
    raise ValorInvalido(f"fecha inválida: '{valor}'")


def parsear_numero(valor) -> float:
    """Acepta '12', '12.5', '12,5' y '1.234,5' (formato chileno)."""
    texto = re.sub(r"\s+", "", str(valor))
    if "," in texto:
        texto = texto.replace(".", "").replace(",", ".")
    try:
        numero = float(texto)
    except ValueError:
        raise ValorInvalido(f"valor no numérico: '{valor}'") from None
    if numero != numero or numero in (float("inf"), float("-inf")):
        raise ValorInvalido(f"valor no numérico: '{valor}'")
    return numero


def parsear_entero(valor) -> int:
    numero = parsear_numero(valor)
    if numero != int(numero):
        raise ValorInvalido(f"se esperaba un número entero: '{valor}'")
    return int(numero)


def normalizar_categoria(valor) -> str:
    codigo = a_codigo(valor)
    return ALIAS_CATEGORIAS.get(codigo, codigo)


def normalizar_motivo(valor) -> str:
    codigo = a_codigo(valor)
    return ALIAS_MOTIVOS.get(codigo, codigo)


def normalizar_ean(valor) -> str:
    """Código de barras como texto: conserva los ceros iniciales ('07802...' sigue igual)."""
    texto = re.sub(r"\s+", "", str(valor))
    texto = re.sub(r"^(\d+)\.0+$", r"\1", texto)  # exportado como número desde Excel
    if not re.fullmatch(r"\d{8,14}", texto):
        raise ValorInvalido(f"EAN con formato inválido: '{valor}'")
    return texto


def _de_lista(valor, permitidos: tuple[str, ...], nombre: str) -> str:
    codigo = a_codigo(valor)
    if codigo not in permitidos:
        raise ValorInvalido(f"{nombre} desconocido: '{valor}' (se espera {' o '.join(permitidos)})")
    return codigo


def normalizar_origen_dias(valor) -> str:
    """De dónde salen los días propios del producto: tabla de retiro o respaldo del área."""
    return _de_lista(valor, ("tabla", "respaldo"), "origen_dias")


def normalizar_origen(valor) -> str:
    """Si el producto es del surtido real de la sucursal o uno simulado."""
    return _de_lista(valor, ("real", "simulado"), "origen")


def normalizar_unidad(valor) -> str:
    codigo = a_codigo(valor)
    if codigo in {"un", "und", "unidad", "unidades", "u"}:
        return "UN"
    if codigo in {"kg", "kilo", "kilos", "kilogramo", "kilogramos"}:
        return "KG"
    raise ValorInvalido(f"unidad de medida desconocida: '{valor}'")
