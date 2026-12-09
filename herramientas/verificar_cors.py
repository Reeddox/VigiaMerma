"""Verifica la configuración CORS de la API publicada, sin credenciales.

Uso (desde la raíz del repo, con el Python de api\\.venv):

    api\\.venv\\Scripts\\python.exe herramientas\\verificar_cors.py --origen https://<dominio-de-la-web>

Envía el preflight (OPTIONS) que haría el navegador antes de un GET /riesgo con token, una vez con el
origen de la web y otra con un origen que no debería estar permitido. Cumple si el de la web se
acepta y el otro se rechaza. No cambia nada en Render.
"""
from __future__ import annotations

import argparse
import sys
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

import httpx

sys.path.insert(0, str(Path(__file__).resolve().parent))
from medicion_comun import API_RENDER, evaluar_preflight  # noqa: E402

ORIGEN_AJENO = "https://origen-no-permitido.invalid"


def preflight(api: str, origen: str) -> tuple[int, dict]:
    r = httpx.options(f"{api}/riesgo", timeout=120, headers={
        "Origin": origen, "Access-Control-Request-Method": "GET",
        "Access-Control-Request-Headers": "authorization"})
    return r.status_code, dict(r.headers)


def main(argv: list[str] | None = None) -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--origen", required=True, help="origen de la web: esquema y host, sin / final")
    p.add_argument("--api", default=API_RENDER)
    p.add_argument("--informe", type=Path, help="archivo Markdown donde dejar el resultado")
    a = p.parse_args(argv)
    origen = a.origen.rstrip("/")
    ok = True
    fecha = datetime.now(ZoneInfo("America/Santiago"))
    filas = []
    for o, esperado in ((origen, True), (ORIGEN_AJENO, False)):
        codigo, cab = preflight(a.api, o)
        permitido = evaluar_preflight(codigo, cab, o)
        ok &= permitido == esperado
        print(f"{o:<45} HTTP {codigo}  {'permitido' if permitido else 'rechazado':<10} "
              f"({'correcto' if permitido == esperado else 'INCORRECTO'})")
        c = {k.lower(): v for k, v in cab.items()}
        filas.append(f"| `{o}` | {'aceptarse' if esperado else 'rechazarse'} | HTTP {codigo} | "
                     f"{'permitido' if permitido else 'rechazado'} | `{c.get('access-control-allow-origin', '—')}` | "
                     f"`{c.get('access-control-allow-methods', '—')}` | `{c.get('access-control-allow-headers', '—')}` | "
                     f"{'✅' if permitido == esperado else '❌'} |")
    if not ok:
        print("\nRevisen CORS_ORIGENES en Render (ver api/README.md, sección CORS).")
    if a.informe:
        texto = "\n".join([
            "# Verificación de CORS de la página web", "",
            f"- Fecha: {fecha:%d-%m-%Y %H:%M} (hora de Chile)",
            f"- API: `{a.api}` (Render)",
            f"- Origen de la web: `{origen}`",
            "- Herramienta: `herramientas/verificar_cors.py`. Envía, sin credenciales, el preflight (`OPTIONS /riesgo` con "
            "`Access-Control-Request-Method: GET` y `Access-Control-Request-Headers: authorization`) que hace el navegador "
            "antes de consultar la API con el token.", "",
            "| Origen | Debe | Respuesta | Resultado | `Allow-Origin` | `Allow-Methods` | `Allow-Headers` | Correcto |",
            "|---|---|---|---|---|---|---|---|", *filas, "",
            f"**Resultado:** {'la API acepta el origen de la web y rechaza uno ajeno: CORS está bien configurado.' if ok else 'la configuración no es la esperada; revisen CORS_ORIGENES en Render.'}",
        ]) + "\n"
        a.informe.parent.mkdir(parents=True, exist_ok=True)
        a.informe.write_text(texto, encoding="utf-8")
        print(f"Informe en {a.informe}")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
