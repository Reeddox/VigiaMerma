"""Reinstalación del DW conservando la configuración de la aplicación."""
import shutil
from datetime import date

import psycopg
import pytest

from merma_etl.db import aplicar_esquema, eliminar_esquema, reiniciar_dw
from merma_etl.pipeline import ejecutar_etl

pytestmark = pytest.mark.integracion


def test_reiniciar_dw_conserva_usuarios_y_umbrales(url_bd, datos_prueba, tmp_path):
    carpeta, manifiesto = datos_prueba
    for f in carpeta.iterdir():
        shutil.copy(f, tmp_path)
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    with psycopg.connect(url_bd, autocommit=True) as c:
        c.execute("INSERT INTO app.usuario (username, nombre, password_hash, rol_id) "
                  "SELECT 'oscar', 'Oscar', 'x', rol_id FROM app.rol WHERE nombre = 'administrador'")
        c.execute("UPDATE app.umbral_riesgo SET umbral_medio = 0.3")
    ejecutar_etl(url_bd, tmp_path, hoy=date(2026, 10, 27))

    reiniciar_dw(url_bd)
    with psycopg.connect(url_bd) as c:
        assert c.execute("SELECT count(*) FROM app.usuario WHERE username = 'oscar'").fetchone()[0] == 1
        assert float(c.execute("SELECT min(umbral_medio) FROM app.umbral_riesgo").fetchone()[0]) == 0.3
        assert c.execute("SELECT count(*) FROM dw.hechos_ventas").fetchone()[0] == 0
        assert c.execute("SELECT count(*) FROM app.etl_archivo").fetchone()[0] == 0

    r = ejecutar_etl(url_bd, tmp_path, hoy=date(2026, 10, 27))  # los mismos archivos se vuelven a cargar
    assert r.archivos_omitidos == 0 and r.registros_rechazados == manifiesto["rechazos_esperados"]
    with psycopg.connect(url_bd) as c:
        assert c.execute("SELECT count(*) FROM app.alerta").fetchone()[0] == r.alertas_generadas
        fks = c.execute("SELECT count(*) FROM pg_constraint WHERE conname IN "
                        "('fk_alerta_producto', 'fk_alerta_tiempo')").fetchone()[0]
        assert fks == 2
