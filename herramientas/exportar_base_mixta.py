"""Exporta la base mixta a Excel (con datos reales, fuera del repositorio) y su diccionario a Markdown.

Uso (desde la raíz del repo, con el Python de datos\\.venv):

    datos\\.venv\\Scripts\\python.exe herramientas\\exportar_base_mixta.py ^
        --salida C:\\Users\\elpav\\Documents\\VigiaMerma_datos_reales\\entrega\\base_mixta_definitiva.xlsx ^
        --md docs\\evidencias\\datos\\diccionario_base_mixta.md

- La base es la de DATABASE_URL en datos\\.env (Supabase) o la de --url. Se lee en modo de solo lectura.
- El Excel tiene SKU y descripciones reales de la sucursal: el script se niega a escribirlo dentro
  del repositorio. El Markdown solo tiene el diccionario y la procedencia (sin datos), y se genera
  desde las mismas definiciones, así que siempre coinciden.
"""
from __future__ import annotations

import argparse
import sys
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

import pandas as pd
import psycopg

RAIZ = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(RAIZ / "datos"))
from merma_etl import config  # noqa: E402
from merma_etl import operacion as op  # noqa: E402

CONTROLES = ("20999999", "20999998")

# ----------------------------------------------------------------- consultas (una por hoja de datos)

SQL = {
    "Productos": """
        SELECT p.sku, p.ean, p.descripcion, p.marca, p.categoria_codigo AS area, p.categoria AS area_nombre,
               p.unidad_medida, s.ut AS unidad_por_caja, p.costo_unitario, p.dias_anticipacion,
               p.dias_anticipacion_area, p.tipo_retiro,
               CASE WHEN p.sku = ANY(%(controles)s) THEN 'control' ELSE p.origen_dias END AS origen_dias,
               CASE WHEN p.sku = ANY(%(controles)s) THEN 'control' ELSE p.origen END AS origen
        FROM dw.v_producto p LEFT JOIN simulacion.producto s USING (sku)
        ORDER BY p.categoria_codigo, p.sku""",
    "Calendario por área": """
        SELECT c.codigo AS area, c.nombre AS area_nombre, c.dias_anticipacion, c.dias_vpd,
               u.umbral_medio, u.umbral_alto,
               count(p.sku) AS productos,
               count(p.sku) FILTER (WHERE p.dias_anticipacion_producto IS NULL) AS productos_con_dias_del_area
        FROM app.categoria c
        LEFT JOIN app.umbral_riesgo u USING (categoria_id)
        LEFT JOIN dw.v_producto p ON p.categoria_codigo = c.codigo
        GROUP BY c.categoria_id, c.codigo, c.nombre, c.dias_anticipacion, c.dias_vpd, u.umbral_medio, u.umbral_alto
        ORDER BY c.categoria_id""",
    "Movimientos diarios": """
        SELECT fecha, sku, categoria_codigo AS area, unidades_vendidas, stock, lotes, vencimiento_proximo,
               merma_cantidad, merma_costo
        FROM dw.v_producto_dia
        ORDER BY sku, fecha""",
    "Riesgo último día": """
        SELECT r.fecha_calculo, r.sku, r.descripcion, r.categoria_codigo AS area, r.stock, r.lotes,
               r.fecha_vencimiento, r.dias_hasta_vencimiento, r.dias_anticipacion, r.dhr, r.vpd, r.dias_vpd,
               r.dc, r.ur, r.ir, r.nivel, r.estado_calculo, r.dias_historial
        FROM dw.v_riesgo r
        WHERE r.fecha_calculo = (SELECT max(fecha_calculo) FROM dw.v_riesgo)
        ORDER BY r.ir DESC, r.sku""",
}

# ----------------------------------------------------------------- diccionario: (columna, descripción, tipo, unidad)

DICCIONARIO: dict[str, list[tuple[str, str, str, str]]] = {
    "Productos": [
        ("sku", "Código del producto en la sucursal (los simulados empiezan con 9007 o 9009; los de control son 20999999 y 20999998)", "texto", "—"),
        ("ean", "Código de barras EAN del catálogo (vacío en simulados y controles)", "texto", "—"),
        ("descripcion", "Descripción del producto", "texto", "—"),
        ("marca", "Marca", "texto", "—"),
        ("area", "Código del área (categoría) de VigiaMerma", "texto", "—"),
        ("area_nombre", "Nombre del área", "texto", "—"),
        ("unidad_medida", "Unidad en que se cuentan stock, ventas y merma", "texto", "UN"),
        ("unidad_por_caja", "Unidad de transporte (UT): unidades por caja; la reposición simulada se hace en cajas completas. Vacío en los controles", "entero", "unidades"),
        ("costo_unitario", "Costo unitario usado para valorizar la merma (simulado)", "entero", "pesos chilenos"),
        ("dias_anticipacion", "Días antes del vencimiento en que el producto se retira de la sala (los que usa el cálculo)", "entero", "días"),
        ("dias_anticipacion_area", "Días de anticipación del área, que se usan si el producto no tiene días propios", "entero", "días"),
        ("tipo_retiro", "Fila de la tabla de retiro que corresponde al producto", "texto", "—"),
        ("origen_dias", "De dónde salen los días: tabla (fila de la tabla de retiro), respaldo (fila de respaldo del área en la tabla), area (calendario del área) o control", "texto", "—"),
        ("origen", "real (catálogo de la sucursal), simulado (relleno de pescados y congelados) o control (casos de prueba del informe)", "texto", "—"),
    ],
    "Calendario por área": [
        ("area", "Código del área", "texto", "—"),
        ("area_nombre", "Nombre del área", "texto", "—"),
        ("dias_anticipacion", "Días de anticipación del área (respaldo para productos sin días propios)", "entero", "días"),
        ("dias_vpd", "Período n de la venta promedio diaria (VPD)", "entero", "días"),
        ("umbral_medio", "IR desde el cual el producto queda en riesgo medio", "decimal", "0 a 1"),
        ("umbral_alto", "IR desde el cual el producto queda en riesgo alto", "decimal", "0 a 1"),
        ("productos", "Productos del área en la base mixta", "entero", "productos"),
        ("productos_con_dias_del_area", "Productos del área que usan los días del área (sin días propios)", "entero", "productos"),
    ],
    "Movimientos diarios": [
        ("fecha", "Día del movimiento (cierre del día)", "fecha", "—"),
        ("sku", "Código del producto (ver hoja Productos)", "texto", "—"),
        ("area", "Código del área", "texto", "—"),
        ("unidades_vendidas", "Unidades vendidas en el día (simulado)", "decimal", "unidades"),
        ("stock", "Stock al cierre del día, sumando todos los lotes (simulado)", "decimal", "unidades"),
        ("lotes", "Cantidad de lotes con stock al cierre", "entero", "lotes"),
        ("vencimiento_proximo", "Vencimiento del lote que vence primero", "fecha", "—"),
        ("merma_cantidad", "Unidades mermadas en el día: retiro por calendario, retiros de alertas atendidas y deterioro (simulado)", "decimal", "unidades"),
        ("merma_costo", "Costo de la merma del día (unidades × costo unitario)", "decimal", "pesos chilenos"),
    ],
    "Riesgo último día": [
        ("fecha_calculo", "Fecha del último cálculo del índice (usa el cierre del día anterior)", "fecha", "—"),
        ("sku", "Código del producto", "texto", "—"),
        ("descripcion", "Descripción del producto", "texto", "—"),
        ("area", "Código del área", "texto", "—"),
        ("stock", "Stock total del cierre usado en el cálculo", "decimal", "unidades"),
        ("lotes", "Lotes con stock", "entero", "lotes"),
        ("fecha_vencimiento", "Vencimiento del lote que vence primero", "fecha", "—"),
        ("dias_hasta_vencimiento", "Días desde la fecha de cálculo hasta ese vencimiento", "entero", "días"),
        ("dias_anticipacion", "Días de anticipación usados", "entero", "días"),
        ("dhr", "DHR: días hasta el retiro (vencimiento − anticipación − fecha de cálculo)", "entero", "días"),
        ("vpd", "VPD: venta promedio diaria de los últimos n días con inventario", "decimal", "unidades por día"),
        ("dias_vpd", "Días realmente usados en la VPD", "entero", "días"),
        ("dc", "DC: días de cobertura (stock / VPD); vacío si la VPD es 0", "decimal", "días"),
        ("ur", "UR: unidades en riesgo, calculadas por lote con salida FEFO", "decimal", "unidades"),
        ("ir", "IR: índice de riesgo = UR / stock", "decimal", "0 a 1"),
        ("nivel", "Nivel de riesgo según los umbrales del área: bajo, medio o alto", "texto", "—"),
        ("estado_calculo", "completo (n días de historial) o parcial (menos días)", "texto", "—"),
        ("dias_historial", "Días con inventario usados en la ventana de la VPD", "entero", "días"),
    ],
}

# ----------------------------------------------------------------- procedencia


def procedencia(param: dict) -> list[tuple[str, str, str, str]]:
    """(elemento, origen, fuente, detalle). `param` viene del esquema simulacion (lo que realmente se usó)."""
    p = param["parametros"]
    opciones = p.get("opciones", {})
    dias_area = ", ".join(f"{a} {d}" for a, d in opciones.get("dias_area", {}).items())
    return [
        ("Productos reales (SKU, EAN, descripción, área)", "Real",
         "Catálogo de productos frescos de la sucursal (archivo Frescos)",
         "200 productos seleccionados: todos los utilizables de carnes, panadería y platos preparados, y el resto "
         "repartido entre lácteos, quesos, pastelería y frutas y verduras en proporción a sus productos utilizables, "
         "priorizando por unidades vendidas"),
        ("Unidades vendidas del catálogo", "Real (solo como peso)", "Catálogo Frescos",
         "No se usan como ventas diarias: solo reparten la demanda simulada del área entre sus productos"),
        ("Unidad por caja (UT)", "Real", "Catálogo Frescos", "La reposición simulada se hace en cajas completas de UT unidades"),
        ("Días de anticipación y tipo de retiro por producto", "Real", "Tabla de retiro de la sucursal, revisada por el equipo",
         "origen_dias = tabla o respaldo; las dudas se resolvieron con la tienda y los supuestos no confirmados quedan anotados en la selección"),
        ("Calendario por área", "Real (propuesta del equipo)", "Hoja «Propuesta 9 áreas» de la tabla de retiro revisada",
         f"Se usan cuando el producto no tiene días propios: {dias_area}"),
        ("Productos de pescados y congelados", "Simulado", "Generador de la base mixta",
         f"El catálogo de la sucursal no trae estas áreas: {opciones.get('minimo_por_area', 15)} productos simulados por área (SKU 9007… y 9009…)"),
        ("Productos de control 20999999 y 20999998", "Simulado (casos del informe)", "Generador de la base mixta",
         "Se renuevan cada día para que cada cálculo dé UR 45 e IR 0,375, y el caso FEFO con UR 10"),
        ("Ventas diarias", "Simulado", "Generador de la base mixta",
         "Demanda diaria de Poisson; 30 % más alta el fin de semana; venta FEFO (primero el lote que vence antes)"),
        ("Stock, lotes y vencimientos", "Simulado", "Generador de la base mixta",
         "Cada recepción es un lote nuevo; vence a los días de vida útil desde la recepción"),
        ("Vida útil", "Simulado", "Generador de la base mixta",
         "Se sortea en el rango del área, pero siempre deja entre la recepción y el retiro los días para vender una caja con "
         "la demanda media, más uno (al menos 3)"),
        ("Costos unitarios", "Simulado", "Generador de la base mixta", "Se sortean dentro del rango de costos del área"),
        ("Reposición", "Simulado", "Generador de la base mixta",
         "Cuando el stock baja del punto de reorden llega un pedido, redondeado hacia arriba a cajas completas"),
        ("Merma", "Simulado", "Generador de la base mixta",
         "Retiro por calendario de los lotes que llegan a su fecha de retiro; mermas esporádicas por deterioro (6 % de los días, "
         "1 a 3 unidades); y, en el modo diario, los retiros registrados al atender alertas"),
        ("Período histórico", "Simulado", "Generador de la base mixta",
         f"{param['fecha_desde']:%d-%m-%Y} a {param['fecha_hasta']:%d-%m-%Y}, semilla {param['semilla']}: la misma selección y "
         "la misma semilla generan siempre los mismos datos"),
        ("Modo diario (desde el 01-12-2026)", "Simulado", "Carga diaria programada (ponerse-al-dia)",
         "Genera cada día siguiente al último cierre con la semilla del día, partiendo del stock por lote de la base, y aplica las "
         "alertas atendidas ese día: un retiro baja el stock y queda como merma; una rebaja vende esas unidades además de la demanda; "
         "reubicación y sin acción no cambian nada"),
        ("Índice de riesgo (VPD, DHR, DC, UR, IR, nivel)", "Calculado", "ETL de VigiaMerma",
         "Se calcula con las mismas fórmulas que se usarán con datos reales"),
    ]


# ----------------------------------------------------------------- salida

def _dentro_del_repo(ruta: Path) -> bool:
    try:
        ruta.resolve().relative_to(RAIZ)
        return True
    except ValueError:
        return False


def markdown(param: dict) -> str:
    l = ["# Base mixta: diccionario de datos y procedencia", "",
         "Diccionario y procedencia del archivo `base_mixta_definitiva.xlsx`, exportado desde la base de VigiaMerma con "
         "`herramientas/exportar_base_mixta.py`. **El Excel no está en el repositorio**: tiene SKU y descripciones reales de la "
         "sucursal y se entrega por separado. Este documento no contiene datos.", "",
         "## Hojas del Excel", "",
         "| Hoja | Contenido |", "|---|---|",
         "| Productos | Una fila por producto (200 reales, 30 simulados y 2 de control) |",
         "| Calendario por área | Días de anticipación, período de la VPD y umbrales de cada área |",
         "| Movimientos diarios | Una fila por producto y día: ventas, stock al cierre, lotes y merma |",
         "| Riesgo último día | Índice de riesgo de cada producto en el último cálculo |",
         "| Diccionario | Esta descripción de columnas |",
         "| Procedencia | Qué es real y qué es simulado (tabla de abajo) |", ""]
    for hoja, cols in DICCIONARIO.items():
        l += [f"## Hoja «{hoja}»", "", "| Columna | Descripción | Tipo | Unidad |", "|---|---|---|---|"]
        l += [f"| `{c}` | {d} | {t} | {u} |" for c, d, t, u in cols]
        l.append("")
    l += ["## Procedencia", "", "| Elemento | Origen | Fuente | Detalle |", "|---|---|---|---|"]
    l += [f"| {e} | {o} | {f} | {d} |" for e, o, f, d in procedencia(param)]
    l += ["", "Las reglas de simulación están en `datos/merma_etl/generador_mixto.py` y en la sección 5 de `datos/README.md`."]
    return "\n".join(l) + "\n"


def main(argv: list[str] | None = None) -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("--url", help="base de datos (por defecto, DATABASE_URL de datos\\.env)")
    a.add_argument("--salida", type=Path, help="archivo Excel, fuera del repositorio")
    a.add_argument("--md", type=Path, help="archivo Markdown con el diccionario y la procedencia (sin datos)")
    args = a.parse_args(argv)
    if args.salida and _dentro_del_repo(args.salida):
        print("Detenido: el Excel tiene datos reales y no puede quedar dentro del repositorio.")
        return 2
    url = args.url or config.url_base_datos()
    print(f"Base: {op.describir_url(url)} (solo lectura)")

    with psycopg.connect(url) as conn:
        conn.read_only = True
        fila = conn.execute("SELECT semilla, fecha_desde, fecha_hasta, parametros FROM simulacion.parametro").fetchone()
        param = dict(zip(("semilla", "fecha_desde", "fecha_hasta", "parametros"), fila))
        hojas = {}
        if args.salida:
            for hoja, sql in SQL.items():
                cur = conn.execute(sql, {"controles": list(CONTROLES)} if "%(" in sql else None)
                hojas[hoja] = pd.DataFrame(cur.fetchall(), columns=[d.name for d in cur.description])
                print(f"  {hoja}: {len(hojas[hoja])} filas")

    if args.salida:
        for hoja, df in hojas.items():
            esperadas = [c for c, *_ in DICCIONARIO[hoja]]
            assert list(df.columns) == esperadas, f"{hoja}: el diccionario no coincide con las columnas"
        ahora = datetime.now(ZoneInfo("America/Santiago"))
        diccionario = pd.DataFrame([(h, c, d, t, u) for h, cols in DICCIONARIO.items() for c, d, t, u in cols],
                                   columns=["hoja", "columna", "descripcion", "tipo", "unidad"])
        proc = pd.DataFrame(procedencia(param), columns=["elemento", "origen", "fuente", "detalle"])
        proc.loc[len(proc)] = ["Exportación", "—", op.describir_url(url).split(":")[0],
                               f"Exportado el {ahora:%d-%m-%Y %H:%M} (hora de Chile); último cálculo del índice: "
                               f"{hojas['Riesgo último día']['fecha_calculo'].max():%d-%m-%Y}"]
        args.salida.parent.mkdir(parents=True, exist_ok=True)
        with pd.ExcelWriter(args.salida, engine="openpyxl") as w:
            for hoja, df in {**hojas, "Diccionario": diccionario, "Procedencia": proc}.items():
                df.to_excel(w, sheet_name=hoja, index=False)
                ws = w.sheets[hoja]
                ws.freeze_panes = "A2"
                ws.auto_filter.ref = ws.dimensions
                for k, col in enumerate(df.columns, start=1):
                    largo = max([len(str(col))] + [len(str(v)) for v in df[col].head(500)])
                    ws.column_dimensions[ws.cell(1, k).column_letter].width = min(max(10, largo + 2), 70)
                    if col in ("sku", "ean"):
                        for celda in ws.iter_cols(min_col=k, max_col=k, min_row=2):
                            for c in celda:
                                c.number_format = "@"
        print(f"Excel en {args.salida}")
    if args.md:
        args.md.parent.mkdir(parents=True, exist_ok=True)
        args.md.write_text(markdown(param), encoding="utf-8")
        print(f"Diccionario en {args.md}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
