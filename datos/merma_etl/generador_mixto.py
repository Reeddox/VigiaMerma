"""Base mixta: productos y calendario de retiro reales, movimientos simulados.

Modo mixto (generar_mixta)
  Lee la selección de productos revisada (formato del paso 6a, solo seleccionado = si),
  completa pescados y congelados con productos simulados hasta MINIMO_POR_AREA, agrega
  los dos productos de control del informe y simula, día a día y por lotes (FEFO), las
  ventas, reposiciones y mermas del período histórico. Escribe en la carpeta de salida:

    calendario_retiro.xlsx      días de anticipación de cada área (respaldo)
    productos.xlsx              maestro con ean, días propios, tipo de retiro y origen
    stock_/ventas_/merma_AAAAMMDD.csv
    simulacion_productos.csv    parámetros simulados de cada producto (los usa el modo diario)
    parametros_generacion.json  semilla, período, archivo de selección y opciones

Modo diario (generar_dia)
  Genera los archivos del día siguiente al último cierre cargado en la base, partiendo
  del stock por lote de ese cierre, y aplica las acciones de las alertas atendidas ese
  día (según atendida_en en hora de Chile): un retiro baja el stock del lote (o del que
  vence primero) y queda como merma retiro_calendario; una rebaja vende esas unidades
  además de la demanda normal; reubicación o sin acción no cambian nada.

Supuestos de simulación (los datos de movimientos NO son reales):
  * La demanda diaria de un área es la venta media de sus productos simulados del modo
    de prueba por la cantidad de productos del área, y se reparte entre los SKU en
    proporción a sus UNIDADES totales del archivo de la sucursal.
  * El costo unitario se sortea dentro del rango de costos simulados de su área.
  * La vida útil se sortea dentro del rango de su área, pero siempre deja entre la
    recepción y el retiro los días que toma vender una caja con la demanda media, más
    uno (y al menos 3): así supera a los días de anticipación y una caja alcanza a
    venderse si la demanda se cumple.
  * La reposición se hace en cajas completas de UT unidades (se puede desactivar).
Todo es determinista para una misma semilla y un mismo archivo de selección.
"""
from __future__ import annotations

import hashlib
import json
import math
from dataclasses import asdict, dataclass
from datetime import date, timedelta
from pathlib import Path

import numpy as np
import pandas as pd

from . import generador as g
from .normalizacion import ValorInvalido, normalizar_categoria, normalizar_ean, normalizar_sku

ZONA_HORARIA = "America/Santiago"
FECHA_DESDE = date(2026, 9, 1)
FECHA_HASTA = date(2026, 11, 30)
SEMILLA = 2026
MINIMO_POR_AREA = 15

# Código de área → nombre (mismo orden que el calendario de prueba)
AREAS = {normalizar_categoria(nombre): nombre for nombre in g.CALENDARIO}

# Días de anticipación de cada área en la base mixta: «días propuestos» de la hoja
# «Propuesta 9 áreas» de la tabla de retiro revisada. Solo se usan para los productos
# que no traen días propios.
DIAS_AREA = {"lacteos": 10, "quesos": 10, "panaderia": 2, "pasteleria": 3, "platos_preparados": 5,
             "carnes": 2, "pescados": 2, "frutas_verduras": 2, "congelados": 20}

# Productos simulados para completar las áreas sin surtido real en el archivo de la sucursal
RELLENO = {
    "pescados": ("9007", ["Salmón porción 250 g", "Reineta filete 300 g", "Merluza filete 500 g",
                          "Camarón cocido 200 g", "Chorito en concha 1 kg", "Atún fresco 250 g",
                          "Jaiba desmenuzada 200 g", "Salmón ahumado 100 g", "Congrio filete 400 g",
                          "Corvina porción 250 g", "Calamar en anillos 300 g", "Ostiones con concha 500 g",
                          "Salmón filete 1 kg", "Machas desconchadas 250 g", "Pulpo cocido 200 g"]),
    "congelados": ("9009", ["Helado vainilla 1 L", "Hamburguesas de vacuno x4", "Papas prefritas 1 kg",
                            "Pizza familiar congelada", "Mix de verduras 500 g", "Empanadas de queso x6",
                            "Nuggets de pollo 400 g", "Frutillas congeladas 500 g", "Helado chocolate 1 L",
                            "Lasaña congelada 1 kg", "Arvejas congeladas 500 g", "Choclo congelado 500 g",
                            "Croquetas de pescado 400 g", "Berries mix 500 g", "Pollo apanado 500 g"]),
}
UT_SIMULADAS = (6, 8, 10, 12)

COLUMNAS_SELECCION = ["sku", "ean", "descripcion", "area", "confianza", "tipo_retiro", "dias_anticipacion",
                      "origen_dias", "unidades_totales", "ut", "seleccionado", "observaciones"]


@dataclass(frozen=True)
class ProductoMixto:
    sku: str
    ean: str
    descripcion: str
    area: str
    origen: str               # real o simulado
    unidades_totales: float   # peso del SKU dentro de su área
    ut: int                   # unidades por caja
    costo: int
    vida_util: int            # días desde la recepción hasta el vencimiento
    demanda: float            # venta media diaria simulada
    sobrepedido: float        # >1 tiende a sobrestock
    antic: int                # días de anticipación vigentes (propios o del área)
    dias_propios: int | None  # días de la tabla de retiro (None: se usan los del área)
    tipo_retiro: str = ""
    origen_dias: str = ""


# ---------------------------------------------------------------- selección

def leer_seleccion(ruta: Path) -> pd.DataFrame:
    """Filas con seleccionado = si, con SKU y EAN como texto (conservan los ceros iniciales)."""
    df = pd.read_excel(ruta, dtype=str, keep_default_na=False)
    df.columns = [str(c).strip().lower() for c in df.columns]
    faltan = [c for c in COLUMNAS_SELECCION if c not in df.columns]
    if faltan:
        raise ValueError(f"{Path(ruta).name}: faltan columnas {faltan}")
    df = df[df["seleccionado"].str.strip().str.lower() == "si"].copy()
    errores = []
    filas = []
    for i, r in df.iterrows():
        fila = int(i) + 2
        try:
            sku = normalizar_sku(r["sku"])
            ean = normalizar_ean(r["ean"]) if r["ean"].strip() else ""
        except ValorInvalido as exc:
            errores.append(f"fila {fila}: {exc}")
            continue
        area = normalizar_categoria(r["area"])
        if area not in AREAS:
            errores.append(f"fila {fila}: área desconocida '{r['area']}'")
            continue
        dias = r["dias_anticipacion"].strip()
        dias_propios = int(float(dias)) if dias else None
        if dias_propios is not None and not 0 <= dias_propios <= 60:
            errores.append(f"fila {fila}: dias_anticipacion fuera de rango")
            continue
        ut = r["ut"].strip()
        filas.append({
            "sku": sku, "ean": ean, "descripcion": " ".join(r["descripcion"].split()), "area": area,
            "tipo_retiro": r["tipo_retiro"].strip(), "dias_propios": dias_propios,
            "origen_dias": r["origen_dias"].strip().lower() if dias_propios is not None else "",
            "unidades_totales": float(r["unidades_totales"] or 0), "ut": max(int(float(ut)), 1) if ut else 1,
        })
    if errores:
        raise ValueError("selección con errores:\n  " + "\n  ".join(errores))
    sel = pd.DataFrame(filas, columns=["sku", "ean", "descripcion", "area", "tipo_retiro", "dias_propios",
                                       "origen_dias", "unidades_totales", "ut"])
    repetidos = sel["sku"][sel["sku"].duplicated()].tolist()
    if repetidos:
        raise ValueError(f"SKU repetidos en la selección: {repetidos}")
    orden = {a: i for i, a in enumerate(AREAS)}
    return sel.sort_values(["area", "sku"], key=lambda c: c.map(orden) if c.name == "area" else c,
                           kind="stable").reset_index(drop=True)


def _parametros_area() -> dict[str, dict]:
    """Rangos de costo y vida útil, y venta media por producto, de los productos simulados de cada área."""
    params = {}
    for area, nombre in AREAS.items():
        prods = [p for p in g.PRODUCTOS if p.categoria == nombre]
        params[area] = {
            "costo": (min(p.costo for p in prods), max(p.costo for p in prods)),
            "vida_util": (min(p.vida_util for p in prods), max(p.vida_util for p in prods)),
            "demanda_media": float(np.mean([p.demanda for p in prods])),
        }
    return params


def dias_venta_minimos(ut: int, demanda: float) -> int:
    """Días mínimos entre la recepción y el retiro (vida útil − anticipación): los que toma vender
    una caja completa con la demanda media, más uno, y nunca menos de 3. Así la vida útil simulada
    supera a la anticipación y una caja alcanza a venderse si la demanda se cumple."""
    return max(3, math.ceil(ut / demanda) + 1 if demanda > 0 else 3)


def construir_productos(sel: pd.DataFrame, rng: np.random.Generator, dias_area: dict[str, int] = DIAS_AREA,
                        minimo: int = MINIMO_POR_AREA) -> list[ProductoMixto]:
    """Productos de la base mixta: los reales de la selección más el relleno simulado."""
    params = _parametros_area()
    productos: list[ProductoMixto] = []
    for area in AREAS:
        reales = sel[sel["area"] == area].to_dict("records")
        filas = [{**r, "origen": "real", "ut": int(r["ut"]),
                  "dias_propios": None if pd.isna(r["dias_propios"]) else int(r["dias_propios"])}
                 for r in reales]
        if area in RELLENO:
            prefijo, nombres = RELLENO[area]
            peso = float(np.median([r["unidades_totales"] for r in reales])) if reales else 1.0
            for k, nombre in enumerate(nombres[:max(0, minimo - len(reales))], start=1):
                filas.append({"sku": f"{prefijo}{k:04d}", "ean": "", "descripcion": nombre, "area": area,
                              "tipo_retiro": "", "dias_propios": None, "origen_dias": "",
                              "unidades_totales": peso, "ut": int(rng.choice(UT_SIMULADAS)), "origen": "simulado"})
        if not filas:
            continue
        pa = params[area]
        demanda_area = pa["demanda_media"] * len(filas)
        total = sum(max(f["unidades_totales"], 0.0) for f in filas) or float(len(filas))
        for f in filas:
            peso = max(f["unidades_totales"], 0.0) if total else 1.0
            antic = f["dias_propios"] if f["dias_propios"] is not None else dias_area[area]
            demanda = round(max(demanda_area * peso / total, 0.2), 3)
            vida = max(int(rng.integers(pa["vida_util"][0], pa["vida_util"][1] + 1)),
                       antic + dias_venta_minimos(int(f["ut"]), demanda))
            productos.append(ProductoMixto(
                sku=f["sku"], ean=f["ean"], descripcion=f["descripcion"], area=area, origen=f["origen"],
                unidades_totales=f["unidades_totales"], ut=int(f["ut"]),
                costo=int(round(float(rng.uniform(*pa["costo"])), -1)),
                vida_util=vida, demanda=demanda,
                sobrepedido=round(float(rng.uniform(1.0, 1.4)), 3), antic=antic,
                dias_propios=f["dias_propios"], tipo_retiro=f["tipo_retiro"], origen_dias=f["origen_dias"]))
    skus = [p.sku for p in productos]
    choques = sorted({s for s in skus if skus.count(s) > 1} | (set(skus) & g.CONTROLES))
    if choques:
        raise ValueError(f"SKU simulados que chocan con otros productos: {choques}")
    return productos


# ---------------------------------------------------------------- simulación de un día

Lote = list  # [cantidad, vencimiento, código]


def _recibir(p: ProductoMixto, lotes: list[Lote], dia: date, factor: float, cajas: bool) -> None:
    dias_cobertura = min(max(p.vida_util - p.antic - 1, 1), 10)
    cantidad = p.demanda * dias_cobertura * 0.65 * factor
    cantidad = math.ceil(cantidad / p.ut) * p.ut if cajas else round(cantidad)
    lotes.append([max(int(cantidad), 1), dia + timedelta(days=p.vida_util), f"L{dia:%y%m%d}"])


def simular_dia(rng: np.random.Generator, p: ProductoMixto, lotes: list[Lote], dia: date, cajas: bool = True,
                retiros: list[tuple[str | None, float]] = (), rebaja: float = 0.0) -> tuple[int, list[tuple[int, str]]]:
    """Avanza un día del producto: modifica sus lotes y devuelve (unidades vendidas, [(merma, motivo)]).

    retiros: acciones de retiro atendidas ese día, [(lote o None, unidades)].
    rebaja: unidades rebajadas ese día; se venden además de la demanda normal."""
    mermas: list[tuple[int, str]] = []
    # 1) Retiros registrados al atender una alerta: del lote indicado o del que vence primero
    for lote_alerta, unidades in retiros:
        pendiente = int(round(unidades))
        orden = sorted(lotes, key=lambda l: (l[2] != lote_alerta, l[1], l[2]))
        for lote in orden:
            tomar = min(lote[0], pendiente)
            lote[0] -= tomar
            pendiente -= tomar
            if pendiente <= 0:
                break
        retirado = int(round(unidades)) - pendiente
        if retirado > 0:
            mermas.append((retirado, "retiro_calendario"))
        lotes[:] = [l for l in lotes if l[0] > 0]
    # 2) Retiro por calendario
    for lote in [l for l in lotes if l[1] - timedelta(days=p.antic) <= dia]:
        if lote[0] > 0:
            mermas.append((lote[0], "retiro_calendario" if p.antic else "vencimiento"))
        lotes.remove(lote)
    # 3) Mermas por deterioro esporádicas
    if lotes and rng.random() < 0.06:
        cant = min(int(round(float(rng.uniform(1, 3)))), lotes[0][0])
        if cant > 0:
            lotes[0][0] -= cant
            mermas.append((cant, str(rng.choice(g.MOTIVOS_DETERIORO))))
    # 4) Ventas FEFO, más altas el fin de semana, más las unidades rebajadas
    media = p.demanda * (1.3 if dia.weekday() >= 5 else 1.0)
    demanda = int(rng.poisson(media)) + int(round(rebaja))
    vendido = 0
    for lote in sorted(lotes, key=lambda l: (l[1], l[2])):
        tomar = min(lote[0], demanda - vendido)
        lote[0] -= tomar
        vendido += tomar
        if vendido >= demanda:
            break
    lotes[:] = [l for l in lotes if l[0] > 0]
    # 5) Reposición en cajas completas cuando el stock baja del punto de reorden
    stock = sum(l[0] for l in lotes)
    if stock < p.demanda * min(2.0, max(p.vida_util - p.antic - 1, 1) * 0.6):
        _recibir(p, lotes, dia, p.sobrepedido * float(rng.uniform(0.8, 1.3)), cajas)
    return vendido, mermas


# ---------------------------------------------------------------- archivos

def _filas_stock(dia: date, sku: str, lotes: list[Lote]) -> list[dict]:
    if not lotes:
        return [{"fecha": dia.isoformat(), "sku": sku, "lote": "", "stock": "0", "fecha_vencimiento": ""}]
    return [{"fecha": dia.isoformat(), "sku": sku, "lote": l[2], "stock": str(int(l[0])),
             "fecha_vencimiento": l[1].isoformat()} for l in sorted(lotes, key=lambda l: (l[1], l[2]))]


def _escribir_dia(carpeta: Path, dia: date, stock: list[dict], ventas: list[dict], merma: list[dict]) -> None:
    sufijo = dia.strftime("%Y%m%d")
    pd.DataFrame(stock, columns=["fecha", "sku", "lote", "stock", "fecha_vencimiento"]).to_csv(
        carpeta / f"stock_{sufijo}.csv", sep=";", index=False, encoding="utf-8-sig")
    pd.DataFrame(ventas, columns=["fecha", "sku", "unidades"]).to_csv(
        carpeta / f"ventas_{sufijo}.csv", sep=";", index=False, encoding="utf-8-sig")
    filas = [{"folio": f"M{sufijo}-{i + 1:03d}", **r} for i, r in enumerate(merma)]
    pd.DataFrame(filas, columns=["folio", "fecha", "sku", "cantidad", "motivo"]).to_csv(
        carpeta / f"merma_{sufijo}.csv", sep=";", index=False, encoding="utf-8-sig")


def _control_dia(dia: date, fecha_calculo: date) -> tuple[list[dict], list[dict]]:
    """Filas de los dos productos de control (igual que en el modo de prueba). Sus días de
    anticipación (los de lácteos del modo de prueba) van explícitos en el maestro."""
    antic = g.CALENDARIO[g.CONTROL.categoria]
    stock = [{"fecha": dia.isoformat(), "sku": g.CONTROL.sku, "lote": "LC-001", "stock": str(g.CONTROL_STOCK),
              "fecha_vencimiento": (fecha_calculo + timedelta(days=g.CONTROL_DHR + antic)).isoformat()}]
    stock += [{"fecha": dia.isoformat(), "sku": g.CONTROL_FEFO.sku, "lote": lote, "stock": str(cant),
               "fecha_vencimiento": (fecha_calculo + timedelta(days=dhr + antic)).isoformat()}
              for lote, cant, dhr in g.CONTROL_FEFO_LOTES]
    ventas = [{"fecha": dia.isoformat(), "sku": g.CONTROL.sku, "unidades": str(g.CONTROL_VPD)},
              {"fecha": dia.isoformat(), "sku": g.CONTROL_FEFO.sku, "unidades": str(g.CONTROL_FEFO_VPD)}]
    return stock, ventas


def _sha256(ruta: Path) -> str:
    return hashlib.sha256(Path(ruta).read_bytes()).hexdigest()


def generar_mixta(seleccion: Path, carpeta: Path, desde: date = FECHA_DESDE, hasta: date = FECHA_HASTA,
                  semilla: int = SEMILLA, cajas: bool = True, dias_area: dict[str, int] = DIAS_AREA,
                  minimo: int = MINIMO_POR_AREA) -> dict:
    """Genera la base mixta histórica y devuelve los parámetros de generación."""
    carpeta = Path(carpeta)
    carpeta.mkdir(parents=True, exist_ok=True)
    if hasta < desde:
        raise ValueError("el período termina antes de empezar")
    rng = np.random.default_rng(semilla)
    sel = leer_seleccion(seleccion)
    productos = construir_productos(sel, rng, dias_area, minimo)
    fechas = [desde + timedelta(days=d) for d in range((hasta - desde).days + 1)]
    fecha_calculo = hasta + timedelta(days=1)

    stock = {f: [] for f in fechas}
    ventas = {f: [] for f in fechas}
    merma = {f: [] for f in fechas}
    for p in productos:
        lotes: list[Lote] = []
        _recibir(p, lotes, desde - timedelta(days=1), 1.0, cajas)
        for dia in fechas:
            vendido, mermas = simular_dia(rng, p, lotes, dia, cajas)
            stock[dia] += _filas_stock(dia, p.sku, lotes)
            if vendido > 0:
                ventas[dia].append({"fecha": dia.isoformat(), "sku": p.sku, "unidades": str(vendido)})
            merma[dia] += [{"fecha": dia.isoformat(), "sku": p.sku, "cantidad": str(c), "motivo": m}
                           for c, m in mermas]
    for dia in fechas:
        s, v = _control_dia(dia, fecha_calculo)
        stock[dia] += s
        ventas[dia] += v
        _escribir_dia(carpeta, dia, stock[dia], ventas[dia], merma[dia])

    _escribir_maestros(carpeta, productos, dias_area)
    parametros = {
        "modo": "mixto",
        "semilla": semilla,
        "fecha_inicio": desde.isoformat(),
        "fecha_fin": hasta.isoformat(),
        "fecha_calculo": fecha_calculo.isoformat(),
        "dias": len(fechas),
        "seleccion": {"archivo": str(Path(seleccion).resolve()), "sha256": _sha256(seleccion),
                      "productos_seleccionados": len(sel)},
        "opciones": {"cajas_completas_ut": cajas, "minimo_por_area": minimo, "dias_area": dias_area,
                     "con_errores": False},
        "productos": len(productos) + 2,
        "productos_por_area": {a: sum(p.area == a for p in productos) for a in AREAS},
        "productos_por_origen": {"real": sum(p.origen == "real" for p in productos),
                                 "simulado": sum(p.origen == "simulado" for p in productos) + 2},
        "producto_control": {"sku": g.CONTROL.sku, "dias_anticipacion": g.CALENDARIO[g.CONTROL.categoria],
                             "ur_esperado": 45, "ir_esperado": 0.375},
        "producto_control_fefo": {"sku": g.CONTROL_FEFO.sku, "ur_esperado": 10, "ir_esperado": 0.1111,
                                  "nivel_esperado": "bajo"},
        "rechazos_esperados": 0,
    }
    (carpeta / "parametros_generacion.json").write_text(json.dumps(parametros, ensure_ascii=False, indent=2),
                                                        encoding="utf-8")
    return parametros


def _escribir_maestros(carpeta: Path, productos: list[ProductoMixto], dias_area: dict[str, int]) -> None:
    filas = [{"sku": p.sku, "ean": p.ean, "descripcion": p.descripcion, "categoria": p.area,
              "marca": "" if p.origen == "real" else "Simulado", "unidad_medida": "UN",
              "costo_unitario": str(p.costo),
              "dias_anticipacion": "" if p.dias_propios is None else str(p.dias_propios),
              "tipo_retiro": p.tipo_retiro, "origen_dias": p.origen_dias, "origen": p.origen}
             for p in productos]
    antic_control = str(g.CALENDARIO[g.CONTROL.categoria])  # explícitos: el informe usa estos días
    for c in (g.CONTROL, g.CONTROL_FEFO):
        filas.append({"sku": c.sku, "ean": "", "descripcion": c.descripcion, "categoria": "lacteos",
                      "marca": c.marca, "unidad_medida": c.unidad, "costo_unitario": str(int(c.costo)),
                      "dias_anticipacion": antic_control, "tipo_retiro": "Producto de control del informe",
                      "origen_dias": "", "origen": "simulado"})
    pd.DataFrame(filas).to_excel(carpeta / "productos.xlsx", index=False)
    pd.DataFrame([{"categoria": AREAS[a], "dias_anticipacion": str(d)} for a, d in dias_area.items()]).to_excel(
        carpeta / "calendario_retiro.xlsx", index=False)
    pd.DataFrame([asdict(p) for p in productos]).to_csv(
        carpeta / "simulacion_productos.csv", sep=";", index=False, encoding="utf-8-sig")


def leer_productos_simulacion(carpeta: Path) -> list[ProductoMixto]:
    df = pd.read_csv(Path(carpeta) / "simulacion_productos.csv", sep=";", dtype=str, keep_default_na=False,
                     encoding="utf-8-sig")
    productos = []
    for r in df.to_dict("records"):
        productos.append(ProductoMixto(
            sku=r["sku"], ean=r["ean"], descripcion=r["descripcion"], area=r["area"], origen=r["origen"],
            unidades_totales=float(r["unidades_totales"]), ut=int(r["ut"]), costo=int(r["costo"]),
            vida_util=int(r["vida_util"]), demanda=float(r["demanda"]), sobrepedido=float(r["sobrepedido"]),
            antic=int(r["antic"]), dias_propios=int(float(r["dias_propios"])) if r["dias_propios"] else None,
            tipo_retiro=r["tipo_retiro"], origen_dias=r["origen_dias"]))
    return productos


# ---------------------------------------------------------------- modo diario

@dataclass
class Accion:
    """Acción registrada al atender una alerta (app.alerta)."""
    alerta_id: int
    sku: str
    accion: str               # retiro, rebaja, reubicacion o sin_accion
    unidades: float
    lote: str | None = None


def simular_siguiente_dia(productos: list[ProductoMixto], lotes_por_sku: dict[str, list[Lote]], dia: date,
                          acciones: list[Accion], semilla: int, cajas: bool = True,
                          con_controles: bool = False) -> dict:
    """Parte pura del modo diario: simula `dia` desde el stock por lote del cierre anterior.

    Devuelve {'stock', 'ventas', 'merma'} (listas de filas) y 'aplicadas' (acciones usadas)."""
    rng = np.random.default_rng([semilla, dia.toordinal()])
    por_sku: dict[str, list[Accion]] = {}
    for a in acciones:
        por_sku.setdefault(a.sku, []).append(a)
    stock, ventas, merma, aplicadas = [], [], [], []
    for p in sorted(productos, key=lambda x: x.sku):
        # Del que vence primero al último, como en la carga histórica: la merma por deterioro
        # sale del primer lote, así que el orden debe ser siempre el mismo (determinismo)
        lotes = [list(l) for l in sorted(lotes_por_sku.get(p.sku, []), key=lambda l: (l[1], l[2]))]
        propias = por_sku.get(p.sku, [])
        retiros = [(a.lote, a.unidades) for a in propias if a.accion == "retiro"]
        rebaja = sum(a.unidades for a in propias if a.accion == "rebaja")
        aplicadas += [a for a in propias if a.accion in ("retiro", "rebaja")]
        vendido, mermas = simular_dia(rng, p, lotes, dia, cajas, retiros, rebaja)
        stock += _filas_stock(dia, p.sku, lotes)
        if vendido > 0:
            ventas.append({"fecha": dia.isoformat(), "sku": p.sku, "unidades": str(vendido)})
        merma += [{"fecha": dia.isoformat(), "sku": p.sku, "cantidad": str(c), "motivo": m} for c, m in mermas]
    # Los productos de control se renuevan cada día respecto del cálculo siguiente (dia + 1),
    # igual que en la carga histórica: así cada cálculo da los resultados del informe
    # (UR 45 e IR 0,375; y el caso FEFO). Si conservaran sus lotes, se acercarían al retiro.
    if con_controles:
        s, v = _control_dia(dia, dia + timedelta(days=1))
        stock += s
        ventas += v
    return {"stock": stock, "ventas": ventas, "merma": merma, "aplicadas": aplicadas}


_COLUMNAS_SIMULACION = ["sku", "ean", "descripcion", "area", "origen", "unidades_totales", "ut", "costo",
                        "vida_util", "demanda", "sobrepedido", "antic", "dias_propios", "tipo_retiro", "origen_dias"]


def registrar_simulacion(url: str, carpeta: Path) -> dict:
    """Copia al esquema simulacion los parámetros que escribió generar-mixto
    (parametros_generacion.json y simulacion_productos.csv). Reemplaza lo que hubiera."""
    import psycopg

    carpeta = Path(carpeta)
    parametros = json.loads((carpeta / "parametros_generacion.json").read_text(encoding="utf-8"))
    productos = leer_productos_simulacion(carpeta)
    sel = parametros.get("seleccion") or {}
    if sel.get("archivo"):  # en la base, solo el nombre del archivo (no la ruta local)
        sel = parametros["seleccion"] = {**sel, "archivo": Path(sel["archivo"]).name}
    with psycopg.connect(url) as conn:
        conn.execute("DELETE FROM simulacion.producto")
        conn.execute("""
            INSERT INTO simulacion.parametro (parametro_id, semilla, fecha_desde, fecha_hasta, cajas_completas_ut,
                                              seleccion_archivo, seleccion_sha256, parametros, registrado_en)
            VALUES (1, %s, %s, %s, %s, %s, %s, %s, now())
            ON CONFLICT (parametro_id) DO UPDATE SET
                semilla = EXCLUDED.semilla, fecha_desde = EXCLUDED.fecha_desde, fecha_hasta = EXCLUDED.fecha_hasta,
                cajas_completas_ut = EXCLUDED.cajas_completas_ut, seleccion_archivo = EXCLUDED.seleccion_archivo,
                seleccion_sha256 = EXCLUDED.seleccion_sha256, parametros = EXCLUDED.parametros,
                registrado_en = now()""",
            (parametros["semilla"], parametros["fecha_inicio"], parametros["fecha_fin"],
             parametros["opciones"]["cajas_completas_ut"], sel.get("archivo"),
             sel.get("sha256"), json.dumps(parametros, ensure_ascii=False)))
        with conn.cursor() as cur:
            cur.executemany(
                f"INSERT INTO simulacion.producto ({', '.join(_COLUMNAS_SIMULACION)}) "
                f"VALUES ({', '.join(['%s'] * len(_COLUMNAS_SIMULACION))})",
                [tuple(getattr(p, c) if c not in ("ean", "tipo_retiro", "origen_dias") else (getattr(p, c) or None)
                       for c in _COLUMNAS_SIMULACION) for p in productos])
    return {"semilla": parametros["semilla"], "productos": len(productos)}


def leer_simulacion_base(conn) -> tuple[dict, list[ProductoMixto]]:
    """Parámetros y productos de la simulación guardados en el esquema simulacion."""
    fila = conn.execute("SELECT parametros FROM simulacion.parametro WHERE parametro_id = 1").fetchone()
    if fila is None:
        raise ValueError("la base no tiene los parámetros de la simulación: ejecute registrar-simulacion "
                         "con la carpeta que escribió generar-mixto")
    parametros = fila[0] if isinstance(fila[0], dict) else json.loads(fila[0])
    productos = [ProductoMixto(
        sku=r[0], ean=r[1] or "", descripcion=r[2], area=r[3], origen=r[4], unidades_totales=float(r[5]),
        ut=int(r[6]), costo=int(r[7]), vida_util=int(r[8]), demanda=float(r[9]), sobrepedido=float(r[10]),
        antic=int(r[11]), dias_propios=None if r[12] is None else int(r[12]), tipo_retiro=r[13] or "",
        origen_dias=r[14] or "")
        for r in conn.execute(f"SELECT {', '.join(_COLUMNAS_SIMULACION)} FROM simulacion.producto ORDER BY sku")]
    return parametros, productos


def ultimo_cierre(conn) -> date | None:
    """Fecha del último stock cargado en el DW."""
    return conn.execute("SELECT max(t.fecha) FROM dw.hechos_inventario i "
                        "JOIN dw.dim_tiempo t USING (fecha_key)").fetchone()[0]


def generar_dia(url: str, carpeta: Path | None = None, fecha: date | None = None,
                salida: Path | None = None) -> dict:
    """Genera los archivos del día siguiente al último cierre cargado en la base.

    Los parámetros de la simulación se leen de `carpeta` (archivos de generar-mixto) o,
    sin carpeta, del esquema simulacion de la base; en ese caso hay que indicar `salida`."""
    import psycopg  # solo el modo diario necesita la base

    if carpeta is None and salida is None:
        raise ValueError("sin carpeta de parámetros hay que indicar la carpeta de salida")
    salida = Path(salida or carpeta)
    with psycopg.connect(url) as conn:
        if carpeta is not None:
            carpeta = Path(carpeta)
            parametros = json.loads((carpeta / "parametros_generacion.json").read_text(encoding="utf-8"))
            productos = leer_productos_simulacion(carpeta)
        else:
            parametros, productos = leer_simulacion_base(conn)
        ultimo = ultimo_cierre(conn)
        if ultimo is None:
            raise ValueError("la base no tiene inventario cargado: cargue primero la base mixta histórica")
        dia = ultimo + timedelta(days=1)
        if fecha is not None and fecha != dia:
            raise ValueError(f"el último cierre cargado es {ultimo}: el día que corresponde generar es {dia}")
        lotes_por_sku: dict[str, list[Lote]] = {}
        for sku, lote, cant, venc in conn.execute("""
                SELECT p.sku, i.lote, i.stock, tv.fecha
                FROM dw.hechos_inventario i
                JOIN dw.dim_producto p USING (producto_key)
                JOIN dw.dim_tiempo tv ON tv.fecha_key = i.fecha_vencimiento_key
                WHERE i.fecha_key = %s AND i.stock > 0
                ORDER BY p.sku, tv.fecha, i.lote""", (int(ultimo.strftime("%Y%m%d")),)):
            lotes_por_sku.setdefault(sku, []).append([int(cant), venc, lote])
        # Acciones de las alertas atendidas ese día (hora de Chile), sin importar la fecha de la alerta
        acciones = [Accion(*f) for f in conn.execute("""
                SELECT a.alerta_id, p.sku, a.accion, coalesce(a.unidades_accion, 0), a.lote
                FROM app.alerta a JOIN dw.dim_producto p USING (producto_key)
                WHERE a.estado = 'atendida' AND (a.atendida_en AT TIME ZONE %s)::date = %s
                ORDER BY a.atendida_en, a.alerta_id""", (ZONA_HORARIA, dia))]
    resultado = simular_siguiente_dia(productos, lotes_por_sku, dia, acciones, parametros["semilla"],
                                      parametros["opciones"]["cajas_completas_ut"], True)
    salida.mkdir(parents=True, exist_ok=True)
    _escribir_dia(salida, dia, resultado["stock"], resultado["ventas"], resultado["merma"])
    return {"fecha": dia, "ultimo_cierre": ultimo, "acciones": acciones, "aplicadas": resultado["aplicadas"],
            "filas_stock": len(resultado["stock"]), "filas_ventas": len(resultado["ventas"]),
            "filas_merma": len(resultado["merma"])}
