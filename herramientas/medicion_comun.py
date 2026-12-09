"""Funciones comunes de las pruebas no funcionales (RNF-06 y CORS), sin dependencias externas.

Las usan medir_tiempos.py, prueba_carga.py y verificar_cors.py; las prueba datos/tests/test_no_funcionales.py.
"""
from __future__ import annotations

import math
import os
from pathlib import Path

API_RENDER = "https://vigiamerma-api.onrender.com"
LIMITE_MS = 3000                      # RNF-06: las consultas habituales responden en máximo 3 segundos
UMBRAL_FRIO_MS = 5000                 # una primera llamada más lenta que esto indica que Render estaba dormido
CLAVE_MEDICION = Path(r"C:\Users\elpav\Documents\VigiaMerma_secretos\medicion.txt")


def percentil(valores: list[float], p: float) -> float | None:
    """Percentil p (0-100) con interpolación lineal, como numpy.percentile por defecto."""
    if not valores:
        return None
    v = sorted(valores)
    k = (len(v) - 1) * p / 100
    bajo, alto = math.floor(k), math.ceil(k)
    return v[bajo] + (v[alto] - v[bajo]) * (k - bajo)


def resumir(tiempos_ms: list[float], errores: int = 0) -> dict:
    """Resumen de una serie de tiempos (solo los de respuestas correctas) y su cantidad de errores."""
    return {
        "n": len(tiempos_ms) + errores, "correctas": len(tiempos_ms), "errores": errores,
        "min": min(tiempos_ms) if tiempos_ms else None,
        "p50": percentil(tiempos_ms, 50), "p95": percentil(tiempos_ms, 95), "p99": percentil(tiempos_ms, 99),
        "max": max(tiempos_ms) if tiempos_ms else None,
        "cumple": bool(tiempos_ms) and errores == 0 and percentil(tiempos_ms, 95) <= LIMITE_MS,
    }


def por_ventana(muestras: list[tuple[float, float | None]], segundos: float = 10) -> list[dict]:
    """Agrupa (segundo relativo, ms o None si falló) en ventanas de `segundos`."""
    ventanas: dict[int, list] = {}
    for t, ms in muestras:
        ventanas.setdefault(int(t // segundos), []).append(ms)
    filas = []
    for k in sorted(ventanas):
        ok = [m for m in ventanas[k] if m is not None]
        filas.append({"desde": k * segundos, "hasta": (k + 1) * segundos, "n": len(ventanas[k]),
                      "errores": len(ventanas[k]) - len(ok), "p50": percentil(ok, 50), "p95": percentil(ok, 95)})
    return filas


def leer_clave(ruta: Path = CLAVE_MEDICION, variable: str = "MEDICION_CLAVE") -> str:
    """La clave del usuario de medición: de la variable de entorno o del archivo de secretos
    (detecta UTF-16 si lo escribió PowerShell). Nunca se imprime."""
    if os.getenv(variable):
        return os.environ[variable]
    b = Path(ruta).read_bytes()
    cod = "utf-16" if b[:2] in (b"\xff\xfe", b"\xfe\xff") else "utf-8-sig"
    return b.decode(cod).strip("\r\n ")


def ms(valor: float | None) -> str:
    """Milisegundos para una tabla: 1234.5 → '1.235' (sin decimales, separador de miles chileno)."""
    return "—" if valor is None else f"{valor:,.0f}".replace(",", ".")


def evaluar_preflight(codigo: int, cabeceras: dict[str, str], origen: str) -> bool:
    """¿El preflight CORS permite ese origen? (respuesta 2xx que devuelve el mismo origen)."""
    permitido = {k.lower(): v for k, v in cabeceras.items()}.get("access-control-allow-origin")
    return 200 <= codigo < 300 and permitido in (origen, "*")
