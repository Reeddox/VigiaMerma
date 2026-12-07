"""Genera la matriz de trazabilidad: requerimiento → criterio → pruebas → resultado → estado.

Ejecuta las pruebas automáticas de datos/, api/ y app/, registra qué
requerimientos verifica cada prueba y cruza el resultado con el catálogo
docs/trazabilidad/requisitos.json:

- datos/ y api/ (pytest): la marca @pytest.mark.requisito("RF-24", ...).
- app/ (flutter test --machine): los IDs RF-xx o RNF-xx escritos en el nombre
  de la prueba, por ejemplo testWidgets('RF-39: ...'). Solo cuenta el nombre de
  la prueba, no el del grupo que la contiene.

    python herramientas/trazabilidad.py

Para que se ejecuten también las pruebas de integración, defina TEST_DATABASE_URL
(PostgreSQL local con "test" en el nombre de la base). Sin ella, esas pruebas
quedan como "no ejecutadas" en la matriz. Para las pruebas de la app, el comando
flutter debe estar en el PATH.

Resultado:
    docs/trazabilidad/matriz_trazabilidad.md   la matriz para el informe
    docs/trazabilidad/resultados_pruebas.json  evidencia: cada prueba con su resultado
"""
from __future__ import annotations

import json
import os
import platform
import re
import shutil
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
CARPETA_APP = RAIZ / "app"
ICONO = {"passed": "✅", "failed": "❌", "skipped": "⏭️"}
ID_REQUISITO = re.compile(r"\b(RN?F-\d{2})\b")


def requisitos_en(nombre: str) -> list[str]:
    """IDs de requerimiento escritos en el nombre de una prueba, sin repetir."""
    return list(dict.fromkeys(ID_REQUISITO.findall(nombre)))


def leer_eventos_flutter(lineas: list[str]) -> list[dict]:
    """Convierte la salida de `flutter test --machine` en resultados como los de pytest.

    Cada línea es un evento JSON. Se usan:
      suite     → ruta del archivo de pruebas;
      group     → nombre completo de cada grupo, para separarlo del nombre de la prueba;
      testStart → la prueba (nombre completo = grupos + nombre propio);
      testDone  → su resultado. Las pruebas ocultas ("loading …") se omiten.
    """
    suites: dict[int, str] = {}
    grupos: set[str] = set()
    inicios: dict[int, dict] = {}
    resultados = []
    for linea in lineas:
        linea = linea.strip()
        if not linea.startswith("{"):
            continue  # p. ej. "Resolving dependencies..."
        try:
            evento = json.loads(linea)
        except json.JSONDecodeError:
            continue
        tipo = evento.get("type")
        if tipo == "suite":
            ruta = Path(evento["suite"]["path"])
            try:
                ruta = ruta.relative_to(CARPETA_APP)
            except ValueError:
                pass
            suites[evento["suite"]["id"]] = ruta.as_posix()
        elif tipo == "group":
            if evento["group"].get("name"):
                grupos.add(evento["group"]["name"])
        elif tipo == "testStart":
            inicios[evento["test"]["id"]] = evento["test"]
        elif tipo == "testDone" and not evento.get("hidden"):
            prueba = inicios.get(evento["testID"])
            if prueba is None:
                continue
            completo = prueba["name"]
            grupo = max((g for g in grupos if completo.startswith(g + " ")), key=len, default="")
            propio = completo[len(grupo):].strip()
            if evento.get("skipped"):
                resultado = "skipped"
            else:
                resultado = "passed" if evento.get("result") == "success" else "failed"
            resultados.append({
                "prueba": f"{suites.get(prueba['suiteID'], '?')}::{completo}",
                "requisitos": requisitos_en(propio),
                "resultado": resultado,
                "descripcion": "",
                "suite": "app",
            })
    return resultados


def ejecutar_pruebas_app() -> tuple[list[dict], dict]:
    flutter = shutil.which("flutter")
    if flutter is None:
        print("  ADVERTENCIA: no se encontró el comando flutter; las pruebas de la app no se ejecutan.")
        return [], {"codigo_salida": None}
    proceso = subprocess.run([flutter, "test", "--machine"], cwd=CARPETA_APP,
                             capture_output=True, encoding="utf-8", errors="replace")
    pruebas = leer_eventos_flutter(proceso.stdout.splitlines())
    conteo = defaultdict(int)
    for p in pruebas:
        conteo[p["resultado"]] += 1
    return pruebas, {"codigo_salida": proceso.returncode, **conteo}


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
    pruebas_app, resumen["app"] = ejecutar_pruebas_app()
    resultados.extend(pruebas_app)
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
    # Pruebas hechas a mano (p. ej. en un teléfono real); una puede cubrir varios requerimientos
    manuales_por_req: dict[str, list[dict]] = defaultdict(list)
    for m in catalogo.get("verificaciones_manuales", []):
        for r in m["requisitos"]:
            manuales_por_req[r].append(m)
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
        manuales = manuales_por_req.get(req["id"], [])
        if manuales:
            fechas = list(dict.fromkeys(m["fecha"] for m in manuales))
            e += " · 📱 Verificado a mano el " + ", ".join(fechas)
        out.append(f"| {req['id']} | {req['requerimiento']} | {req['criterio']} | {req['sprint']} | "
                   f"{len(pruebas)} | {resultado} | {e} | {req['valida']} |")

    out += ["", "Resumen: " + " · ".join(f"{k} {v}" for k, v in conteo_estados.items()), "",
            "Leyenda: ✅ verificado con pruebas automáticas · 🟡 parcial (falta un componente) · "
            "⏳ pendiente · 🔎 requiere verificación manual o con usuarios · ❌ con fallas · "
            "📱 verificación manual registrada (ver el detalle).",
            "", "La columna **Valida** indica quién debe aprobar el incremento según la planificación de Sprints. "
            "Una prueba automática demuestra que el sistema cumple el criterio con los datos de prueba; "
            "la validación con la tienda sigue siendo necesaria.", "", "## Detalle de pruebas por requerimiento", ""]
    for req in catalogo["requisitos"]:
        pruebas = por_req.get(req["id"], [])
        manuales = manuales_por_req.get(req["id"], [])
        if not pruebas and not manuales:
            continue
        out.append(f"### {req['id']} · {req['requerimiento']}")
        out.append("")
        for p in sorted(pruebas, key=lambda x: x["prueba"]):
            nombre = p["prueba"].split("::", 1)[1]
            archivo = p["prueba"].split("::", 1)[0]
            detalle = f" — {p['descripcion']}" if p["descripcion"] else ""
            out.append(f"- {ICONO.get(p['resultado'], '?')} `{p['suite']}/{archivo}` · `{nombre}`{detalle}")
        for m in manuales:
            out += ["", f"**Verificación manual del {m['fecha']}: {m['nombre']}.** {m['entorno']}.", "",
                    "| Caso | Resultado | Evidencia |", "|---|---|---|"]
            for c in m["casos"]:
                # Las rutas del catálogo son desde la raíz del repositorio; la matriz está en docs/trazabilidad/
                enlaces = ", ".join(f"[{Path(e).name}](../../{e})" for e in c.get("evidencia", [])) or "—"
                out.append(f"| {c['caso']} | {c['resultado']} | {enlaces} |")
        out.append("")
    return "\n".join(out) + "\n"


def main() -> int:
    catalogo = json.loads((CARPETA / "requisitos.json").read_text(encoding="utf-8"))
    print("Ejecutando pruebas de datos/, api/ y app/ …")
    resultados, resumen = ejecutar_pruebas()
    for suite, s in resumen.items():
        print(f"  {suite}: aprobadas {s.get('passed', 0)}, fallidas {s.get('failed', 0)}, "
              f"no ejecutadas {s.get('skipped', 0)}")
    sin_requisito = [p["prueba"] for p in resultados if not p["requisitos"]]
    desconocidos = {r for p in resultados for r in p["requisitos"]} - {r["id"] for r in catalogo["requisitos"]}
    if desconocidos:
        print(f"  ADVERTENCIA: pruebas marcadas con requerimientos que no están en el catálogo: {sorted(desconocidos)}")
    ids = {r["id"] for r in catalogo["requisitos"]}
    for m in catalogo.get("verificaciones_manuales", []):
        if sobrantes := sorted(set(m["requisitos"]) - ids):
            print(f"  ADVERTENCIA: la verificación manual «{m['nombre']}» cita requerimientos que no existen: {sobrantes}")
        faltan = [e for c in m["casos"] for e in c.get("evidencia", []) if not (RAIZ / e).is_file()]
        if faltan:
            print(f"  ADVERTENCIA: faltan capturas de «{m['nombre']}»: {faltan}")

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
