"""Restaura un respaldo de la base en PostgreSQL local y mide cuánto tarda (RNF-10).

Uso (desde la raíz del repo, con el Python de datos\\.venv):

    datos\\.venv\\Scripts\\python.exe herramientas\\restaurar_respaldo.py vigiamerma_20261209_1000.dump.gpg ^
        --conteos conteos.txt --destino postgresql://postgres:<clave>@localhost:5432/vigiamerma_restaurada

- El respaldo es el artefacto del flujo "Respaldo" de GitHub Actions (descomprimido).
- La clave se lee de RESPALDO_CLAVE o se pide por teclado (no se muestra).
- Solo restaura en localhost. Si la base de destino existe, pide --reemplazar.
- --informe escribe el resultado en Markdown, como evidencia del RNF-10.
Procedimiento completo: docs/operacion/respaldo_restauracion.md
"""
from __future__ import annotations

import argparse
import getpass
import os
import sys
from datetime import datetime
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(RAIZ / "datos"))

from merma_etl import operacion  # noqa: E402

LIMITE_HORAS = 24   # RNF-10: restauración en máximo 24 horas


def main(argv: list[str] | None = None) -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("respaldo", type=Path, help="archivo .dump.gpg (o .dump ya descifrado)")
    p.add_argument("--destino", default=os.getenv("RESTAURAR_URL"),
                   help="URL de la base local donde restaurar (o variable RESTAURAR_URL)")
    p.add_argument("--conteos", type=Path, help="conteos.txt del mismo artefacto, para comparar")
    p.add_argument("--reemplazar", action="store_true", help="borra la base de destino si ya existe")
    p.add_argument("--informe", type=Path, help="archivo Markdown donde dejar el resultado")
    a = p.parse_args(argv)

    if not a.destino:
        p.error("indique --destino (o la variable RESTAURAR_URL)")
    if not operacion.es_local(a.destino):
        print(f"Detenido: {operacion.describir_url(a.destino)} no es localhost. Solo se restaura en una base local.")
        return 2
    clave = None
    if a.respaldo.suffix == ".gpg":
        clave = os.getenv("RESPALDO_CLAVE") or getpass.getpass("Clave del respaldo (RESPALDO_CLAVE): ")
    esperados = operacion.leer_conteos(a.conteos.read_text(encoding="utf-8")) if a.conteos else None

    print(f"Restaurando {a.respaldo.name} en {operacion.describir_url(a.destino)} …")
    inicio = datetime.now()
    r = operacion.restaurar(a.respaldo, a.destino, clave, a.reemplazar, esperados)

    lineas = [f"# Restauración de un respaldo (RNF-10)", "",
              f"- Fecha: {inicio:%d-%m-%Y %H:%M}",
              f"- Respaldo: `{a.respaldo.name}` ({a.respaldo.stat().st_size / 1_048_576:.1f} MB)",
              f"- Destino: `{operacion.describir_url(a.destino)}`", "",
              "| Etapa | Segundos |", "|---|---|"]
    lineas += [f"| {etapa} | {seg:.1f} |" for etapa, seg in r.tiempos.items()]
    lineas += [f"| **Total** | **{r.total_segundos:.1f}** |", "",
               f"Tablas restauradas: {len(r.conteos)}, filas: {sum(r.conteos.values())}."]
    if esperados is not None:
        lineas.append("Conteos iguales a los del respaldo: " + ("sí." if not r.diferencias else
                      f"no, {len(r.diferencias)} tablas difieren: " +
                      ", ".join(f"{t} ({e} → {o})" for t, e, o in r.diferencias)))
    cumple = r.total_segundos < LIMITE_HORAS * 3600 and not r.diferencias
    lineas.append(f"Cumple el RNF-10 (menos de {LIMITE_HORAS} horas"
                  f"{' y conteos iguales' if esperados is not None else ''}): {'sí' if cumple else 'no'}.")
    texto = "\n".join(lineas) + "\n"
    print(texto)
    if a.informe:
        a.informe.parent.mkdir(parents=True, exist_ok=True)
        a.informe.write_text(texto, encoding="utf-8")
        print(f"Informe escrito en {a.informe}")
    return 0 if cumple else 1


if __name__ == "__main__":
    raise SystemExit(main())
