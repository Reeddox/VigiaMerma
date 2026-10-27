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
    Los días sin registro de ventas cuentan como 0.
  * Si DHR < 0 (ya pasó la fecha de retiro) se usa DHR = 0 en UR, de modo que
    todo el stock queda en riesgo e IR = 1. Así IR siempre está entre 0 y 1.
  * Si VPD = 0, DC no está definido (None) y todo el stock queda en riesgo.
  * Si stock = 0, UR = 0 e IR = 0.
"""
from __future__ import annotations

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


# ---------- Cálculo para todos los productos ----------

COLUMNAS_INVENTARIO = ["producto_key", "stock", "fecha_vencimiento", "dias_anticipacion",
                       "dias_vpd", "umbral_medio", "umbral_alto"]


def calcular_indicadores(inventario: pd.DataFrame, ventas: pd.DataFrame, fecha_calculo: date) -> pd.DataFrame:
    """Calcula los indicadores de cada producto.

    inventario: una fila por producto con COLUMNAS_INVENTARIO (stock del último cierre).
    ventas: columnas producto_key, fecha, unidades (puede traer días de más; se filtra por n).
    """
    faltan = set(COLUMNAS_INVENTARIO) - set(inventario.columns)
    if faltan:
        raise ValueError(f"faltan columnas en inventario: {sorted(faltan)}")

    inv = inventario.copy()
    inv["stock"] = inv["stock"].astype(float)
    inv["dias_vpd"] = inv["dias_vpd"].astype(int)

    # Unidades vendidas dentro de la ventana de cada producto: [fecha_calculo − n, fecha_calculo − 1]
    vendidas = pd.Series(0.0, index=inv["producto_key"])
    if not ventas.empty:
        v = ventas.merge(inv[["producto_key", "dias_vpd"]], on="producto_key", how="inner")
        dias_atras = v["fecha"].map(lambda f: (fecha_calculo - f).days)
        en_ventana = (dias_atras >= 1) & (dias_atras <= v["dias_vpd"])
        suma = v[en_ventana].groupby("producto_key")["unidades"].sum().astype(float)
        vendidas = vendidas.add(suma, fill_value=0.0).reindex(inv["producto_key"])

    filas = []
    for (_, p), total in zip(inv.iterrows(), vendidas.values):
        vpd = venta_promedio_diaria(float(total), int(p["dias_vpd"]))
        stock = float(p["stock"])
        venc = p["fecha_vencimiento"]
        tiene_venc = venc is not None and not pd.isna(venc)
        if stock <= 0 or not tiene_venc:
            dhr = dias_hasta_retiro(venc, int(p["dias_anticipacion"]), fecha_calculo) if tiene_venc else None
            ur, ir = 0.0, 0.0
        else:
            dhr = dias_hasta_retiro(venc, int(p["dias_anticipacion"]), fecha_calculo)
            ur = unidades_en_riesgo(stock, vpd, dhr)
            ir = indice_riesgo(ur, stock)
        dc = dias_cobertura(stock, vpd)
        filas.append({
            "producto_key": int(p["producto_key"]),
            "stock": stock,
            "fecha_vencimiento": venc if tiene_venc else None,
            "dias_anticipacion": int(p["dias_anticipacion"]),
            "dias_vpd": int(p["dias_vpd"]),
            "vpd": round(vpd, 3),
            "dias_hasta_vencimiento": (venc - fecha_calculo).days if tiene_venc else None,
            "dhr": dhr,
            "dc": None if dc is None else round(dc, 2),
            "ur": round(ur, 3),
            "ir": round(ir, 4),
            "nivel": clasificar(ir, float(p["umbral_medio"]), float(p["umbral_alto"])),
            "umbral_medio": float(p["umbral_medio"]),
            "umbral_alto": float(p["umbral_alto"]),
        })
    resultado = pd.DataFrame(filas)
    if resultado.empty:
        return resultado
    return resultado.sort_values(["ir", "dhr"], ascending=[False, True], na_position="last").reset_index(drop=True)
