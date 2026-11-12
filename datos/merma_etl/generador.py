"""Generador de datos de prueba con la estructura esperada de los archivos de la sucursal.

Simula, día a día y por lotes (FEFO), las ventas, reposiciones, retiros por
calendario y mermas de un surtido de perecibles. Escribe:

  calendario_retiro.xlsx     categoría y días de anticipación
  productos.xlsx             maestro de productos
  stock_AAAAMMDD.csv         stock al cierre y vencimiento más próximo
  ventas_AAAAMMDD.csv        unidades vendidas por producto (solo > 0)
  merma_AAAAMMDD.csv         registros de merma con folio y motivo
  errores_inyectados.json    manifiesto de los errores puestos a propósito

Los CSV usan ';' como separador y coma decimal, como un Excel en español.
Todo es determinista para una misma semilla.

Incluye un producto de control (SKU 20999999) que reproduce el ejemplo del
informe en la fecha de cálculo (día siguiente a fecha_fin):
stock 120, VPD 15, DHR 5 → UR 45, IR 0,375.
"""
from __future__ import annotations

import json
from dataclasses import dataclass
from datetime import date, timedelta
from pathlib import Path

import numpy as np
import pandas as pd

# Calendario de retiro de prueba (días antes del vencimiento). Coincide con sql/06_semillas.sql
CALENDARIO = {
    "Lácteos": 3, "Quesos": 5, "Panadería": 0, "Pastelería": 1, "Platos preparados": 1,
    "Carnes": 2, "Pescados y mariscos": 1, "Frutas y verduras": 1, "Congelados": 15,
}


@dataclass(frozen=True)
class ProductoPrueba:
    sku: str
    descripcion: str
    categoria: str
    marca: str
    unidad: str        # UN o KG
    costo: float
    vida_util: int     # días desde la recepción hasta el vencimiento
    demanda: float     # venta media diaria
    sobrepedido: float  # >1 tiende a sobrestock (más riesgo)


PRODUCTOS = [
    ProductoPrueba("20010001", "Leche entera 1 L", "Lácteos", "Valle Sur", "UN", 890, 20, 22, 1.0),
    ProductoPrueba("20010002", "Leche descremada 1 L", "Lácteos", "Valle Sur", "UN", 920, 20, 12, 1.2),
    ProductoPrueba("20010003", "Yogur batido frutilla 125 g", "Lácteos", "Lácteos del Norte", "UN", 290, 25, 30, 1.0),
    ProductoPrueba("20010004", "Yogur griego natural 150 g", "Lácteos", "Lácteos del Norte", "UN", 520, 22, 8, 1.8),
    ProductoPrueba("20010005", "Leche cultivada vainilla 1 L", "Lácteos", "Valle Sur", "UN", 1150, 18, 6, 1.6),
    ProductoPrueba("20010006", "Mantequilla con sal 250 g", "Lácteos", "Campo Verde", "UN", 1790, 60, 7, 1.0),
    ProductoPrueba("20020001", "Queso gauda laminado 250 g", "Quesos", "Campo Verde", "UN", 2190, 35, 10, 1.1),
    ProductoPrueba("20020002", "Queso fresco 500 g", "Quesos", "Lácteos del Norte", "UN", 2890, 15, 5, 1.7),
    ProductoPrueba("20020003", "Quesillo 400 g", "Quesos", "Campo Verde", "UN", 2490, 12, 6, 1.4),
    ProductoPrueba("20020004", "Queso mantecoso trozo", "Quesos", "Campo Verde", "KG", 8990, 30, 3.5, 1.0),
    ProductoPrueba("20030001", "Marraqueta", "Panadería", "Panadería propia", "KG", 1690, 2, 28, 1.05),
    ProductoPrueba("20030002", "Hallulla", "Panadería", "Panadería propia", "KG", 1690, 2, 18, 1.1),
    ProductoPrueba("20030003", "Pan de molde blanco 750 g", "Panadería", "Horno Andino", "UN", 1990, 10, 9, 1.3),
    ProductoPrueba("20030004", "Pan integral 600 g", "Panadería", "Horno Andino", "UN", 2290, 9, 4, 1.8),
    ProductoPrueba("20040001", "Torta tres leches 12 porciones", "Pastelería", "Pastelería propia", "UN", 8990, 4, 1.5, 2.0),
    ProductoPrueba("20040002", "Kuchen de manzana", "Pastelería", "Pastelería propia", "UN", 5490, 4, 2, 1.5),
    ProductoPrueba("20040003", "Pie de limón", "Pastelería", "Pastelería propia", "UN", 6490, 3, 1.5, 1.6),
    ProductoPrueba("20050001", "Ensalada César 300 g", "Platos preparados", "Cocina propia", "UN", 2990, 3, 6, 1.4),
    ProductoPrueba("20050002", "Lasaña boloñesa 400 g", "Platos preparados", "Cocina propia", "UN", 3490, 4, 5, 1.2),
    ProductoPrueba("20050003", "Pollo asado entero", "Platos preparados", "Cocina propia", "UN", 5990, 3, 8, 1.1),
    ProductoPrueba("20060001", "Carne molida 4% grasa", "Carnes", "Frigorífico Sur", "KG", 7990, 5, 12, 1.1),
    ProductoPrueba("20060002", "Pechuga de pollo deshuesada", "Carnes", "Avícola Central", "KG", 6490, 6, 15, 1.0),
    ProductoPrueba("20060003", "Chuleta de cerdo centro", "Carnes", "Frigorífico Sur", "KG", 5990, 6, 7, 1.5),
    ProductoPrueba("20060004", "Lomo vetado", "Carnes", "Frigorífico Sur", "KG", 15990, 7, 3, 1.8),
    ProductoPrueba("20070001", "Salmón filete", "Pescados y mariscos", "Mar Austral", "KG", 12990, 4, 4, 1.3),
    ProductoPrueba("20070002", "Reineta filete", "Pescados y mariscos", "Mar Austral", "KG", 9990, 3, 2, 1.7),
    ProductoPrueba("20080001", "Plátano", "Frutas y verduras", "Granel", "KG", 990, 7, 35, 1.0),
    ProductoPrueba("20080002", "Tomate", "Frutas y verduras", "Granel", "KG", 1290, 6, 25, 1.1),
    ProductoPrueba("20080003", "Palta hass", "Frutas y verduras", "Granel", "KG", 3990, 5, 10, 1.4),
    ProductoPrueba("20080004", "Lechuga costina", "Frutas y verduras", "Granel", "UN", 790, 4, 14, 1.3),
    ProductoPrueba("20080005", "Frutilla 500 g", "Frutas y verduras", "Granel", "UN", 2490, 3, 6, 1.9),
    ProductoPrueba("20090001", "Helado vainilla 1 L", "Congelados", "Frío Polar", "UN", 2990, 120, 5, 1.0),
    ProductoPrueba("20090002", "Hamburguesas de vacuno x4", "Congelados", "Frío Polar", "UN", 3290, 90, 6, 1.2),
    ProductoPrueba("20090003", "Papas prefritas 1 kg", "Congelados", "Frío Polar", "UN", 2590, 150, 7, 1.0),
]

CONTROL = ProductoPrueba("20999999", "Yogur control (caso de prueba)", "Lácteos", "Control", "UN", 300, 30, 15, 1.0)
CONTROL_STOCK, CONTROL_VPD, CONTROL_DHR = 120, 15, 5

# Segundo control: dos lotes con distinto vencimiento (reparto FEFO).
#   lote LC-A: 30 u. con DHR 1  → se venden 20 (VPD 20 × 1 día) → UR 10
#   lote LC-B: 60 u. con DHR 4  → demanda hasta su retiro 80 − 20 ya asignadas = 60 → UR 0
#   producto: stock 90, UR 10, IR 0,1111 (bajo). Sin separar lotes daría UR 70 e IR 0,78 (alto).
CONTROL_FEFO = ProductoPrueba("20999998", "Yogur control FEFO (caso de prueba)", "Lácteos", "Control", "UN",
                              300, 30, 20, 1.0)
CONTROL_FEFO_VPD = 20
CONTROL_FEFO_LOTES = [("LC-A", 30, 1), ("LC-B", 60, 4)]   # (lote, stock, DHR en la fecha de cálculo)
CONTROLES = {CONTROL.sku, CONTROL_FEFO.sku}

MOTIVOS_DETERIORO = ["deterioro", "dano_manipulacion", "rotura_envase", "falla_frio"]


def _num(valor: float, unidad: str) -> str:
    """Formato de exportación: entero para UN, un decimal con coma para KG."""
    if unidad == "UN":
        return str(int(round(valor)))
    return f"{valor:.1f}".replace(".", ",")


def _simular(rng: np.random.Generator, p: ProductoPrueba, dias: list[date]):
    antic = CALENDARIO[p.categoria]
    lotes: list[list] = []  # [cantidad, vencimiento, código de lote]
    stock_filas, venta_filas, merma_filas = [], [], []
    redondeo = 0 if p.unidad == "UN" else 1

    def recibir(dia, factor):
        dias_cobertura = min(max(p.vida_util - antic - 1, 1), 10)
        cantidad = round(p.demanda * dias_cobertura * 0.65 * factor, redondeo)
        cantidad = max(cantidad, 1)
        lotes.append([cantidad, dia + timedelta(days=p.vida_util), f"L{dia:%y%m%d}"])

    recibir(dias[0] - timedelta(days=1), 1.0)
    for dia in dias:
        # Retiro por calendario (o vencimiento si la categoría no tiene anticipación)
        for lote in [l for l in lotes if l[1] - timedelta(days=antic) <= dia]:
            if lote[0] > 0:
                merma_filas.append((dia, lote[0], "retiro_calendario" if antic else "vencimiento"))
            lotes.remove(lote)
        # Mermas por deterioro esporádicas
        if lotes and rng.random() < 0.06:
            cant = min(round(float(rng.uniform(1, 3)), redondeo), lotes[0][0])
            if cant > 0:
                lotes[0][0] = round(lotes[0][0] - cant, redondeo)
                merma_filas.append((dia, cant, str(rng.choice(MOTIVOS_DETERIORO))))
        # Ventas (FEFO), más altas el fin de semana
        media = p.demanda * (1.3 if dia.weekday() >= 5 else 1.0)
        demanda = float(rng.poisson(media)) if p.unidad == "UN" else round(max(rng.normal(media, media * .25), 0), 1)
        vendido = 0.0
        for lote in sorted(lotes, key=lambda l: l[1]):
            tomar = min(lote[0], demanda - vendido)
            lote[0] = round(lote[0] - tomar, redondeo)
            vendido = round(vendido + tomar, redondeo)
            if vendido >= demanda:
                break
        lotes[:] = [l for l in lotes if l[0] > 0]
        if vendido > 0:
            venta_filas.append((dia, vendido))
        # Reposición cuando el stock baja del punto de reorden
        stock = sum(l[0] for l in lotes)
        if stock < p.demanda * min(2.0, max(p.vida_util - antic - 1, 1) * 0.6):
            recibir(dia, p.sobrepedido * float(rng.uniform(0.8, 1.3)))
            stock = sum(l[0] for l in lotes)
        stock_filas.append((dia, [(l[2], round(l[0], redondeo), l[1]) for l in sorted(lotes, key=lambda l: l[1])]))
    return stock_filas, venta_filas, merma_filas


def generar(carpeta: Path, fecha_fin: date, dias: int = 60, semilla: int = 42,
            con_errores: bool = True, formato: str = "csv", con_lotes: bool = True) -> dict:
    """Genera los archivos y devuelve el manifiesto de errores inyectados.

    con_lotes=False imita una exportación sin detalle de lotes: una fila por producto
    con el stock total y el vencimiento más próximo, sin la columna lote."""
    carpeta = Path(carpeta)
    carpeta.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(semilla)
    fechas = [fecha_fin - timedelta(days=d) for d in range(dias - 1, -1, -1)]
    fecha_calculo = fecha_fin + timedelta(days=1)

    stock = {f: [] for f in fechas}
    ventas = {f: [] for f in fechas}
    merma = {f: [] for f in fechas}
    for p in PRODUCTOS:
        s, v, m = _simular(rng, p, fechas)
        for dia, lotes_dia in s:
            if not lotes_dia:
                stock[dia].append({"fecha": dia.isoformat(), "sku": p.sku, "lote": "", "stock": "0",
                                   "fecha_vencimiento": ""})
            elif con_lotes:
                for lote, cant, venc in lotes_dia:
                    stock[dia].append({"fecha": dia.isoformat(), "sku": p.sku, "lote": lote,
                                       "stock": _num(cant, p.unidad), "fecha_vencimiento": venc.isoformat()})
            else:
                total = round(sum(c for _, c, _ in lotes_dia), 1)
                stock[dia].append({"fecha": dia.isoformat(), "sku": p.sku, "stock": _num(total, p.unidad),
                                   "fecha_vencimiento": lotes_dia[0][2].isoformat()})
        for dia, cant in v:
            ventas[dia].append({"fecha": dia.isoformat(), "sku": p.sku, "unidades": _num(cant, p.unidad)})
        for dia, cant, motivo in m:
            merma[dia].append({"fecha": dia.isoformat(), "sku": p.sku, "cantidad": _num(cant, p.unidad),
                               "motivo": motivo})

    # Productos de control: valores exactos en la fecha de cálculo
    antic = CALENDARIO[CONTROL.categoria]
    venc_control = fecha_calculo + timedelta(days=CONTROL_DHR + antic)
    for dia in fechas:
        stock[dia].append({"fecha": dia.isoformat(), "sku": CONTROL.sku, "lote": "LC-001",
                           "stock": str(CONTROL_STOCK), "fecha_vencimiento": venc_control.isoformat()})
        ventas[dia].append({"fecha": dia.isoformat(), "sku": CONTROL.sku, "unidades": str(CONTROL_VPD)})
        if con_lotes:
            for lote, cant, dhr in CONTROL_FEFO_LOTES:
                stock[dia].append({"fecha": dia.isoformat(), "sku": CONTROL_FEFO.sku, "lote": lote,
                                   "stock": str(cant),
                                   "fecha_vencimiento": (fecha_calculo + timedelta(days=dhr + antic)).isoformat()})
        else:
            stock[dia].append({"fecha": dia.isoformat(), "sku": CONTROL_FEFO.sku,
                               "stock": str(sum(c for _, c, _ in CONTROL_FEFO_LOTES)),
                               "fecha_vencimiento": (fecha_calculo + timedelta(
                                   days=min(d for _, _, d in CONTROL_FEFO_LOTES) + antic)).isoformat()})
        ventas[dia].append({"fecha": dia.isoformat(), "sku": CONTROL_FEFO.sku, "unidades": str(CONTROL_FEFO_VPD)})

    tablas: dict[str, pd.DataFrame] = {}
    for dia in fechas:
        sufijo = dia.strftime("%Y%m%d")
        columnas_stock = ["fecha", "sku", "lote", "stock", "fecha_vencimiento"] if con_lotes else \
            ["fecha", "sku", "stock", "fecha_vencimiento"]
        tablas[f"stock_{sufijo}"] = pd.DataFrame(stock[dia], columns=columnas_stock)
        tablas[f"ventas_{sufijo}"] = pd.DataFrame(ventas[dia], columns=["fecha", "sku", "unidades"])
        filas_merma = [{"folio": f"M{sufijo}-{i + 1:03d}", **r} for i, r in enumerate(merma[dia])]
        tablas[f"merma_{sufijo}"] = pd.DataFrame(filas_merma, columns=["folio", "fecha", "sku", "cantidad", "motivo"])

    todos = [*PRODUCTOS, CONTROL, CONTROL_FEFO]
    tablas["productos"] = pd.DataFrame([{
        "sku": p.sku, "descripcion": p.descripcion, "categoria": p.categoria, "marca": p.marca,
        "unidad_medida": p.unidad, "costo_unitario": str(int(p.costo))} for p in todos])
    tablas["calendario_retiro"] = pd.DataFrame(
        [{"categoria": c, "dias_anticipacion": str(d)} for c, d in CALENDARIO.items()])

    errores = _inyectar_errores(rng, tablas, fechas, fecha_fin, con_lotes) if con_errores else []

    for nombre, df in tablas.items():
        es_referencia = nombre in ("productos", "calendario_retiro")
        if es_referencia or formato == "xlsx":
            df.to_excel(carpeta / f"{nombre}.xlsx", index=False)
        else:
            df.to_csv(carpeta / f"{nombre}.csv", sep=";", index=False, encoding="utf-8-sig")

    manifiesto = {
        "semilla": semilla,
        "fecha_inicio": fechas[0].isoformat(),
        "fecha_fin": fecha_fin.isoformat(),
        "fecha_calculo": fecha_calculo.isoformat(),
        "productos": len(todos),
        "producto_control": {"sku": CONTROL.sku, "stock": CONTROL_STOCK, "vpd": CONTROL_VPD, "dhr": CONTROL_DHR,
                             "ur_esperado": 45, "ir_esperado": 0.375, "dc_esperado": 8.0},
        "producto_control_fefo": {"sku": CONTROL_FEFO.sku, "vpd": CONTROL_FEFO_VPD,
                                  "lotes": [{"lote": l, "stock": c, "dhr": d} for l, c, d in CONTROL_FEFO_LOTES],
                                  "ur_esperado": 10, "ir_esperado": 0.1111, "nivel_esperado": "bajo",
                                  "ur_sin_lotes": 70, "ir_sin_lotes": 0.7778},
        "con_lotes": con_lotes,
        "rechazos_esperados": sum(e["rechazos"] for e in errores),
        "errores": errores,
    }
    (carpeta / "errores_inyectados.json").write_text(json.dumps(manifiesto, ensure_ascii=False, indent=2),
                                                     encoding="utf-8")
    return manifiesto


def _inyectar_errores(rng, tablas: dict[str, pd.DataFrame], fechas: list[date], fecha_fin: date,
                      con_lotes: bool = True) -> list[dict]:
    """Modifica o agrega filas con errores conocidos. Nunca toca el producto de control
    ni el último día (para que el cálculo del índice use un cierre completo)."""
    usadas: set[tuple[str, int]] = set()
    errores: list[dict] = []
    dias_validos = [d.strftime("%Y%m%d") for d in fechas[:-1]]

    def elegir(prefijo: str, condicion=lambda fila: True) -> tuple[str, int]:
        while True:
            nombre = f"{prefijo}_{rng.choice(dias_validos)}"
            df = tablas[nombre]
            candidatos = [i for i in df.index if df.at[i, "sku"] not in CONTROLES and (nombre, i) not in usadas
                          and condicion(df.loc[i])]
            if candidatos:
                i = int(rng.choice(candidatos))
                usadas.add((nombre, i))
                return nombre, i

    def anotar(nombre, i, campo, descripcion, efecto, rechazos):
        ext = ".xlsx" if nombre in ("productos", "calendario_retiro") else ".csv"
        errores.append({"archivo": nombre + ext, "fila": int(i) + 2, "campo": campo,
                        "error": descripcion, "efecto": efecto, "rechazos": rechazos})

    def mutar(prefijo, campo, valor, descripcion, efecto="rechazo", rechazos=1, condicion=lambda fila: True):
        nombre, i = elegir(prefijo, condicion)
        tablas[nombre].at[i, campo] = valor(tablas[nombre].at[i, campo]) if callable(valor) else valor
        anotar(nombre, i, campo, descripcion, efecto, rechazos)

    def agregar(nombre, fila: dict, campo, descripcion, rechazos=1):
        df = tablas[nombre]
        tablas[nombre] = pd.concat([df, pd.DataFrame([fila])], ignore_index=True)
        usadas.add((nombre, len(tablas[nombre]) - 1))  # la fila agregada no se vuelve a modificar
        anotar(nombre, len(tablas[nombre]) - 1, campo, descripcion, "rechazo", rechazos)

    def copiar(prefijo, cambios: dict, campo, descripcion, rechazos):
        nombre, i = elegir(prefijo)
        fila = {**tablas[nombre].loc[i].to_dict(), **cambios}
        agregar(nombre, fila, campo, descripcion, rechazos)

    # --- Errores que deben rechazarse ---
    mutar("stock", "sku", "", "SKU vacío")
    mutar("stock", "stock", "-5", "stock negativo")
    mutar("stock", "fecha", "31/09/2026", "fecha inexistente (31 de septiembre)")
    mutar("stock", "stock", "doce", "stock no numérico")
    copiar("stock", {}, "*", "fila duplicada exacta", 1)
    copiar("ventas", {"unidades": "999"}, "unidades",
           "misma fecha y SKU con otro valor (se rechazan ambas filas)", 2)
    mutar("ventas", "fecha", (fecha_fin + timedelta(days=30)).isoformat(), "fecha futura")
    mutar("ventas", "unidades", "", "unidades vacías")
    dia_v = str(rng.choice(dias_validos))
    agregar(f"ventas_{dia_v}", {"fecha": f"{dia_v[:4]}-{dia_v[4:6]}-{dia_v[6:]}", "sku": "29999999", "unidades": "4"},
            "sku", "SKU inexistente en el maestro")
    _asegurar_merma(tablas, dias_validos)
    mutar("merma", "motivo", "extraviado", "motivo de merma desconocido")
    mutar("merma", "cantidad", "0", "cantidad cero")
    copiar("merma", {}, "*", "folio duplicado (fila repetida)", 1)
    agregar("productos", {"sku": "20008888", "descripcion": "Audífonos bluetooth", "categoria": "Electrónica",
                          "marca": "X", "unidad_medida": "UN", "costo_unitario": "9990"},
            "categoria", "categoría inexistente")
    agregar("productos", tablas["productos"].iloc[3].to_dict(), "*", "producto duplicado")
    agregar("productos", {"sku": "", "descripcion": "Producto sin código", "categoria": "Lácteos",
                          "marca": "", "unidad_medida": "UN", "costo_unitario": "100"}, "sku", "SKU vacío")
    agregar("calendario_retiro", {"categoria": "Flores", "dias_anticipacion": "tres"},
            "dias_anticipacion", "días de anticipación no numérico")

    # --- Errores que se corrigen al estandarizar (no deben rechazarse) ---
    mutar("stock", "sku", lambda v: f"  {v} ", "SKU con espacios", "estandarizado", 0)
    mutar("stock", "fecha", lambda v: date.fromisoformat(v).strftime("%d/%m/%Y"),
          "fecha en formato dd/mm/aaaa", "estandarizado", 0)
    mutar("ventas", "sku", lambda v: f"{v}.0", "SKU con '.0' (exportado como número)", "estandarizado", 0)
    if con_lotes:
        mutar("stock", "lote", lambda v: f" {v.lower()} ", "lote en minúsculas y con espacios", "estandarizado", 0,
              condicion=lambda fila: fila["lote"] != "")
    mutar("merma", "motivo", "VENCIDO", "motivo con sinónimo y mayúsculas", "estandarizado", 0)
    df = tablas["productos"]
    df.at[0, "categoria"] = " LÁCTEOS "
    anotar("productos", 0, "categoria", "categoría en mayúsculas y con espacios", "estandarizado", 0)
    df = tablas["calendario_retiro"]
    i = int(df.index[df["categoria"] == "Frutas y verduras"][0])
    df.at[i, "categoria"] = "FRUTAS Y VERDURAS"
    anotar("calendario_retiro", i, "categoria", "categoría en mayúsculas", "estandarizado", 0)
    return errores


def _asegurar_merma(tablas, dias_validos):
    """Garantiza que haya filas de merma donde inyectar errores."""
    total = sum(len(tablas[f"merma_{d}"]) for d in dias_validos)
    if total < 6:
        raise RuntimeError("la simulación generó muy pocas mermas; aumente --dias")
