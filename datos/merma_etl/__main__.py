"""Línea de comandos: python -m merma_etl <comando> [opciones]"""
from __future__ import annotations

import argparse
import logging
from datetime import date, timedelta
from pathlib import Path

from . import config


def _fecha(texto: str) -> date:
    return date.fromisoformat(texto)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="merma_etl", description="Núcleo de datos de VigiaMerma")
    parser.add_argument("-v", "--verbose", action="store_true", help="muestra el detalle por archivo")
    sub = parser.add_subparsers(dest="comando", required=True)

    sub.add_parser("esquema", help="crea o actualiza los esquemas staging, dw y app")

    r = sub.add_parser("reiniciar-dw", help="borra y recrea el DW (conserva usuarios, categorías y umbrales)")
    r.add_argument("--confirmar", action="store_true", help="obligatorio: confirma que se borrarán los datos del DW")

    g = sub.add_parser("generar", help="genera archivos de prueba (con errores a propósito)")
    g.add_argument("--salida", type=Path, default=config.carpeta_entrada())
    g.add_argument("--fecha-fin", type=_fecha, default=config.hoy() - timedelta(days=1),
                   help="último día con datos (por defecto, ayer)")
    g.add_argument("--dias", type=int, default=60)
    g.add_argument("--semilla", type=int, default=42)
    g.add_argument("--formato", choices=["csv", "xlsx"], default="csv")
    g.add_argument("--sin-errores", action="store_true")

    gm = sub.add_parser("generar-mixto", help="genera la base mixta: productos reales y movimientos simulados")
    gm.add_argument("--seleccion", type=Path, required=True, help="seleccion_productos.xlsx (formato del paso 6a)")
    gm.add_argument("--salida", type=Path, required=True,
                    help="carpeta de salida (fuera del repositorio: contiene datos reales)")
    gm.add_argument("--desde", type=_fecha, default=None, help="primer día (por defecto 2026-09-01)")
    gm.add_argument("--hasta", type=_fecha, default=None, help="último día (por defecto 2026-11-30)")
    gm.add_argument("--semilla", type=int, default=None, help="por defecto 2026")
    gm.add_argument("--sin-cajas", action="store_true",
                    help="no redondea la reposición a cajas completas de UT unidades")

    gd = sub.add_parser("generar-dia", help="genera los archivos del día siguiente al último cierre de la base")
    gd.add_argument("--carpeta", type=Path, required=True,
                    help="carpeta de la base mixta (con parametros_generacion.json)")
    gd.add_argument("--fecha", type=_fecha, default=None, help="día a generar (se verifica que sea el siguiente)")

    c = sub.add_parser("cargar", help="ejecuta el ETL sobre una carpeta de archivos")
    c.add_argument("--entrada", type=Path, default=config.carpeta_entrada())
    c.add_argument("--origen", choices=["manual", "programada"], default="manual")
    c.add_argument("--fecha-calculo", type=_fecha, default=None,
                   help="fecha 'actual' del índice (por defecto, día siguiente al último stock)")

    i = sub.add_parser("indice", help="recalcula el índice (p. ej. tras cambiar umbrales o n)")
    i.add_argument("--fecha-calculo", type=_fecha, default=None)

    sub.add_parser("resumen", help="muestra la última ejecución y los productos de mayor riesgo")

    m = sub.add_parser("exportar-modelo", help="genera el DDL para erwin y el diccionario de datos del DW")
    m.add_argument("--salida", type=Path, default=config.RAIZ.parent / "docs" / "modelo-datos")

    args = parser.parse_args(argv)
    logging.basicConfig(level=logging.INFO if args.verbose else logging.WARNING,
                        format="%(asctime)s %(levelname)s %(message)s")

    if args.comando == "generar":
        from .generador import generar
        m = generar(args.salida, args.fecha_fin, args.dias, args.semilla, not args.sin_errores, args.formato)
        print(f"Archivos en {args.salida} ({m['fecha_inicio']} a {m['fecha_fin']}), {m['productos']} productos.")
        print(f"Errores inyectados: {len(m['errores'])} → rechazos esperados: {m['rechazos_esperados']}")
        print(f"Fecha de cálculo del índice: {m['fecha_calculo']}")
        return 0

    if args.comando == "generar-mixto":
        from . import generador_mixto as gm
        p = gm.generar_mixta(args.seleccion, args.salida, desde=args.desde or gm.FECHA_DESDE,
                             hasta=args.hasta or gm.FECHA_HASTA,
                             semilla=gm.SEMILLA if args.semilla is None else args.semilla, cajas=not args.sin_cajas)
        print(f"Base mixta en {args.salida} ({p['fecha_inicio']} a {p['fecha_fin']}, {p['dias']} días), "
              f"{p['productos']} productos: {p['productos_por_origen']}")
        print("Productos por área: " + ", ".join(f"{a} {n}" for a, n in p["productos_por_area"].items()))
        print(f"Fecha de cálculo del índice: {p['fecha_calculo']}")
        return 0

    url = config.url_base_datos()
    if args.comando == "generar-dia":
        from .generador_mixto import generar_dia
        r = generar_dia(url, args.carpeta, args.fecha)
        print(f"Archivos del {r['fecha']} en {args.carpeta} (último cierre cargado: {r['ultimo_cierre']}): "
              f"stock {r['filas_stock']}, ventas {r['filas_ventas']}, merma {r['filas_merma']} filas")
        for a in r["acciones"]:
            estado = "aplicada" if a in r["aplicadas"] else "sin efecto"
            print(f"  alerta {a.alerta_id}: {a.accion} de {a.unidades:g} u. del SKU {a.sku}"
                  f"{f' (lote {a.lote})' if a.lote else ''}: {estado}")
        return 0

    if args.comando == "esquema":
        from .db import aplicar_esquema
        for nombre in aplicar_esquema(url):
            print(f"  aplicado {nombre}")
        return 0

    if args.comando == "reiniciar-dw":
        if not args.confirmar:
            print("Esto borra todos los datos del DW, las alertas y la bitácora del ETL.")
            print("Usuarios, categorías y umbrales se conservan. Para continuar agregue --confirmar")
            return 1
        from .db import reiniciar_dw
        for nombre in reiniciar_dw(url):
            print(f"  aplicado {nombre}")
        print("DW reinstalado. Vuelva a cargar los archivos con: python -m merma_etl cargar")
        return 0

    if args.comando == "cargar":
        from .pipeline import ejecutar_etl
        r = ejecutar_etl(url, args.entrada, args.origen, fecha_calculo=args.fecha_calculo)
        print(f"Ejecución {r.ejecucion_id}: {r.estado}")
        print(f"  archivos procesados {r.archivos_procesados}, omitidos (ya cargados) {r.archivos_omitidos}")
        print(f"  registros leídos {r.registros_leidos}, válidos {r.registros_validos}, "
              f"rechazados {r.registros_rechazados}, nuevos {r.registros_insertados}, "
              f"ya existentes {r.registros_existentes}")
        print(f"  índice al {r.fecha_calculo}: {r.productos_evaluados} productos, "
              f"{r.alertas_generadas} en riesgo alto")
        print(f"  notificaciones push enviadas: {r.notificaciones_enviadas}")
        for e in r.errores_archivo:
            print(f"  ERROR {e}")
        return 0 if r.estado != "fallido" else 1

    if args.comando == "indice":
        from . import carga
        from .db import conectar
        with conectar(url) as conn:
            fecha, n, alertas = carga.calcular_indice(conn, None, args.fecha_calculo)
            nuevas = carga.alertas_nuevas_por_area(conn, fecha)
            conn.commit()
        from .notificaciones import notificar_riesgo_alto
        enviadas = notificar_riesgo_alto(nuevas)
        print(f"Índice al {fecha}: {n} productos, {alertas} en riesgo alto; notificaciones enviadas: {enviadas}")
        return 0

    if args.comando == "exportar-modelo":
        from .modelo import exportar
        for ruta in exportar(url, args.salida):
            print(f"  generado {ruta}")
        return 0

    if args.comando == "resumen":
        from .db import conectar
        with conectar(url) as conn:
            e = conn.execute("SELECT ejecucion_id, inicio, estado, registros_leidos, registros_rechazados, "
                             "registros_insertados, fecha_calculo FROM app.v_bitacora_etl LIMIT 1").fetchone()
            if e:
                inicio = e[1].astimezone(config.ZONA_HORARIA)  # la base guarda en UTC
                print(f"Última ejecución {e[0]} ({inicio:%Y-%m-%d %H:%M}): {e[2]}, leídos {e[3]}, "
                      f"rechazados {e[4]}, nuevos {e[5]}, índice al {e[6]}")
            print(f"\n{'SKU':<10} {'Producto':<34} {'Stock':>7} {'Lotes':>5} {'VPD':>7} {'DHR':>4} {'DC':>6} "
                  f"{'UR':>7} {'IR':>6}  Nivel")
            for r in conn.execute("SELECT sku, descripcion, stock, vpd, dhr, dc, ur, ir, nivel, lotes "
                                  "FROM dw.v_riesgo_actual LIMIT 15"):
                dc = "-" if r[5] is None else f"{r[5]:.1f}"
                dhr = "-" if r[4] is None else r[4]
                print(f"{r[0]:<10} {r[1][:34]:<34} {r[2]:>7.1f} {r[9]:>5} {r[3]:>7.2f} {dhr:>4} {dc:>6} "
                      f"{r[6]:>7.1f} {r[7]:>6.3f}  {r[8]}")
        return 0
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
