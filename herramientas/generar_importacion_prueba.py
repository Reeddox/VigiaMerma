"""Plantilla y archivos de prueba para la importación desde el portal (solo datos sintéticos).

    python herramientas\\generar_importacion_prueba.py --cierre 2026-12-16 --prefijo ENS
    python herramientas\\generar_importacion_prueba.py --solo-plantilla --plantilla-api

Genera en datos\\entrada\\importacion_prueba\\ (ignorada por git):
  plantilla_importacion.xlsx      plantilla en blanco: Instrucciones, Productos, Stock y Ventas
  <PREFIJO>_correcto.xlsx         4 productos con 7 días de stock y ventas que terminan en el
                                  cierre; 2 de ellos quedan en riesgo alto
  <PREFIJO>_con_errores.xlsx      filas válidas más una unidad "gr", un stock negativo, una
                                  categoría inexistente y una fecha de vencimiento vacía con stock
  <PREFIJO>_fecha_posterior.xlsx  con una fecha posterior al cierre: se rechaza completo

Con --plantilla-api copia además la plantilla a api\\app\\estaticos\\ (la que entrega
GET /importaciones/plantilla).

Los SKU son <PREFIJO>-001 a <PREFIJO>-006: no chocan con productos reales y se limpian fácil.
Cada archivo se valida con el código real (importar_desde_portal y merma_etl: lectura, revisión
de columnas y fechas, leer_archivo y validar), sin conectarse a la base, y los niveles de riesgo
se comprueban con merma_etl.indice.calcular_indicadores para cualquier anticipación de 0 a 12 días.
"""
from __future__ import annotations

import argparse
import shutil
import sys
import tempfile
from datetime import date, datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

RAIZ = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(RAIZ / "datos"))

import pandas as pd  # noqa: E402
from openpyxl import Workbook  # noqa: E402
from openpyxl.styles import Font, PatternFill  # noqa: E402
from openpyxl.worksheet.datavalidation import DataValidation  # noqa: E402

import importar_desde_portal as imp  # noqa: E402
from merma_etl import indice  # noqa: E402
from merma_etl.extraccion import leer_archivo  # noqa: E402
from merma_etl.normalizacion import normalizar_categoria  # noqa: E402
from merma_etl.validacion import Contexto, validar  # noqa: E402

SALIDA = RAIZ / "datos" / "entrada" / "importacion_prueba"
PLANTILLA_API = RAIZ / "api" / "app" / "estaticos" / "plantilla_importacion.xlsx"

# Áreas de la tienda (nombres de app.categoria, semillas de datos/sql/06_semillas.sql)
CATEGORIAS = ["Lácteos", "Quesos", "Panadería", "Pastelería", "Platos preparados", "Carnes",
              "Pescados y mariscos", "Frutas y verduras", "Congelados"]
CODIGOS = {normalizar_categoria(c) for c in CATEGORIAS}
UNIDADES = ["UN", "KG"]
COLUMNAS = {
    "Productos": ["SKU", "Descripción", "Categoría", "Unidad", "Costo unitario", "Marca"],
    "Stock": ["Fecha", "SKU", "Lote", "Stock", "Fecha vencimiento"],
    "Ventas": ["Fecha", "SKU", "Unidades"],
}
ANCHOS = {"SKU": 14, "Descripción": 38, "Categoría": 22, "Unidad": 9, "Costo unitario": 15, "Marca": 18,
          "Fecha": 13, "Lote": 12, "Stock": 10, "Fecha vencimiento": 18, "Unidades": 11}
UMBRALES = (0.25, 0.50)          # umbrales por defecto (app.umbral_riesgo); iguales en todas las áreas
ANTICIPACIONES = range(0, 13)    # se comprueba el nivel con cualquier anticipación de 0 a 12 días
DIAS = 7                         # días de stock y ventas, que terminan en el cierre (= días de la VPD)

INSTRUCCIONES = [
    "Plantilla de importación de VigiaMerma",
    "",
    "Cómo usarla",
    "1. Complete solo las hojas que necesite (Productos, Stock, Ventas). Puede dejar hojas vacías.",
    "2. No cambie los nombres de las hojas ni los encabezados de la fila 1. Escriba los datos desde la fila 2.",
    "3. Las fechas pueden ser fechas de Excel o texto dd-mm-aaaa. No se aceptan fechas posteriores al último "
    "cierre cargado (el portal lo muestra).",
    "4. Productos: un SKU por fila. Si el SKU ya existe, se actualizan sus datos. Categoría y Unidad se eligen de la lista.",
    "5. Stock: una fila por producto, día y lote. Si el producto tiene stock, la fecha de vencimiento es obligatoria.",
    "6. Ventas: una fila por producto y día.",
    "7. El inventario y las ventas de un día ya cargados no se sobrescriben: esas filas se informan como ya existentes.",
    "8. Las filas con errores se informan con su número de fila y su motivo; el resto se carga.",
    "",
    "Ejemplo (no lo copie en las hojas: se importaría)",
]
EJEMPLO = {
    "Productos": [["SKU", "Descripción", "Categoría", "Unidad", "Costo unitario", "Marca"],
                  ["EJ-001", "Yogur de ejemplo 1 kg", "Lácteos", "UN", 1990, "Marca de ejemplo"]],
    "Stock": [["Fecha", "SKU", "Lote", "Stock", "Fecha vencimiento"],
              ["15-12-2026", "EJ-001", "L-001", 24, "22-12-2026"]],
    "Ventas": [["Fecha", "SKU", "Unidades"], ["15-12-2026", "EJ-001", 6]],
}


# ---------------------------------------------------------------- libros

def _encabezado(hoja, columnas: list[str]) -> None:
    hoja.append(columnas)
    for celda in hoja[1]:
        celda.font = Font(bold=True, color="FFFFFF")
        celda.fill = PatternFill("solid", fgColor="00796B")
    for i, col in enumerate(columnas, start=1):
        hoja.column_dimensions[hoja.cell(1, i).column_letter].width = ANCHOS.get(col, 14)
    hoja.freeze_panes = "A2"


def _libro_base(con_instrucciones: bool = True) -> Workbook:
    libro = Workbook()
    libro.remove(libro.active)
    if con_instrucciones:
        inst = libro.create_sheet("Instrucciones")
        for linea in INSTRUCCIONES:
            inst.append([linea])
        inst["A1"].font = Font(bold=True, size=14)
        inst["A3"].font = Font(bold=True)
        for nombre, filas in EJEMPLO.items():
            inst.append([])
            inst.append([nombre])
            inst.cell(inst.max_row, 1).font = Font(bold=True)
            for fila in filas:
                inst.append(fila)
        inst.column_dimensions["A"].width = 18
        for letra in "BCDEF":
            inst.column_dimensions[letra].width = 22
    for nombre, columnas in COLUMNAS.items():
        _encabezado(libro.create_sheet(nombre), columnas)
    return libro


def plantilla() -> Workbook:
    """Plantilla en blanco, sin filas de datos, con listas desplegables de Categoría y Unidad."""
    libro = _libro_base()
    productos = libro["Productos"]
    lista_cat = DataValidation(type="list", formula1='"' + ",".join(CATEGORIAS) + '"', allow_blank=True,
                               showErrorMessage=True, errorTitle="Categoría", error="Elija una categoría de la lista")
    lista_uni = DataValidation(type="list", formula1='"' + ",".join(UNIDADES) + '"', allow_blank=True,
                               showErrorMessage=True, errorTitle="Unidad", error="Elija UN o KG")
    productos.add_data_validation(lista_cat)
    productos.add_data_validation(lista_uni)
    lista_cat.add("C2:C2000")
    lista_uni.add("D2:D2000")
    for nombre, col in (("Stock", "A"), ("Stock", "E"), ("Ventas", "A")):
        for fila in range(2, 2001):
            libro[nombre][f"{col}{fila}"].number_format = "DD-MM-YYYY"
    return libro


def _productos(prefijo: str, areas_alto: list[str]) -> list[dict]:
    """4 productos: uno de riesgo alto y uno de riesgo bajo en cada una de las dos áreas."""
    a1, a2 = (areas_alto + areas_alto)[:2]
    return [
        {"sku": f"{prefijo}-001", "n": 1, "area": a1, "alto": True},
        {"sku": f"{prefijo}-002", "n": 2, "area": a2, "alto": True},
        {"sku": f"{prefijo}-003", "n": 3, "area": a1, "alto": False},
        {"sku": f"{prefijo}-004", "n": 4, "area": a2, "alto": False},
    ]


def _movimientos(p: dict, cierre: date) -> tuple[list, list, date]:
    """Stock (un lote) y ventas de los 7 días que terminan en el cierre.

    Alto: termina con 100 u., vende 3 u./día y el lote vence 14 días después de la fecha de
    cálculo (cierre + 1). Con anticipación de 0 a 12 días, DHR va de 14 a 2 y UR de 58 a 94:
    IR entre 0,58 y 0,94, siempre ≥ 0,50 (alto).
    Bajo: termina con 20 u., vende 6 u./día y vence 40 días después: UR = 0 (bajo)."""
    fecha_calculo = cierre + timedelta(days=1)
    final, venta, vence = (100, 3, fecha_calculo + timedelta(days=14)) if p["alto"] \
        else (20, 6, fecha_calculo + timedelta(days=40))
    stock, ventas = [], []
    for k in range(DIAS - 1, -1, -1):
        dia = cierre - timedelta(days=k)
        stock.append([dia, p["sku"], f"L-{p['n']:03d}", final + venta * k, vence])
        ventas.append([dia, p["sku"], venta])
    return stock, ventas, vence


def _llenar(libro: Workbook, prefijo: str, productos: list[dict], cierre: date) -> None:
    for p in productos:
        libro["Productos"].append([p["sku"], f"Producto de prueba {prefijo} {p['n']}", p["area"], "UN",
                                   1000 + 250 * p["n"], f"Marca {prefijo}"])
        stock, ventas, _ = _movimientos(p, cierre)
        for fila in stock:
            libro["Stock"].append(fila)
        for fila in ventas:
            libro["Ventas"].append(fila)
    for nombre, cols in (("Stock", "AE"), ("Ventas", "A")):
        for fila in libro[nombre].iter_rows(min_row=2):
            for celda in fila:
                if celda.column_letter in cols:
                    celda.number_format = "DD-MM-YYYY"


def libro_correcto(cierre: date, prefijo: str, areas_alto: list[str]) -> Workbook:
    libro = _libro_base()
    _llenar(libro, prefijo, _productos(prefijo, areas_alto), cierre)
    return libro


def libro_con_errores(cierre: date, prefijo: str, areas_alto: list[str]) -> Workbook:
    """Filas válidas (las del correcto) más cuatro filas con errores, cada una en su hoja."""
    libro = libro_correcto(cierre, prefijo, areas_alto)
    a1 = areas_alto[0]
    libro["Productos"].append([f"{prefijo}-005", f"Producto de prueba {prefijo} 5", a1, "gr", 1500, f"Marca {prefijo}"])
    libro["Productos"].append([f"{prefijo}-006", f"Producto de prueba {prefijo} 6", "Juguetería", "UN", 1500,
                               f"Marca {prefijo}"])
    libro["Stock"].append([cierre, f"{prefijo}-003", "L-NEG", -5, cierre + timedelta(days=30)])
    libro["Stock"].append([cierre, f"{prefijo}-004", "L-SINV", 10, None])
    return libro


def libro_fecha_posterior(cierre: date, prefijo: str, areas_alto: list[str]) -> Workbook:
    libro = libro_correcto(cierre, prefijo, areas_alto)
    libro["Ventas"].append([cierre + timedelta(days=1), f"{prefijo}-001", 3])
    return libro


# ---------------------------------------------------------------- comprobaciones

def niveles_esperados(cierre: date, prefijo: str, areas_alto: list[str]) -> dict[str, set[str]]:
    """Nivel de cada producto con el cálculo real del índice, para cada anticipación de 0 a 12 días."""
    productos = _productos(prefijo, areas_alto)
    fecha_calculo = cierre + timedelta(days=1)
    niveles: dict[str, set[str]] = {p["sku"]: set() for p in productos}
    for antic in ANTICIPACIONES:
        inv, ventas, dias = [], [], []
        for k, p in enumerate(productos):
            stock, vtas, vence = _movimientos(p, cierre)
            inv.append({"producto_key": k, "lote": stock[-1][2], "stock": stock[-1][3], "fecha_vencimiento": vence,
                        "dias_anticipacion": antic, "dias_vpd": DIAS, "umbral_medio": UMBRALES[0],
                        "umbral_alto": UMBRALES[1]})
            ventas += [{"producto_key": k, "fecha": f[0], "unidades": f[2]} for f in vtas]
            dias += [{"producto_key": k, "fecha": f[0]} for f in stock]
        r = indice.calcular_indicadores(pd.DataFrame(inv), pd.DataFrame(ventas), fecha_calculo, pd.DataFrame(dias))
        for k, nivel in zip(r.productos["producto_key"], r.productos["nivel"]):
            niveles[productos[k]["sku"]].add(nivel)
    return niveles


def validar_libro(ruta: Path, cierre: date) -> dict:
    """Pasa el archivo por la preparación del portal y por leer_archivo/validar del ETL, sin base.

    Los SKU existentes son los productos válidos del mismo archivo: en la carga real, Productos
    se carga antes que Stock y Ventas."""
    libro = imp.leer_libro(ruta)
    resultado = {"avisos": list(libro.avisos), "rechazo_total": None, "hojas": {}, "rechazos": []}
    try:
        imp.revisar_estructura(libro)
        resultado["avisos"] += imp.revisar_fechas(libro, cierre)
    except imp.Rechazo as exc:
        resultado["rechazo_total"] = str(exc)
        return resultado
    ctx = Contexto(hoy=cierre + timedelta(days=1), categorias=CODIGOS)
    with tempfile.TemporaryDirectory() as tmp:
        rutas = {r.name.split("_")[0]: r for r in imp.escribir_csv(libro, Path(tmp), "prueba")}
        for tipo in ("productos", "stock", "ventas"):
            if tipo not in rutas:
                continue
            r = validar(leer_archivo(rutas[tipo], tipo), tipo, ctx)
            if tipo == "productos":
                ctx.skus = set(r.validos["sku"])
            resultado["hojas"][tipo] = {"recibidas": r.leidos, "validas": len(r.validos), "rechazadas": len(r.rechazos)}
            resultado["rechazos"] += [(imp.NOMBRE_HOJA[tipo], int(f), m) for f, m in zip(r.rechazos["fila"], r.rechazos["motivo"])]
    return resultado


def generar(cierre: date, prefijo: str, areas_alto: list[str], salida: Path = SALIDA) -> dict[str, Path]:
    salida.mkdir(parents=True, exist_ok=True)
    archivos = {"plantilla": salida / "plantilla_importacion.xlsx"}
    plantilla().save(archivos["plantilla"])
    for nombre, constructor in (("correcto", libro_correcto), ("con_errores", libro_con_errores),
                                ("fecha_posterior", libro_fecha_posterior)):
        archivos[nombre] = salida / f"{prefijo}_{nombre}.xlsx"
        constructor(cierre, prefijo, areas_alto).save(archivos[nombre])
    return archivos


def _areas(texto: str) -> list[str]:
    nombres = [a.strip() for a in texto.split(",") if a.strip()]
    por_codigo = {normalizar_categoria(c): c for c in CATEGORIAS}
    areas = []
    for a in nombres:
        codigo = normalizar_categoria(a)
        if codigo not in por_codigo:
            raise SystemExit(f"Área desconocida: {a}. Use una de: {', '.join(CATEGORIAS)}")
        areas.append(por_codigo[codigo])
    if not areas:
        raise SystemExit("Indique al menos un área en --areas-alto")
    return areas


def main(argv: list[str] | None = None) -> int:
    ayer = datetime.now(ZoneInfo("America/Santiago")).date() - timedelta(days=1)
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--cierre", type=date.fromisoformat, default=ayer,
                   help="último cierre cargado en la base (AAAA-MM-DD); por defecto, ayer")
    p.add_argument("--prefijo", default="ENS", help="prefijo de los SKU y de los archivos (DEMO, ENS, …)")
    p.add_argument("--areas-alto", default="Lácteos,Pescados y mariscos",
                   help="áreas de los productos de riesgo alto, separadas por coma")
    p.add_argument("--salida", type=Path, default=SALIDA)
    p.add_argument("--solo-plantilla", action="store_true", help="genera solo la plantilla")
    p.add_argument("--plantilla-api", action="store_true", help="copia la plantilla a api/app/estaticos/")
    args = p.parse_args(argv)
    prefijo = args.prefijo.strip().upper()
    if not prefijo.isalnum() or len(prefijo) > 10:
        raise SystemExit("--prefijo debe ser alfanumérico, de hasta 10 caracteres")

    if args.solo_plantilla:
        args.salida.mkdir(parents=True, exist_ok=True)
        destino = args.salida / "plantilla_importacion.xlsx"
        plantilla().save(destino)
        archivos = {"plantilla": destino}
    else:
        areas = _areas(args.areas_alto)
        archivos = generar(args.cierre, prefijo, areas, args.salida)
        niveles = niveles_esperados(args.cierre, prefijo, areas)
        print(f"Cierre {args.cierre:%d-%m-%Y} · fecha de cálculo {args.cierre + timedelta(days=1):%d-%m-%Y}")
        print("Niveles con el cálculo real del índice (anticipación de 0 a 12 días, umbrales 0,25/0,50):")
        for sku, conjunto in niveles.items():
            print(f"  {sku}: {', '.join(sorted(conjunto))}")
        esperados = {f"{prefijo}-001": {"alto"}, f"{prefijo}-002": {"alto"},
                     f"{prefijo}-003": {"bajo"}, f"{prefijo}-004": {"bajo"}}
        if niveles != esperados:
            raise SystemExit("Los niveles no son los esperados: revise los movimientos generados")
        for nombre in ("correcto", "con_errores", "fecha_posterior"):
            r = validar_libro(archivos[nombre], args.cierre)
            print(f"\n{archivos[nombre].name}")
            if r["rechazo_total"]:
                print(f"  Rechazado completo: {r['rechazo_total']}")
            for tipo, c in r["hojas"].items():
                print(f"  {imp.NOMBRE_HOJA[tipo]}: {c['recibidas']} recibidas, {c['validas']} válidas, "
                      f"{c['rechazadas']} rechazadas")
            for hoja, fila, motivo in r["rechazos"]:
                print(f"  - {hoja}, fila {fila}: {motivo}")
            for aviso in r["avisos"]:
                print(f"  Aviso: {aviso}")
    if args.plantilla_api:
        PLANTILLA_API.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(archivos["plantilla"], PLANTILLA_API)
        print(f"\nPlantilla copiada a {PLANTILLA_API.relative_to(RAIZ)}")
    print(f"\nArchivos en {args.salida}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
