"""Prueba de carga simple: N usuarios simultáneos consultando GET /riesgo y GET /alertas.

Uso (desde la raíz del repo, con el Python de api\\.venv):

    api\\.venv\\Scripts\\python.exe herramientas\\prueba_carga.py --informe docs\\evidencias\\no_funcionales\\carga_AAAAMMDD.md

- Por defecto, 20 usuarios durante 2 minutos. Cada uno alterna /riesgo y /alertas?estado=pendiente.
- Escenario de estrés (por defecto): sin pausa entre consultas; mide la capacidad máxima.
- Escenario realista: --pausa-min 5 --pausa-max 15 (pausa aleatoria entre acciones, como alguien
  que lee la pantalla; cada usuario empieza en un momento al azar dentro de la primera pausa).
- Todos usan el token del usuario de medición (un solo inicio de sesión), con su propia conexión.
- Antes de empezar, despierta el servicio con /salud para no medir el arranque en frío.
- Reporta solicitudes por segundo, p50, p95 y p99, errores por tipo y la evolución cada 10 segundos.
Es una prueba de nuestro propio servicio, de 2 minutos: no la ejecuten en un horario de uso real.
"""
from __future__ import annotations

import argparse
import random
import sys
import threading
import time
from collections import Counter
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

import httpx

sys.path.insert(0, str(Path(__file__).resolve().parent))
from medicion_comun import API_RENDER, LIMITE_MS, leer_clave, ms, por_ventana, resumir  # noqa: E402

RUTAS = ["/riesgo", "/alertas?estado=pendiente"]


def main(argv: list[str] | None = None) -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--api", default=API_RENDER)
    p.add_argument("--usuario", default="medicion")
    p.add_argument("--usuarios", type=int, default=20)
    p.add_argument("--segundos", type=int, default=120)
    p.add_argument("--pausa-min", type=float, default=0, help="segundos mínimos entre acciones de un usuario")
    p.add_argument("--pausa-max", type=float, default=0, help="segundos máximos entre acciones de un usuario")
    p.add_argument("--semilla", type=int, default=2026, help="semilla de las pausas (para repetir el escenario)")
    p.add_argument("--informe", type=Path)
    a = p.parse_args(argv)

    with httpx.Client(base_url=a.api, timeout=120) as c:
        t = time.perf_counter()
        c.get("/salud")
        despertar = (time.perf_counter() - t) * 1000
        r = c.post("/auth/login", data={"username": a.usuario, "password": leer_clave()})
    if r.status_code != 200:
        print(f"No se pudo iniciar sesión como {a.usuario} (HTTP {r.status_code})")
        return 1
    cab = {"Authorization": f"Bearer {r.json()['access_token']}"}

    muestras: list[tuple[float, str, float | None, str]] = []   # (segundo, ruta, ms o None, resultado)
    candado = threading.Lock()
    inicio = time.perf_counter()
    fin = inicio + a.segundos

    def usuario(k: int) -> None:
        azar = random.Random(a.semilla * 1000 + k)
        with httpx.Client(base_url=a.api, timeout=30, headers=cab) as cliente:
            i = k
            if a.pausa_max > 0:                      # llegan en momentos distintos
                time.sleep(azar.uniform(0, a.pausa_max))
            while time.perf_counter() < fin:
                ruta = RUTAS[i % len(RUTAS)]
                i += 1
                t0 = time.perf_counter()
                try:
                    resp = cliente.get(ruta)
                    resultado = str(resp.status_code)
                except httpx.HTTPError as exc:
                    resultado = type(exc).__name__
                dur = (time.perf_counter() - t0) * 1000
                with candado:
                    muestras.append((t0 - inicio, ruta, dur if resultado == "200" else None, resultado))
                if a.pausa_max > 0:
                    time.sleep(min(azar.uniform(a.pausa_min, a.pausa_max), max(0.0, fin - time.perf_counter())))

    print(f"{a.usuarios} usuarios durante {a.segundos} s contra {a.api} …")
    fecha = datetime.now(ZoneInfo("America/Santiago"))
    hilos = [threading.Thread(target=usuario, args=(k,)) for k in range(a.usuarios)]
    for h in hilos:
        h.start()
    for h in hilos:
        h.join()
    duracion = time.perf_counter() - inicio

    total = resumir([m for _, _, m, _ in muestras if m is not None], sum(m is None for _, _, m, _ in muestras))
    por_ruta = {ruta: resumir([m for _, r_, m, _ in muestras if r_ == ruta and m is not None],
                              sum(r_ == ruta and m is None for _, r_, m, _ in muestras)) for ruta in RUTAS}
    errores = Counter(res for _, _, m, res in muestras if m is None)
    ventanas = por_ventana([(t, m) for t, _, m, _ in muestras])

    realista = a.pausa_max > 0
    escenario = (f"realista: pausa aleatoria de {a.pausa_min:g} a {a.pausa_max:g} s entre acciones" if realista
                 else "de estrés: consultas continuas, sin pausa")
    lineas = [
        f"# Prueba de carga de la API: escenario {'realista' if realista else 'de estrés'}", "",
        f"- Fecha: {fecha:%d-%m-%Y %H:%M} (hora de Chile)",
        f"- API: `{a.api}` (Render, plan gratuito: 0,1 CPU y 512 MB) con la base en Supabase",
        f"- Carga: **{a.usuarios} usuarios simultáneos durante {a.segundos} s**, cada uno alternando "
        f"`GET /riesgo` y `GET /alertas?estado=pendiente`; escenario {escenario}",
        f"- Usuario: `{a.usuario}` (operativo con las 9 áreas); el servicio se despertó antes de empezar "
        f"(/salud: {ms(despertar)} ms)", "",
        "## Resultado", "",
        f"- Solicitudes: {total['n']} en {duracion:.0f} s (**{total['n'] / duracion:.1f} por segundo**)",
        f"- Errores: {total['errores']}" + (f" ({', '.join(f'{k}: {v}' for k, v in errores.items())})" if errores else ""),
        f"- Contra el RNF-06 (p95 ≤ {LIMITE_MS // 1000} s y sin errores): "
        f"**{'cumple' if total['cumple'] else 'no cumple'}** (p95 {ms(total['p95'])} ms)",
        "",
        "| Endpoint | Solicitudes | Errores | p50 (ms) | p95 (ms) | p99 (ms) | Máx. (ms) |",
        "|---|---|---|---|---|---|---|",
    ]
    lineas += [f"| `{r}` | {x['n']} | {x['errores']} | {ms(x['p50'])} | {ms(x['p95'])} | {ms(x['p99'])} | {ms(x['max'])} |"
               for r, x in por_ruta.items()]
    lineas += [f"| **Total** | {total['n']} | {total['errores']} | {ms(total['p50'])} | {ms(total['p95'])} | "
               f"{ms(total['p99'])} | {ms(total['max'])} |", "",
               "## Evolución cada 10 segundos", "",
               "| Segundos | Solicitudes | Errores | p50 (ms) | p95 (ms) |", "|---|---|---|---|---|"]
    lineas += [f"| {v['desde']:.0f}–{v['hasta']:.0f} | {v['n']} | {v['errores']} | {ms(v['p50'])} | {ms(v['p95'])} |"
               for v in ventanas]
    if not realista:
        lineas += ["", f"Referencia: el RNF-06 pide máximo {LIMITE_MS // 1000} s por consulta en uso normal; este "
                   "escenario es más exigente que el uso real de una sala (consultas continuas, sin pausa) y sirve "
                   "para conocer la capacidad máxima."]
    texto = "\n".join(lineas) + "\n"
    print(texto)
    if a.informe:
        a.informe.parent.mkdir(parents=True, exist_ok=True)
        a.informe.write_text(texto, encoding="utf-8")
        print(f"Informe en {a.informe}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
