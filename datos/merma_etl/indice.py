"""Índice de riesgo de merma (RF-20 a RF-26).

    VPD = ventas de los últimos n días / n
    DHR = fecha de vencimiento − días de anticipación de la categoría − fecha actual
    DC  = stock / VPD
    UR  = máx(0; stock − VPD × DHR)
    IR  = UR / stock

Convenciones (documentadas en el README):
  * La "fecha actual" (fecha de cálculo) es el día en que se usa el listado.
    En la operación diaria es el día siguiente al cierre del último stock cargado.
  * La ventana de la VPD son los n días cerrados anteriores a la fecha de cálculo.
    Solo cuentan los días en que el producto tiene registro de inventario (está en
    sala); en ellos, un día sin registro de ventas cuenta como 0.
  * Estado del cálculo (RF-21): completo si hay inventario los n días; parcial si hay
    menos (la VPD usa los días disponibles); sin_historial si no hay ninguno: entonces
    VPD, DC, UR, IR y nivel quedan vacíos y el producto no genera alerta.
  * Si DHR < 0 (ya pasó la fecha de retiro) se usa DHR = 0 en UR, de modo que
    todo el stock queda en riesgo e IR = 1. Así IR siempre está entre 0 y 1.
  * Si VPD = 0, DC no está definido (None) y todo el stock queda en riesgo.
  * Si stock = 0, UR = 0 e IR = 0.

Cálculo por lote (salida FEFO: primero vence, primero sale)
  Un producto puede tener varios lotes con distinto vencimiento. Los lotes se
  ordenan por vencimiento y la demanda se asigna primero al que vence antes:

    demanda hasta el retiro del lote i  = VPD × máx(DHR_i; 0)
    vendible_i = mín(stock_i; máx(0; demanda_i − vendido en lotes anteriores))
    UR_i       = stock_i − vendible_i

  Del producto: UR = Σ UR_i, IR = UR / stock total, DHR = el del lote que vence
  primero. Con un solo lote, el resultado es idéntico a la fórmula del informe.
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import date, timedelta

import pandas as pd

NIVELES = ("bajo", "medio", "alto")


# ---------- Fórmulas escalares (una por indicador) ----------

def venta_promedio_diaria(unidades_vendidas: float, n_dias: int) -> float:
    if n_dias <= 0:
        raise ValueError("n_dias debe ser mayor a 0")
    return unidades_vendidas / n_dias


def dias_hasta_retiro(fecha_vencimiento: date, dias_anticipacion: int, fecha_actual: date) -> int:
    return (fecha_vencimiento - timedelta(days=dias_anticipacion) - fecha_actual).days


def dias_cobertura(stock: float, vpd: float) -> float | None:
    return None if vpd == 0 else stock / vpd


def unidades_en_riesgo(stock: float, vpd: float, dhr: int) -> float:
    return max(0.0, stock - vpd * max(dhr, 0))


def indice_riesgo(ur: float, stock: float) -> float:
    if stock <= 0:
        return 0.0
    return min(1.0, ur / stock)


def clasificar(ir: float, umbral_medio: float, umbral_alto: float) -> str:
    if not 0 < umbral_medio < umbral_alto <= 1:
        raise ValueError("se requiere 0 < umbral_medio < umbral_alto <= 1")
    if ir >= umbral_alto:
        return "alto"
    if ir >= umbral_medio:
        return "medio"
    return "bajo"


# ---------- Reparto FEFO entre lotes ----------

def repartir_fefo(lotes: list[tuple[float, int]], vpd: float) -> list[tuple[float, float]]:
    """Recibe [(stock, DHR)] ordenados por vencimiento y devuelve [(vendible, UR)] por lote."""
    vendido = 0.0
    resultado = []
    for stock, dhr in lotes:
        demanda_hasta_retiro = vpd * max(dhr, 0)
        vendible = min(stock, max(0.0, demanda_hasta_retiro - vendido))
        vendido += vendible
        resultado.append((vendible, stock - vendible))
    return resultado


# ---------- Cálculo para todos los productos ----------

COLUMNAS_INVENTARIO = ["producto_key", "lote", "stock", "fecha_vencimiento", "dias_anticipacion",
                       "dias_vpd", "umbral_medio", "umbral_alto"]


@dataclass
class ResultadoRiesgo:
    productos: pd.DataFrame   # una fila por producto (listado priorizado)
    lotes: pd.DataFrame       # una fila por lote con stock (unidades a retirar de cada lote)


def _vacio(valor) -> bool:
    return valor is None or (not isinstance(valor, str) and pd.isna(valor))


def calcular_indicadores(inventario: pd.DataFrame, ventas: pd.DataFrame, fecha_calculo: date,
                         dias_inventario: pd.DataFrame | None = None) -> ResultadoRiesgo:
    """Calcula los indicadores de cada producto y de cada uno de sus lotes.

    inventario: una fila por lote del último cierre (COLUMNAS_INVENTARIO; 'lote' es opcional).
    ventas: columnas producto_key, fecha, unidades (puede traer días de más; se filtra por n).
    dias_inventario: columnas producto_key, fecha: días en que cada producto tiene registro
        de inventario (puede traer días de más). Si no se entrega, se supone que todos los
        productos tienen inventario los n días de su ventana (cálculo completo).
    """
    inv = inventario.copy()
    if "lote" not in inv.columns:
        inv["lote"] = "L1"
    faltan = set(COLUMNAS_INVENTARIO) - set(inv.columns)
    if faltan:
        raise ValueError(f"faltan columnas en inventario: {sorted(faltan)}")
    inv["stock"] = inv["stock"].astype(float)
    inv["dias_vpd"] = inv["dias_vpd"].astype(int)

    # Unidades vendidas dentro de la ventana de cada producto: [fecha_calculo − n, fecha_calculo − 1]
    params = inv.groupby("producto_key", sort=False).first()

    def en_ventana(df: pd.DataFrame) -> pd.DataFrame:
        df = df.merge(params[["dias_vpd"]], left_on="producto_key", right_index=True,
                      how="inner").reset_index(drop=True)
        dias_atras = df["fecha"].map(lambda f: (fecha_calculo - f).days)
        return df[(dias_atras >= 1) & (dias_atras <= df["dias_vpd"])]

    # Días de historial: días de la ventana con registro de inventario
    if dias_inventario is None:
        historial = params["dias_vpd"].astype(int)
        dias_validos = None
    else:
        dias_validos = en_ventana(dias_inventario[["producto_key", "fecha"]].drop_duplicates())
        historial = dias_validos.groupby("producto_key").size().reindex(params.index, fill_value=0).astype(int)

    vendidas = pd.Series(0.0, index=params.index)
    if not ventas.empty:
        v = en_ventana(ventas)
        if dias_validos is not None:  # solo las ventas de días con inventario
            v = v.merge(dias_validos[["producto_key", "fecha"]], on=["producto_key", "fecha"], how="inner")
        suma = v.groupby("producto_key")["unidades"].sum().astype(float)
        vendidas = vendidas.add(suma, fill_value=0.0).reindex(params.index)

    filas_producto, filas_lote = [], []
    for producto_key, grupo in inv.groupby("producto_key", sort=False):
        p = params.loc[producto_key]
        antic = int(p["dias_anticipacion"])
        n = int(p["dias_vpd"])
        dias_hist = min(int(historial.loc[producto_key]), n)
        estado = "completo" if dias_hist >= n else "parcial" if dias_hist > 0 else "sin_historial"

        con_stock = grupo[(grupo["stock"] > 0) & grupo["fecha_vencimiento"].map(lambda f: not _vacio(f))]
        con_stock = con_stock.sort_values(["fecha_vencimiento", "lote"])
        dhrs = [dias_hasta_retiro(f, antic, fecha_calculo) for f in con_stock["fecha_vencimiento"]]
        stock = float(con_stock["stock"].sum())
        venc = con_stock["fecha_vencimiento"].iloc[0] if len(con_stock) else None
        fila = {
            "producto_key": int(producto_key), "stock": stock, "lotes": len(con_stock),
            "fecha_vencimiento": venc, "dias_anticipacion": antic, "dias_vpd": n,
            "dias_hasta_vencimiento": (venc - fecha_calculo).days if venc is not None else None,
            "dhr": dhrs[0] if dhrs else None,
            "umbral_medio": float(p["umbral_medio"]), "umbral_alto": float(p["umbral_alto"]),
            "estado_calculo": estado, "dias_historial": dias_hist,
        }
        if estado == "sin_historial":
            # Sin días con inventario no hay VPD: no se estima el riesgo ni se reparte por lote
            filas_producto.append({**fila, "vpd": None, "dc": None, "ur": None, "ir": None, "nivel": None})
            continue

        vpd = venta_promedio_diaria(float(vendidas.loc[producto_key]), dias_hist)
        reparto = repartir_fefo(list(zip(con_stock["stock"], dhrs)), vpd)

        ur = 0.0
        for (_, lote), dhr, (vendible, _ur) in zip(con_stock.iterrows(), dhrs, reparto):
            ur_lote = round(lote["stock"] - round(vendible, 3), 3)
            ur += ur_lote
            filas_lote.append({
                "producto_key": int(producto_key), "lote": lote["lote"], "stock": lote["stock"],
                "fecha_vencimiento": lote["fecha_vencimiento"], "dhr": dhr,
                "unidades_vendibles": round(vendible, 3), "ur": ur_lote,
            })

        ur = round(ur, 3)  # suma de los lotes: el total del producto cuadra con su detalle
        ir = round(indice_riesgo(ur, stock), 4)
        dc = dias_cobertura(stock, vpd)
        filas_producto.append({
            **fila,
            "vpd": round(vpd, 3),
            "dc": None if dc is None else round(dc, 2),
            "ur": ur,
            "ir": ir,
            # se clasifica con el IR redondeado que se guarda: nivel e IR quedan siempre coherentes
            "nivel": clasificar(ir, float(p["umbral_medio"]), float(p["umbral_alto"])),
        })

    productos = pd.DataFrame(filas_producto)
    if not productos.empty:
        productos = productos.sort_values(["ir", "dhr"], ascending=[False, True], na_position="last")
        productos = productos.reset_index(drop=True)
    lotes = pd.DataFrame(filas_lote, columns=["producto_key", "lote", "stock", "fecha_vencimiento", "dhr",
                                              "unidades_vendibles", "ur"])
    return ResultadoRiesgo(productos=productos, lotes=lotes)
