"""Operación: flujos de GitHub Actions (RF-13, RNF-10), restauración de respaldos y recarga.

Los flujos se revisan como texto (no hay un intérprete de YAML entre las dependencias)."""
import os
import re
import shutil
import subprocess
from pathlib import Path

import psycopg
import pytest

from merma_etl import operacion
from merma_etl.db import aplicar_esquema, eliminar_esquema

FLUJOS = Path(__file__).resolve().parents[2] / ".github" / "workflows"


def _flujo(nombre: str) -> str:
    return (FLUJOS / nombre).read_text(encoding="utf-8")


PROGRAMADOS = ("etl_diario.yml", "respaldo.yml", "disponibilidad.yml")


def _disparadores(texto: str) -> list[str]:
    """Eventos de primer nivel del bloque on: del flujo."""
    bloque = re.search(r"^on:\n((?:[ \t]+.*\n|\n)*)", texto, re.M).group(1)
    return re.findall(r"^  (\w+):", bloque, re.M)


# ------------------------------------------------------------------ flujos

@pytest.mark.requisito("RF-13", "RNF-07", "RNF-10")
@pytest.mark.parametrize("nombre", PROGRAMADOS)
def test_flujos_por_workflow_dispatch_sin_schedule(nombre):  # RF-13, RNF-07, RNF-10
    """Los schedule de GitHub no se activan en el repo: cron-job.org dispara workflow_dispatch sin inputs."""
    f = _flujo(nombre)
    assert _disparadores(f) == ["workflow_dispatch"]
    assert not re.search(r"^\s*(schedule|- cron):", f, re.M) and "github.event_name" not in f
    # Ningún input obligatorio: el llamado de cron-job.org no manda inputs
    assert "required: true" not in f
    assert "programador_externo.md" in f


@pytest.mark.requisito("RF-13")
def test_etl_diario_sin_inputs_hace_la_carga_diaria():  # RF-13
    f = _flujo("etl_diario.yml")
    assert "actions/checkout@v7" in f and "actions/setup-python@v7" in f   # acciones con Node 24
    # Sin inputs notifica (vacío o el default true); solo un false explícito lo desactiva
    assert "NOTIFICAR: ${{ format('{0}', inputs.notificar) != 'false' }}" in f
    assert re.search(r"notificar:\n(?:\s+.*\n)*?\s+default: true", f)
    assert "ZONA_HORARIA: America/Santiago" in f          # "ayer" en hora de Chile
    assert "python -m merma_etl ponerse-al-dia $opciones" in f
    assert 'opciones="--origen programada"' in f
    assert "--sin-notificaciones" in f                    # a mano se puede cargar sin avisar
    assert "secrets.DATABASE_URL" in f and "secrets.FIREBASE_CREDENCIALES_JSON" in f
    assert "concurrency:" in f                            # dos ejecuciones nunca se cruzan
    # La clave se escribe en un archivo temporal y se borra siempre
    assert '"$RUNNER_TEMP/firebase.json"' in f and "if: always()" in f


@pytest.mark.requisito("RF-13")
def test_etl_diario_no_sube_archivos():  # RF-13
    """Los archivos generados tienen SKU reales: nunca se suben como artefactos."""
    f = _flujo("etl_diario.yml")
    assert "upload-artifact" not in f and "cache-dependency-path: datos/requirements.txt" in f


@pytest.mark.requisito("RNF-10")
def test_respaldo_despues_del_etl_cifrado_y_por_7_dias():  # RNF-10
    f = _flujo("respaldo.yml")
    assert "07:47" in f and "06:23" in f                  # después del ETL: nunca coinciden
    assert "actions/upload-artifact@v7" in f
    assert "secrets.RESPALDO_CLAVE" in f and "--symmetric --cipher-algo AES256" in f
    assert "retention-days: 7" in f
    # Mismo cliente que el servidor y los cuatro esquemas del sistema, incluido simulacion
    assert 'postgresql-client-$MAYOR' in f and "server_version_num" in f
    for esquema in operacion.ESQUEMAS:
        assert f"--schema={esquema}" in f
    # Solo se sube el archivo cifrado y los conteos
    assert re.search(r"\| gpg .*--output", f, re.S) and ".dump.gpg" in f


def test_los_conteos_del_flujo_son_los_del_script():
    """conteos.txt del artefacto debe poder compararse con la restauración: misma forma de contar."""
    flujo = _flujo("respaldo.yml")
    for parte in ["query_to_xml(format('SELECT count(*) AS n FROM %I.%I', n.nspname, c.relname)",
                  "c.relkind = 'r'", "-XAt -F ';'"]:
        assert parte in flujo, parte
    assert "query_to_xml(format('SELECT count(*) AS n FROM %%I.%%I', n.nspname, c.relname)" in         operacion.SQL_CONTEOS
    assert "n.nspname IN ('staging', 'dw', 'app', 'simulacion', 'monitoreo')" in flujo


# ------------------------------------------------------------------ funciones puras

@pytest.mark.parametrize("url, local", [
    ("postgresql://postgres:x@localhost:5432/merma", True),
    ("postgresql://postgres:x@127.0.0.1/merma", True),
    ("postgresql://postgres.ref:x@aws-1-sa-east-1.pooler.supabase.com:5432/postgres", False),
])
def test_es_local(url, local):
    assert operacion.es_local(url) is local
    assert "x@" not in operacion.describir_url(url)          # nunca muestra la contraseña


def test_comparar_conteos():
    texto = "dw.hechos_ventas;10\ndw.dim_producto;3\napp.usuario;2\n"
    esperados = operacion.leer_conteos(texto)
    assert esperados == {"dw.hechos_ventas": 10, "dw.dim_producto": 3, "app.usuario": 2}
    obtenidos = {"dw.hechos_ventas": 10, "dw.dim_producto": 4, "app.usuario": 5}
    assert operacion.comparar_conteos(esperados, obtenidos) == [("app.usuario", 2, 5), ("dw.dim_producto", 3, 4)]
    # Al comparar dos recargas, los usuarios no cuentan
    assert operacion.comparar_conteos(esperados, obtenidos, operacion.TABLAS_COMPARABLES) == \
        [("dw.dim_producto", 3, 4)]


def test_restaurar_se_niega_fuera_de_localhost(tmp_path):
    with pytest.raises(PermissionError, match="no es local"):
        operacion.restaurar(tmp_path / "x.dump", "postgresql://u:c@db.ejemplo.cl:5432/postgres")


@pytest.mark.requisito("RNF-10")
def test_pasos_de_la_recarga_en_orden_y_sin_notificaciones(tmp_path):  # RNF-10
    pasos = operacion.pasos_recarga(tmp_path / "seleccion_productos.xlsx", tmp_path / "entrada")
    titulos = [p.titulo for p in pasos]
    assert titulos[0] == "Respaldo previo" and titulos[-1].startswith("Comparar")
    comandos = [p.comando[0] for p in pasos if p.comando]
    assert comandos == ["esquema", "reiniciar-dw", "generar-mixto", "cargar", "registrar-simulacion",
                        "ponerse-al-dia"]
    for p in pasos:
        if p.comando and p.comando[0] in ("cargar", "ponerse-al-dia"):
            assert "--sin-notificaciones" in p.comando
    entorno = operacion.entorno_recarga("postgresql://u:c@localhost/merma")
    assert entorno["FIREBASE_CREDENCIALES"] == "" and entorno["DATABASE_URL"].endswith("/merma")


# ------------------------------------------------------------------ respaldo y restauración reales

def _herramientas_disponibles() -> bool:
    try:
        for h in ("pg_dump", "pg_restore", "gpg"):
            operacion.buscar_herramienta(h)
        return True
    except FileNotFoundError:
        return False


@pytest.mark.integracion
@pytest.mark.requisito("RNF-10")
@pytest.mark.skipif(not _herramientas_disponibles(), reason="requiere pg_dump, pg_restore y gpg")
def test_respaldo_cifrado_se_restaura_con_los_mismos_conteos(url_bd, datos_prueba, tmp_path):  # RNF-10
    from merma_etl.pipeline import ejecutar_etl

    from .conftest import HOY

    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    ejecutar_etl(url_bd, datos_prueba[0], hoy=HOY, notificar=False)
    if operacion._version(operacion.buscar_herramienta("pg_dump"))[0] < operacion.version_servidor(url_bd):
        pytest.skip("pg_dump más antiguo que el servidor de pruebas")

    # Como el flujo: pg_dump y gpg con la clave
    dump = operacion.respaldar(url_bd, tmp_path / "respaldo.dump")
    cifrado = tmp_path / "respaldo.dump.gpg"
    subprocess.run([str(operacion.buscar_herramienta("gpg")), "--batch", "--yes", "--pinentry-mode", "loopback",
                    "--symmetric", "--cipher-algo", "AES256", "--passphrase-fd", "0", "--output", str(cifrado),
                    str(dump)], input=b"clave-de-prueba", check=True, capture_output=True)
    esperados = operacion.contar_tablas(url_bd)

    base = psycopg.conninfo.conninfo_to_dict(url_bd)["dbname"] + "_restaurada"   # también contiene "test"
    destino = operacion.con_base(url_bd, base)
    r = operacion.restaurar(cifrado, destino, "clave-de-prueba", reemplazar=True, conteos_esperados=esperados)
    try:
        assert r.diferencias == []
        assert r.conteos["dw.hechos_ventas"] > 0 and r.total_segundos < 24 * 3600
        assert set(r.tiempos) == {"descifrar", "crear_base", "pg_restore", "verificar"}
        with pytest.raises(subprocess.CalledProcessError):     # con otra clave no se descifra
            operacion.restaurar(cifrado, destino, "otra-clave", reemplazar=True)
    finally:
        with psycopg.connect(operacion.con_base(url_bd, "postgres"), autocommit=True) as c:
            c.execute(f'DROP DATABASE IF EXISTS "{base}" WITH (FORCE)')
