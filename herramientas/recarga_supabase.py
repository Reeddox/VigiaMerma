"""Recarga la base con la base mixta, paso a paso y pidiendo confirmación en cada uno.

Uso (desde la raíz del repo, con el Python de datos\\.venv):

    datos\\.venv\\Scripts\\python.exe herramientas\\recarga_supabase.py ^
        --destino <URL de la base> ^
        --seleccion C:\\...\\VigiaMerma_datos_reales\\seleccion_productos.xlsx ^
        --trabajo C:\\...\\VigiaMerma_datos_reales ^
        --comparar-con postgresql://postgres:<clave>@localhost:5432/merma_mixta

Primero se ensaya contra una base local (--destino localhost); después, cuando el equipo lo
decida, contra Supabase (pooler en modo sesión, puerto 5432). Procedimiento completo y
secretos de GitHub: docs/operacion/recarga_supabase.md

Ninguna carga envía notificaciones push (FIREBASE_CREDENCIALES queda vacía).
"""
from __future__ import annotations

import argparse
import subprocess
import sys
from datetime import datetime
from pathlib import Path
from urllib.parse import urlparse

RAIZ = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(RAIZ / "datos"))

from merma_etl import operacion  # noqa: E402

INSTRUCCIONES_FINALES = """
Siguiente: activar la carga diaria y el respaldo en GitHub (ver docs/operacion/recarga_supabase.md):
  1. Settings → Secrets and variables → Actions → New repository secret:
       DATABASE_URL               URL del pooler de Supabase en MODO SESIÓN (puerto 5432), con ?sslmode=require
       FIREBASE_CREDENCIALES_JSON contenido completo de la clave de Firebase
       RESPALDO_CLAVE             frase para cifrar los respaldos (guárdenla también fuera de GitHub)
  2. Actions → "ETL diario" y "Respaldo" → Enable workflow, y una primera ejecución con "Run workflow".
"""


def confirmar(pregunta: str) -> str:
    """s: ejecutar; o: omitir este paso; cualquier otra cosa: detener."""
    r = input(f"{pregunta} [s = ejecutar, o = omitir, Enter = detener]: ").strip().lower()
    return r if r in ("s", "o") else "n"


def main(argv: list[str] | None = None) -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--destino", required=True, help="URL de la base que se recarga")
    p.add_argument("--seleccion", type=Path, required=True, help="seleccion_productos.xlsx")
    p.add_argument("--trabajo", type=Path, required=True,
                   help="carpeta privada (fuera del repo) para el respaldo previo y los archivos generados")
    p.add_argument("--comparar-con", help="URL de la base local de referencia, recargada igual")
    a = p.parse_args(argv)

    destino = a.destino
    sello = datetime.now().strftime("%Y%m%d_%H%M")
    carpeta = a.trabajo / f"entrada_recarga_{sello}"
    pasos = operacion.pasos_recarga(a.seleccion, carpeta)

    print(f"Destino: {operacion.describir_url(destino)}")
    if not operacion.es_local(destino):
        print("ATENCIÓN: el destino NO es local. Se borrarán el DW, las alertas y la bitácora de esa base.")
        escrito = input("Para continuar, escriba el host del destino: ").strip()
        if escrito != (urlparse(destino).hostname or ""):
            print("No coincide. Detenido.")
            return 1
    if not a.seleccion.exists():
        print(f"No existe {a.seleccion}")
        return 1

    entorno = operacion.entorno_recarga(destino)
    for k, paso in enumerate(pasos, start=1):
        print(f"\n[{k}/{len(pasos)}] {paso.titulo}: {paso.explicacion}")
        if paso.comando:
            print("    python -m merma_etl " + " ".join(paso.comando))
        decision = confirmar("¿Ejecutar?")
        if decision == "n":
            print("Detenido. Los pasos ya ejecutados quedan hechos.")
            return 1
        if decision == "o":
            print("    omitido")
            continue

        if paso.titulo == "Respaldo previo":
            archivo = a.trabajo / "respaldos" / f"antes_recarga_{sello}.dump"
            operacion.respaldar(destino, archivo)
            print(f"    respaldo en {archivo} ({archivo.stat().st_size / 1_048_576:.1f} MB)")
        elif paso.titulo.startswith("Comparar"):
            if not a.comparar_con:
                print("    sin --comparar-con: se muestran solo los conteos del destino")
                for t, n in operacion.contar_tablas(destino).items():
                    print(f"    {t:<32} {n:>8}")
                continue
            operacion.exigir_local(a.comparar_con)
            ref, dst = operacion.contar_tablas(a.comparar_con), operacion.contar_tablas(destino)
            difs = operacion.comparar_conteos(ref, dst, operacion.TABLAS_COMPARABLES)
            for t in sorted(t for t in ref if operacion.TABLAS_COMPARABLES.search(t)):
                marca = "" if t not in {d[0] for d in difs} else "  ← distinto"
                print(f"    {t:<32} referencia {ref.get(t, '-'):>8}   destino {dst.get(t, '-'):>8}{marca}")
            print("    Conteos iguales." if not difs else f"    {len(difs)} tablas distintas: revíselas.")
        else:
            if paso.comando[0] == "generar-mixto" and carpeta.exists() and any(carpeta.iterdir()):
                print(f"    {carpeta} no está vacía: detenido para no cargar archivos de otra recarga.")
                return 1
            r = subprocess.run([sys.executable, "-m", "merma_etl", *paso.comando], cwd=RAIZ / "datos",
                               env=entorno)
            if r.returncode != 0:
                print(f"    El paso terminó con error ({r.returncode}). Detenido.")
                return r.returncode
    print(INSTRUCCIONES_FINALES)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
