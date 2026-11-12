"""Genera la matriz de trazabilidad: requerimiento → criterio → pruebas → resultado → estado.

Ejecuta las pruebas automáticas de datos/ y api/, registra qué requerimientos
verifica cada prueba (marca @pytest.mark.requisito) y cruza el resultado con el
catálogo docs/trazabilidad/requisitos.json.

    python herramientas/trazabilidad.py

Para que se ejecuten también las pruebas de integración, defina TEST_DATABASE_URL
(PostgreSQL local con "test" en el nombre de la base). Sin ella, esas pruebas
quedan como "no ejecutadas" en la matriz.

Resultado:
    docs/trazabilidad/matriz_trazabilidad.md   la matriz para el informe
    docs/trazabilidad/resultados_pruebas.json  evidencia: cada prueba con su resultado
"""
from __future__ import annotations

import json
import os
import platform
import subprocess
import sys
import tempfile
from collections import defaultdict
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

RAIZ = Path(__file__).resolve().parents[1]
CARPETA = RAIZ / "docs" / "trazabilidad"
SUITES = {"datos": RAIZ / "datos", "api": RAIZ / "api"}
ICONO = {"passed": "✅", "failed": "❌", "skipped": "⏭️"}


def ejecutar_pruebas() -> tuple[list[dict], dict]:
    resultados, resumen = [], {}
    for suite, carpeta in SUITES.items():
        with tempfile.NamedTemporaryFile(suffix=".json", delete=False) as tmp:
            salida = tmp.name
        entorno = {**os.environ, "TRAZABILIDAD_JSON": salida}
        proceso = subprocess.run([sys.executable, "-m", "pytest", "-p", "no:cacheprovider", "-q"],
                                 cwd=carpeta, env=entorno, capture_output=True, text=True)
        try:
            pruebas = json.loads(Path(salida).read_text(encoding="utf-8") or "[]")
        except FileNotFoundError:
            pruebas = []  # la suite se omitió completa (por ejemplo, sin base de pruebas)
        finally:
            Path(salida).unlink(missing_ok=True)
        for p in pruebas:
            p["suite"] = suite
        resultados.extend(pruebas)
        conteo = defaultdict(int)
        for p in pruebas:
            conteo[p["resultado"]] += 1
        resumen[suite] = {"codigo_salida": proceso.returncode, **conteo}
    return resultados, resumen


def estado(req: dict, pruebas: list[dict], componentes: dict) -> str:
    pendientes = [componentes[c]["nombre"] for c in req["componentes"] if componentes[c]["estado"] != "implementado"]
    ejecutadas = [p for p in pruebas if p["resultado"] != "skipped"]
    if any(p["resultado"] == "failed" for p in pruebas):
        return "❌ Con pruebas fallidas"
    if not pruebas:
        return f"⏳ Pendiente: {', '.join(pendientes)}" if pendientes else "🔎 Requiere verificación manual"
    if not ejecutadas:
        return "⏭️ Pruebas no ejecutadas (falta base de pruebas)"
    if pendientes:
        return f"🟡 Parcial: verificado lo implementado; pendiente {', '.join(pendientes)}"
    return "✅ Verificado (pruebas automáticas)"


def generar_matriz(catalogo: dict, resultados: list[dict], resumen: dict) -> str:
    por_req: dict[str, list[dict]] = defaultdict(list)
    for p in resultados:
        for r in p["requisitos"]:
            por_req[r].append(p)
    componentes = catalogo["componentes"]
    ahora = datetime.now(ZoneInfo("America/Santiago"))
    total = defaultdict(int)
    for s in resumen.values():
        for k in ("passed", "failed", "skipped"):
            total[k] += s.get(k, 0)

    out = ["# Matriz de trazabilidad", "",
           f"Generada el {ahora:%d-%m-%Y %H:%M} (hora de Chile) con `python herramientas/trazabilidad.py`. "
           f"Python {platform.python_version()}.", "",
           f"**Pruebas ejecutadas:** {total['passed'] + total['failed']} · "
           f"aprobadas {total['passed']} · fallidas {total['failed']} · no ejecutadas {total['skipped']}", "",
           "| Suite | Aprobadas | Fallidas | No ejecutadas |", "|---|---|---|---|"]
    for suite, s in resumen.items():
        out.append(f"| `{suite}` | {s.get('passed', 0)} | {s.get('failed', 0)} | {s.get('skipped', 0)} |")
    out += ["", "## Estado de los componentes", "", "| Componente | Estado |", "|---|---|"]
    for c in componentes.values():
        out.append(f"| {c['nombre']} | {'Implementado' if c['estado'] == 'implementado' else 'Pendiente'} |")

    out += ["", "## Matriz", "",
            "| ID | Requerimiento | Criterio de aceptación | Sprint | Pruebas | Resultado | Estado | Valida |",
            "|---|---|---|---|---|---|---|---|"]
    conteo_estados = defaultdict(int)
    for req in catalogo["requisitos"]:
        pruebas = por_req.get(req["id"], [])
        aprobadas = sum(p["resultado"] == "passed" for p in pruebas)
        ejecutadas = sum(p["resultado"] != "skipped" for p in pruebas)
        resultado = f"{aprobadas}/{ejecutadas} ✅" if ejecutadas and aprobadas == ejecutadas else \
            (f"{aprobadas}/{ejecutadas}" if ejecutadas else "—")
        e = estado(req, pruebas, componentes)
        conteo_estados[e.split(" ")[0]] += 1
        out.append(f"| {req['id']} | {req['requerimiento']} | {req['criterio']} | {req['sprint']} | "
                   f"{len(pruebas)} | {resultado} | {e} | {req['valida']} |")

    out += ["", "Resumen: " + " · ".join(f"{k} {v}" for k, v in conteo_estados.items()), "",
            "Leyenda: ✅ verificado con pruebas automáticas · 🟡 parcial (falta un componente) · "
            "⏳ pendiente · 🔎 requiere verificación manual o con usuarios · ❌ con fallas.",
            "", "La columna **Valida** indica quién debe aprobar el incremento según la planificación de Sprints. "
            "Una prueba automática demuestra que el sistema cumple el criterio con los datos de prueba; "
            "la validación con la tienda sigue siendo necesaria.", "", "## Detalle de pruebas por requerimiento", ""]
    for req in catalogo["requisitos"]:
        pruebas = por_req.get(req["id"], [])
        if not pruebas:
            continue
        out.append(f"### {req['id']} · {req['requerimiento']}")
        out.append("")
        for p in sorted(pruebas, key=lambda x: x["prueba"]):
            nombre = p["prueba"].split("::", 1)[1]
            archivo = p["prueba"].split("::", 1)[0]
            detalle = f" — {p['descripcion']}" if p["descripcion"] else ""
            out.append(f"- {ICONO.get(p['resultado'], '?')} `{p['suite']}/{archivo}` · `{nombre}`{detalle}")
        out.append("")
    return "\n".join(out) + "\n"


def main() -> int:
    catalogo = json.loads((CARPETA / "requisitos.json").read_text(encoding="utf-8"))
    print("Ejecutando pruebas de datos/ y api/ …")
    resultados, resumen = ejecutar_pruebas()
    for suite, s in resumen.items():
        print(f"  {suite}: aprobadas {s.get('passed', 0)}, fallidas {s.get('failed', 0)}, "
              f"no ejecutadas {s.get('skipped', 0)}")
    sin_requisito = [p["prueba"] for p in resultados if not p["requisitos"]]
    desconocidos = {r for p in resultados for r in p["requisitos"]} - {r["id"] for r in catalogo["requisitos"]}
    if desconocidos:
        print(f"  ADVERTENCIA: pruebas marcadas con requerimientos que no están en el catálogo: {sorted(desconocidos)}")

    (CARPETA / "matriz_trazabilidad.md").write_text(generar_matriz(catalogo, resultados, resumen), encoding="utf-8")
    evidencia = {"generado": datetime.now(ZoneInfo("America/Santiago")).isoformat(timespec="seconds"),
                 "python": platform.python_version(), "resumen": resumen,
                 "pruebas_de_soporte_sin_requerimiento": len(sin_requisito), "pruebas": resultados}
    (CARPETA / "resultados_pruebas.json").write_text(json.dumps(evidencia, ensure_ascii=False, indent=1),
                                                      encoding="utf-8")
    print(f"Matriz escrita en {CARPETA / 'matriz_trazabilidad.md'}")
    return 0 if all(s["codigo_salida"] in (0, 5) for s in resumen.values()) else 1


if __name__ == "__main__":
    raise SystemExit(main())
