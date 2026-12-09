"""Mide los tiempos de respuesta de los endpoints principales de la API (RNF-06).

Uso (desde la raíz del repo, con el Python de api\\.venv, que tiene httpx):

    api\\.venv\\Scripts\\python.exe herramientas\\medir_tiempos.py --informe docs\\evidencias\\no_funcionales\\tiempos_AAAAMMDD.md

- Inicia sesión con el usuario de medición (operativo con todas las áreas). La clave se lee de
  MEDICION_CLAVE o de VigiaMerma_secretos\\medicion.txt; nunca se muestra.
- La primera llamada (a /salud) se informa aparte: en el plan gratuito, Render duerme el servicio
  tras 15 minutos sin tráfico, y despertarlo tarda decenas de segundos. Para medir un arranque en
  frío real, ejecútenlo fuera del horario del monitor de disponibilidad (09:00 a 22:00).
- Después hace N llamadas seguidas a cada endpoint (por defecto 50; el inicio de sesión, 5, porque
  bcrypt es costoso y cada intento queda en app.registro_acceso) y reporta p50, p95 y máximo.
- Las llamadas reutilizan la conexión (keep-alive), como la app.
"""
from __future__ import annotations

import argparse
import csv
import sys
import time
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

import httpx

sys.path.insert(0, str(Path(__file__).resolve().parent))
from medicion_comun import (API_RENDER, LIMITE_MS, UMBRAL_FRIO_MS, leer_clave, ms,  # noqa: E402
                            resumir)

SKU_CONTROL = "20999999"
ENDPOINTS = [
    ("Estado del servicio", "/salud"),
    ("Listado de riesgo", "/riesgo"),
    ("Listado solo riesgo alto", "/riesgo?nivel=alto"),
    ("Búsqueda de productos", "/productos?q=yogur"),
    ("Detalle de producto", f"/productos/{SKU_CONTROL}"),
    ("Historial de producto", f"/productos/{SKU_CONTROL}/historial"),
    ("Alertas pendientes", "/alertas?estado=pendiente"),
    ("Áreas", "/areas"),
]


def _llamar(cliente: httpx.Client, ruta: str, cabeceras: dict | None = None, **kw) -> tuple[float, int | str]:
    t = time.perf_counter()
    try:
        r = cliente.request(kw.pop("metodo", "GET"), ruta, headers=cabeceras, **kw)
        codigo: int | str = r.status_code
    except httpx.HTTPError as exc:
        codigo = type(exc).__name__
    return (time.perf_counter() - t) * 1000, codigo


def main(argv: list[str] | None = None) -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--api", default=API_RENDER)
    p.add_argument("--usuario", default="medicion")
    p.add_argument("--llamadas", type=int, default=50)
    p.add_argument("--logins", type=int, default=5)
    p.add_argument("--informe", type=Path, help="archivo Markdown con el resultado (y un .csv con los datos crudos)")
    a = p.parse_args(argv)
    clave = leer_clave()
    filas_csv: list[dict] = []
    inicio = datetime.now(ZoneInfo("America/Santiago"))

    with httpx.Client(base_url=a.api, timeout=120) as cliente:
        frio_ms, frio_codigo = _llamar(cliente, "/salud")
        filas_csv.append({"endpoint": "/salud (primera llamada)", "i": 1, "ms": round(frio_ms, 1), "codigo": frio_codigo})
        print(f"Primera llamada a /salud: {ms(frio_ms)} ms (HTTP {frio_codigo})")

        logins = []
        for i in range(1, a.logins + 1):
            t, codigo = _llamar(cliente, "/auth/login", metodo="POST", data={"username": a.usuario, "password": clave})
            filas_csv.append({"endpoint": "/auth/login", "i": i, "ms": round(t, 1), "codigo": codigo})
            logins.append((t, codigo))
        # El token para las consultas se pide aparte, fuera de la medición
        r = cliente.post("/auth/login", data={"username": a.usuario, "password": clave})
        if r.status_code != 200:
            print(f"No se pudo iniciar sesión como {a.usuario} (HTTP {r.status_code})")
            return 1
        cab = {"Authorization": f"Bearer {r.json()['access_token']}"}
        del clave

        resultados = [("Inicio de sesión", "/auth/login",
                       resumir([t for t, c in logins if c == 200], sum(c != 200 for _, c in logins)))]
        for nombre, ruta in ENDPOINTS:
            tiempos, errores = [], 0
            for i in range(1, a.llamadas + 1):
                t, codigo = _llamar(cliente, ruta, cab)
                filas_csv.append({"endpoint": ruta, "i": i, "ms": round(t, 1), "codigo": codigo})
                if codigo == 200:
                    tiempos.append(t)
                else:
                    errores += 1
            resultados.append((nombre, ruta, resumir(tiempos, errores)))
            print(f"  {ruta:<36} p50 {ms(resultados[-1][2]['p50']):>6} ms  p95 {ms(resultados[-1][2]['p95']):>6} ms  "
                  f"errores {errores}")

    frio = frio_ms > UMBRAL_FRIO_MS
    cumplen = all(r["cumple"] for _, _, r in resultados)
    lineas = [
        "# Tiempos de respuesta de la API (RNF-06)", "",
        f"- Fecha: {inicio:%d-%m-%Y %H:%M} (hora de Chile)",
        f"- API: `{a.api}` (Render, plan gratuito) con la base en Supabase",
        f"- Cliente: un PC en Chile, conexión doméstica; llamadas seguidas con conexión reutilizada (keep-alive)",
        f"- Usuario: `{a.usuario}` (operativo con las 9 áreas, para que el listado tenga todos los productos)",
        f"- Llamadas por endpoint: {a.llamadas} (inicio de sesión: {a.logins})",
        f"- Criterio: p95 de las respuestas correctas ≤ {ms(LIMITE_MS)} ms y sin errores", "",
        "## Primera llamada", "",
        f"`GET /salud`: **{ms(frio_ms)} ms** (HTTP {frio_codigo}). "
        + ("El servicio estaba dormido: es el arranque en frío del plan gratuito de Render, que ocurre tras "
           "15 minutos sin tráfico. En horario de atención no debería repetirse, porque el monitor de "
           "disponibilidad consulta /salud cada 10 minutos." if frio else
           f"El servicio ya estaba despierto (menos de {ms(UMBRAL_FRIO_MS)} ms), así que esta medición no incluye "
           "un arranque en frío."), "",
        "## Llamadas con el servicio despierto", "",
        "| Consulta | Endpoint | Llamadas | Errores | Mín. (ms) | p50 (ms) | p95 (ms) | Máx. (ms) | Cumple |",
        "|---|---|---|---|---|---|---|---|---|",
    ]
    lineas += [f"| {n} | `{r}` | {x['n']} | {x['errores']} | {ms(x['min'])} | {ms(x['p50'])} | {ms(x['p95'])} | "
               f"{ms(x['max'])} | {'sí' if x['cumple'] else '**no**'} |" for n, r, x in resultados]
    lineas += ["", f"**Resultado:** {'todas las consultas cumplen' if cumplen else 'hay consultas que no cumplen'} "
               f"el RNF-06 (máximo {LIMITE_MS // 1000} segundos) con el servicio despierto."]
    texto = "\n".join(lineas) + "\n"
    print("\n" + texto)
    if a.informe:
        a.informe.parent.mkdir(parents=True, exist_ok=True)
        a.informe.write_text(texto, encoding="utf-8")
        with open(a.informe.with_suffix(".csv"), "w", newline="", encoding="utf-8") as f:
            w = csv.DictWriter(f, fieldnames=["endpoint", "i", "ms", "codigo"], delimiter=";")
            w.writeheader()
            w.writerows(filas_csv)
        print(f"Informe en {a.informe} (datos crudos en {a.informe.with_suffix('.csv').name})")
    return 0 if cumplen else 1


if __name__ == "__main__":
    raise SystemExit(main())
