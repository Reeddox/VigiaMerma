"""Validación y estandarización de cada tipo de archivo (RF-10, RF-11).

`validar(df, tipo, contexto)` recibe el DataFrame crudo (todo texto, con la
columna `_fila` = número de fila en el archivo) y devuelve los registros
válidos ya tipados y los rechazados con su motivo. Es una función pura:
no toca la base de datos, por eso se prueba sin PostgreSQL.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from datetime import date, timedelta

import pandas as pd

from . import normalizacion as nz

# campo -> (tipo de conversión, obligatorio)
ESPECIFICACION: dict[str, dict] = {
    "calendario_retiro": {
        "campos": {"categoria": ("categoria", True), "dias_anticipacion": ("entero", True)},
        "clave": ["categoria"],
    },
    "productos": {
        "campos": {
            "sku": ("sku", True), "descripcion": ("texto", True), "categoria": ("categoria", True),
            "marca": ("texto", False), "unidad_medida": ("unidad", False), "costo_unitario": ("numero", False),
            # Opcionales (base mixta): calendario propio del producto y su procedencia
            "ean": ("ean", False), "dias_anticipacion": ("entero", False), "tipo_retiro": ("texto", False),
            "origen_dias": ("origen_dias", False), "origen": ("origen", False),
        },
        "clave": ["sku"],
    },
    "stock": {
        "campos": {"fecha": ("fecha", True), "sku": ("sku", True), "lote": ("lote", False),
                   "stock": ("numero", True), "fecha_vencimiento": ("fecha", False)},
        # Grano: producto × día × lote. Si el archivo no trae lote, se usa la fecha de vencimiento.
        "clave": ["fecha", "sku", "lote"],
    },
    "ventas": {
        "campos": {"fecha": ("fecha", True), "sku": ("sku", True), "unidades": ("numero", True)},
        "clave": ["fecha", "sku"],
    },
    "merma": {
        "campos": {"folio": ("folio", True), "fecha": ("fecha", True), "sku": ("sku", True),
                   "cantidad": ("numero", True), "motivo": ("motivo", False)},
        "clave": ["folio"],
    },
}

TIPOS = tuple(ESPECIFICACION)

_CONVERSORES = {
    "sku": nz.normalizar_sku,
    "fecha": nz.parsear_fecha,
    "numero": nz.parsear_numero,
    "entero": nz.parsear_entero,
    "categoria": nz.normalizar_categoria,
    "motivo": nz.normalizar_motivo,
    "unidad": nz.normalizar_unidad,
    "texto": lambda v: " ".join(str(v).split()),
    "folio": lambda v: "".join(str(v).split()).upper(),
    "lote": nz.normalizar_lote,
    "ean": nz.normalizar_ean,
    "origen_dias": nz.normalizar_origen_dias,
    "origen": nz.normalizar_origen,
}


@dataclass
class Contexto:
    """Datos de referencia necesarios para validar."""
    hoy: date
    skus: set[str] = field(default_factory=set)
    categorias: set[str] = field(default_factory=set)
    motivos: set[str] = field(default_factory=set)


@dataclass
class ResultadoValidacion:
    validos: pd.DataFrame
    rechazos: pd.DataFrame  # columnas: fila, motivo, datos

    @property
    def leidos(self) -> int:
        return len(self.validos) + len(self.rechazos)


def columnas_obligatorias(tipo: str) -> list[str]:
    return [c for c, (_, obligatorio) in ESPECIFICACION[tipo]["campos"].items() if obligatorio]


def validar(crudo: pd.DataFrame, tipo: str, ctx: Contexto) -> ResultadoValidacion:
    spec = ESPECIFICACION[tipo]
    campos = spec["campos"]
    df = crudo.copy()
    for col in campos:  # columnas opcionales ausentes en el archivo
        if col not in df.columns:
            df[col] = ""

    errores: dict[int, list[str]] = {i: [] for i in df.index}
    tipado = pd.DataFrame(index=df.index)
    tipado["_fila"] = df["_fila"]

    # 1) Nulos y conversión de tipos
    for col, (conversion, obligatorio) in campos.items():
        valores = []
        for i, crudo_val in df[col].items():
            if nz.es_vacio(crudo_val):
                if obligatorio:
                    errores[i].append(f"{col} vacío")
                valores.append(None)
                continue
            try:
                valores.append(_CONVERSORES[conversion](crudo_val))
            except nz.ValorInvalido as exc:
                errores[i].append(f"{col}: {exc}")
                valores.append(None)
        tipado[col] = pd.Series(valores, index=df.index, dtype=object)

    # 2) Reglas de negocio por tipo
    _REGLAS[tipo](tipado, errores, ctx)

    # 3) Separar inválidos
    con_error = pd.Series({i: bool(e) for i, e in errores.items()}, dtype=bool)
    rechazos = [
        _rechazo(df, i, "; ".join(errores[i])) for i in df.index[con_error.reindex(df.index).values]
    ]
    limpios = tipado[~con_error.reindex(df.index).values]

    # 4) Duplicados (sobre valores ya estandarizados)
    columnas = list(campos)
    exactos = limpios.duplicated(subset=columnas, keep="first")
    if exactos.any():
        primera_fila = limpios[~exactos].set_index(columnas, drop=False)["_fila"]
        for i in limpios.index[exactos]:
            llave = tuple(limpios.loc[i, columnas])
            original = primera_fila.get(llave)
            if isinstance(original, pd.Series):
                original = original.iloc[0]
            rechazos.append(_rechazo(df, i, f"registro duplicado (repite la fila {original})"))
        limpios = limpios[~exactos]

    conflicto = limpios.duplicated(subset=spec["clave"], keep=False)
    if conflicto.any():
        for _, grupo in limpios[conflicto].groupby(spec["clave"], sort=False):
            filas = ", ".join(str(f) for f in grupo["_fila"])
            for i in grupo.index:
                rechazos.append(_rechazo(df, i, f"clave duplicada con valores distintos (filas {filas})"))
        limpios = limpios[~conflicto]

    rechazos_df = pd.DataFrame(rechazos, columns=["fila", "motivo", "datos"])
    rechazos_df = rechazos_df.sort_values("fila", kind="stable").reset_index(drop=True)
    return ResultadoValidacion(validos=limpios.reset_index(drop=True), rechazos=rechazos_df)


def _rechazo(df: pd.DataFrame, i, motivo: str) -> dict:
    fila = int(df.at[i, "_fila"])
    datos = {k: ("" if nz.es_vacio(v) else str(v)) for k, v in df.loc[i].items() if k != "_fila"}
    return {"fila": fila, "motivo": motivo, "datos": datos}


def _marcar(tipado: pd.DataFrame, errores: dict, condicion, mensaje) -> None:
    for i, fila in tipado.iterrows():
        try:
            if condicion(fila):
                errores[i].append(mensaje(fila) if callable(mensaje) else mensaje)
        except TypeError:  # algún valor quedó en None por un error anterior
            continue


def _regla_fecha_no_futura(t, e, ctx):
    _marcar(t, e, lambda f: f["fecha"] is not None and f["fecha"] > ctx.hoy,
            lambda f: f"fecha futura: {f['fecha'].isoformat()}")


def _regla_sku_existe(t, e, ctx):
    _marcar(t, e, lambda f: f["sku"] is not None and f["sku"] not in ctx.skus,
            lambda f: f"SKU no existe en el maestro de productos: {f['sku']}")


def _no_negativo(campo):
    def regla(t, e, ctx):
        _marcar(t, e, lambda f: f[campo] is not None and f[campo] < 0, f"{campo} negativo")
    return regla


def _reglas_calendario(t, e, ctx):
    _marcar(t, e, lambda f: f["dias_anticipacion"] is not None and not 0 <= f["dias_anticipacion"] <= 60,
            "dias_anticipacion fuera de rango (0 a 60)")
    _marcar(t, e, lambda f: f["categoria"] == "", "categoria vacía")


def _reglas_productos(t, e, ctx):
    _marcar(t, e, lambda f: f["categoria"] is not None and f["categoria"] not in ctx.categorias,
            lambda f: f"categoría desconocida: {f['categoria']}")
    _no_negativo("costo_unitario")(t, e, ctx)
    # Días propios del producto (RF-20): si no vienen, se usan los de su área
    _marcar(t, e, lambda f: f["dias_anticipacion"] is not None and not 0 <= f["dias_anticipacion"] <= 60,
            "dias_anticipacion fuera de rango (0 a 60)")
    _marcar(t, e, lambda f: f["origen_dias"] is not None and f["dias_anticipacion"] is None and not e[f.name],
            "origen_dias informado sin dias_anticipacion")
    t["unidad_medida"] = t["unidad_medida"].map(lambda u: u or "UN")


def _reglas_stock(t, e, ctx):
    _regla_fecha_no_futura(t, e, ctx)
    _regla_sku_existe(t, e, ctx)
    _no_negativo("stock")(t, e, ctx)
    _marcar(t, e, lambda f: f["stock"] is not None and f["stock"] > 0 and f["fecha_vencimiento"] is None
            and not e[f.name], "fecha_vencimiento vacía con stock mayor a 0")
    _marcar(t, e, lambda f: f["fecha_vencimiento"] is not None and f["fecha"] is not None and not (
        f["fecha"] - timedelta(days=365) <= f["fecha_vencimiento"] <= f["fecha"] + timedelta(days=730)),
        "fecha_vencimiento fuera de rango")
    # Lote ausente: se identifica por su fecha de vencimiento (o SIN-STOCK si no hay stock)
    t["lote"] = [lote if lote else nz.lote_por_vencimiento(venc)
                 for lote, venc in zip(t["lote"], t["fecha_vencimiento"])]


def _reglas_ventas(t, e, ctx):
    _regla_fecha_no_futura(t, e, ctx)
    _regla_sku_existe(t, e, ctx)
    _no_negativo("unidades")(t, e, ctx)


def _reglas_merma(t, e, ctx):
    _regla_fecha_no_futura(t, e, ctx)
    _regla_sku_existe(t, e, ctx)
    _marcar(t, e, lambda f: f["cantidad"] is not None and f["cantidad"] <= 0, "cantidad debe ser mayor a 0")
    t["motivo"] = t["motivo"].map(lambda m: m or "otro")
    _marcar(t, e, lambda f: f["motivo"] not in ctx.motivos, lambda f: f"motivo desconocido: {f['motivo']}")


_REGLAS = {
    "calendario_retiro": _reglas_calendario,
    "productos": _reglas_productos,
    "stock": _reglas_stock,
    "ventas": _reglas_ventas,
    "merma": _reglas_merma,
}
