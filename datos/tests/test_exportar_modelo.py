"""El DDL para erwin y el diccionario se generan desde la base y la describen completa."""
import re

import psycopg
import pytest

from merma_etl.db import aplicar_esquema, eliminar_esquema
from merma_etl.modelo import exportar, limpiar_expresion

pytestmark = [pytest.mark.integracion, pytest.mark.requisito("RF-14")]


def test_exporta_todas_las_tablas_y_restricciones(url_bd, tmp_path):
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    ddl, dic = exportar(url_bd, tmp_path)
    texto = ddl.read_text(encoding="utf-8")
    with psycopg.connect(url_bd) as c:
        tablas = [r[0] for r in c.execute(
            "SELECT tablename FROM pg_tables WHERE schemaname = 'dw'")]
        restricciones = [r[0] for r in c.execute(
            "SELECT conname FROM pg_constraint c JOIN pg_namespace n ON n.oid = c.connamespace "
            "WHERE n.nspname = 'dw' AND contype IN ('p', 'u', 'f', 'c')")]
    assert len(tablas) == 8
    assert all(f"CREATE TABLE dw.{t} (" in texto for t in tablas)
    assert all(re.search(rf"CONSTRAINT {r}\b", texto) for r in restricciones)
    assert "::" not in texto.split("-- Definiciones")[0]          # sin conversiones implícitas
    diccionario = dic.read_text(encoding="utf-8")
    assert "erDiagram" in diccionario and "Indicador de Riesgo" in diccionario
    assert diccionario.count("## `") == 8


@pytest.mark.parametrize("entrada,salida", [
    ("CHECK ((stock >= (0)::numeric))", "CHECK ((stock >= 0))"),
    ("CHECK (((dia >= 1) AND (dia <= 31)))", "CHECK ((dia BETWEEN 1 AND 31))"),
    ("CHECK ((unidad_medida = ANY (ARRAY['UN'::bpchar, 'KG'::bpchar])))", "CHECK ((unidad_medida IN ('UN', 'KG')))"),
    ("CHECK (((origen)::text = ANY ((ARRAY['real'::character varying, 'simulado'::character varying])::text[])))",
     "CHECK (((origen) IN ('real', 'simulado')))"),
])
def test_expresiones_legibles(entrada, salida):
    assert limpiar_expresion(entrada) == salida
