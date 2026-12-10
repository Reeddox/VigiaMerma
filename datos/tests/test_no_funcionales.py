"""Pruebas no funcionales: medición de tiempos (RNF-06) y monitor de disponibilidad (RNF-07).

Las herramientas de medición están en herramientas/ (las ejecuta el equipo contra Render); aquí se
prueban sus cálculos, el flujo de GitHub Actions (como texto) y el esquema monitoreo."""
import re
import sys
from datetime import date, datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

import psycopg
import pytest

from merma_etl import operacion as op
from merma_etl.db import aplicar_esquema, eliminar_esquema, reiniciar_dw

RAIZ = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(RAIZ / "herramientas"))
import medicion_comun as mc  # noqa: E402

CHILE = ZoneInfo("America/Santiago")
DIA = date(2026, 12, 10)


def _a(h: int, m: int, d: date = DIA) -> datetime:
    return datetime(d.year, d.month, d.day, h, m, tzinfo=CHILE)


# ------------------------------------------------------------------ medición de tiempos (RNF-06)

@pytest.mark.requisito("RNF-06")
def test_percentiles_y_resumen():  # RNF-06
    tiempos = [float(x) for x in range(1, 101)]          # 1..100 ms
    assert mc.percentil(tiempos, 50) == pytest.approx(50.5)
    assert mc.percentil(tiempos, 95) == pytest.approx(95.05)
    assert mc.percentil([], 95) is None and mc.percentil([7.0], 95) == 7.0
    r = mc.resumir(tiempos)
    assert (r["n"], r["errores"], r["min"], r["max"], r["cumple"]) == (100, 0, 1, 100, True)
    # Cumple solo con p95 ≤ 3 s y sin errores
    assert mc.resumir([100.0] * 94 + [3500.0] * 6)["cumple"] is False
    assert mc.resumir([100.0] * 10, errores=1)["cumple"] is False
    assert mc.resumir([], errores=3)["cumple"] is False


@pytest.mark.requisito("RNF-06")
def test_evolucion_por_ventana():  # RNF-06
    muestras = [(0.5, 100.0), (3.0, None), (9.9, 300.0), (10.0, 200.0), (25.0, 50.0)]
    v = mc.por_ventana(muestras)
    assert [(x["desde"], x["n"], x["errores"]) for x in v] == [(0, 3, 1), (10, 1, 0), (20, 1, 0)]
    assert v[0]["p50"] == 200.0


def test_formato_y_clave(tmp_path, monkeypatch):
    assert mc.ms(1234.5) == "1.234" and mc.ms(None) == "—"
    archivo = tmp_path / "clave.txt"
    archivo.write_text("abc123\r\n", encoding="utf-16")            # como la escribe PowerShell
    monkeypatch.delenv("MEDICION_CLAVE", raising=False)
    assert mc.leer_clave(archivo) == "abc123"
    archivo.write_text("xyz789", encoding="utf-8")
    assert mc.leer_clave(archivo) == "xyz789"
    monkeypatch.setenv("MEDICION_CLAVE", "de-la-variable")
    assert mc.leer_clave(archivo) == "de-la-variable"


def test_evaluar_preflight_cors():
    web = "https://web.ejemplo.cl"
    assert mc.evaluar_preflight(200, {"Access-Control-Allow-Origin": web}, web)
    assert not mc.evaluar_preflight(400, {}, web)                                   # rechazado (Starlette)
    assert not mc.evaluar_preflight(200, {"access-control-allow-origin": "https://otra.cl"}, web)


# ------------------------------------------------------------------ disponibilidad (RNF-07)

@pytest.mark.requisito("RNF-07")
def test_disponibilidad_cuenta_solo_las_verificaciones_hechas():  # RNF-07
    """Cada 10 minutos de 09:00 a 21:50 (cron-job.org) son 78 verificaciones; una caída baja el
    porcentaje, pero un hueco del monitor no."""
    momentos = [_a(9, 0) + timedelta(minutes=10 * k) for k in range(78)]
    assert momentos[-1] == _a(21, 50)
    # Hueco: el monitor no corrió de 12:10 a 13:00 (5 verificaciones menos); una caída a las 15:00
    hechas = [(m, 503 if m == _a(15, 0) else 200) for m in momentos if not (_a(12, 10) <= m <= _a(12, 50))]
    hechas += [(_a(8, 50), 200), (_a(22, 0), 500), (_a(22, 10), 500)]  # fuera de horario: no cuentan
    [dia] = op.resumir_disponibilidad(hechas, DIA, DIA, ahora=_a(23, 0))
    assert dia.esperadas == 78
    assert (dia.verificaciones, dia.operativas) == (73, 72)
    assert dia.porcentaje == pytest.approx(98.63)
    assert dia.caidas == [_a(15, 0)]
    assert [(h.desde, h.hasta, h.minutos) for h in dia.huecos] == [(_a(12, 0), _a(13, 0), 60)]


@pytest.mark.requisito("RNF-07")
def test_la_verificacion_de_las_21_50_cuenta_aunque_se_atrase():  # RNF-07
    """El flujo corre unos segundos o minutos después del llamado: cada verificación sigue en su turno."""
    hechas = [(_a(9, 0) + timedelta(minutes=10 * k, seconds=40), 200) for k in range(77)]
    hechas.append((_a(21, 56), 200))                                  # la de las 21:50, 6 minutos tarde
    [dia] = op.resumir_disponibilidad(hechas, DIA, DIA, ahora=_a(23, 0))
    assert (dia.esperadas, dia.verificaciones, dia.operativas) == (78, 78, 78)
    assert dia.porcentaje == 100 and dia.huecos == []


@pytest.mark.requisito("RNF-07")
def test_huecos_al_inicio_y_al_cierre_y_dia_en_curso():  # RNF-07
    hechas = [(_a(9, 40), 200), (_a(9, 50), 200), (_a(21, 30), 200)]
    [dia] = op.resumir_disponibilidad(hechas, DIA, DIA, ahora=_a(23, 0))
    assert [(h.desde.time().isoformat("minutes"), h.hasta.time().isoformat("minutes")) for h in dia.huecos] == \
        [("09:00", "09:40"), ("09:50", "21:30"), ("21:30", "22:00")]
    # Día en curso: el horario se corta en "ahora"; un día que aún no empieza no aparece
    dias = op.resumir_disponibilidad(hechas, DIA, DIA + timedelta(days=1), ahora=_a(10, 0))
    assert len(dias) == 1 and [(h.desde, h.hasta) for h in dias[0].huecos] == [(_a(9, 0), _a(9, 40))]
    # Sin verificaciones: 0 de 0, sin porcentaje
    [vacio] = op.resumir_disponibilidad([], DIA, DIA, ahora=_a(23, 0))
    assert vacio.porcentaje is None and vacio.huecos[0].minutos == 13 * 60


@pytest.mark.requisito("RNF-07")
def test_informe_de_disponibilidad():  # RNF-07
    hechas = [(_a(9, 0) + timedelta(minutes=10 * k), 200) for k in range(78)]
    hechas[10] = (hechas[10][0], None)                                # una sin respuesta
    texto = op.informe_disponibilidad(op.resumir_disponibilidad(hechas, DIA, DIA, ahora=_a(23, 0)))
    assert "77 de 78 verificaciones operativas (98,72 %) → cumple el RNF-07" in texto
    assert "Horario de verificación: 09:00 a 21:50 (hora de Chile), cada 10 minutos: 78 verificaciones" in texto
    assert "(de 78 esperadas)" in texto
    assert "cron-job.org" in texto and "GitHub no ejecutó" not in texto
    assert "10-12-2026 10:40" in texto and "## Huecos del monitor" in texto and "Ninguno." in texto


def _flujo() -> str:
    return (RAIZ / ".github" / "workflows" / "disponibilidad.yml").read_text(encoding="utf-8")


@pytest.mark.requisito("RNF-07")
def test_flujo_de_disponibilidad():  # RNF-07
    f = _flujo()
    # Lo dispara cron-job.org (*/10 9-21 en hora de Chile) por workflow_dispatch, sin schedule
    assert not re.search(r"^\s*(schedule|- cron):", f, re.M) and "*/10 9-21 * * *" in f
    # Sin inputs consulta solo en horario de atención; fuera_de_horario es opcional y parte en false
    assert re.search(r"fuera_de_horario:\n(?:\s+.*\n)*?\s+default: false", f)
    assert "TZ=America/Santiago" in f and "-ge 900" in f and "-lt 2200" in f
    assert "workflow_dispatch:" in f and "concurrency:" in f and "timeout-minutes: 5" in f
    assert "INSERT INTO monitoreo.verificacion_salud" in f and "secrets.DATABASE_URL" in f
    assert "--max-time 60" in f and "/salud" in f
    assert "upload-artifact" not in f and not re.search(r"echo[^\n]*DATABASE_URL\"?\s*$", f, re.M)


# ------------------------------------------------------------------ esquema monitoreo

@pytest.mark.integracion
@pytest.mark.requisito("RNF-07")
def test_esquema_monitoreo_y_vista(url_bd):  # RNF-07
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    with psycopg.connect(url_bd) as c:
        filas = [(_a(9, 0), 200, 400), (_a(9, 10), 200, 350), (_a(9, 20), None, 60000),
                 (_a(9, 30), 503, 120), (_a(23, 0), 200, 100)]           # la última, fuera de horario
        c.cursor().executemany("""INSERT INTO monitoreo.verificacion_salud (verificado_en, codigo_http, milisegundos)
                         VALUES (%s, %s, %s)""", filas)
        c.commit()
        assert c.execute("SELECT count(*) FILTER (WHERE operativo) FROM monitoreo.verificacion_salud").fetchone()[0] == 3
        fecha, n, ok, pct = c.execute("SELECT fecha, verificaciones, operativas, porcentaje "
                                      "FROM monitoreo.v_disponibilidad_diaria").fetchone()
        assert (fecha, n, ok, float(pct)) == (DIA, 4, 2, 50.0)
        with pytest.raises(psycopg.errors.CheckViolation):
            c.execute("INSERT INTO monitoreo.verificacion_salud (verificado_en, codigo_http) VALUES (now(), 42)")
        c.rollback()
    leidas = op.leer_verificaciones(url_bd, DIA, DIA)
    assert len(leidas) == 5 and leidas[2][1] is None
    # reiniciar-dw no toca las verificaciones; eliminar_esquema (solo pruebas) sí borra el esquema
    reiniciar_dw(url_bd)
    with psycopg.connect(url_bd) as c:
        assert c.execute("SELECT count(*) FROM monitoreo.verificacion_salud").fetchone()[0] == 5
    eliminar_esquema(url_bd)
    with psycopg.connect(url_bd) as c:
        assert c.execute("SELECT to_regnamespace('monitoreo')").fetchone()[0] is None
    aplicar_esquema(url_bd)
