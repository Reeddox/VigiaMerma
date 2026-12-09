"""El DDL para erwin y el diccionario se generan desde la base y la describen completa."""
import re
from pathlib import Path

import psycopg
import pytest

from merma_etl.db import aplicar_esquema, eliminar_esquema
from merma_etl.modelo import check_simple, exportar, limpiar_expresion, tipo_generico

pytestmark = [pytest.mark.integracion, pytest.mark.requisito("RF-14")]


def test_exporta_todas_las_tablas_y_restricciones(url_bd, tmp_path):
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    ddl, dic, *_ = exportar(url_bd, tmp_path)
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


def test_dw_tiene_14_relaciones_internas_y_ejecucion_id_no_es_foranea(url_bd, tmp_path):
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    texto = exportar(url_bd, tmp_path)[0].read_text(encoding="utf-8")
    foraneas = [l for l in texto.splitlines() if "FOREIGN KEY" in l]
    assert len(foraneas) == 14
    assert all("REFERENCES dw." in l for l in foraneas)
    assert not any("ejecucion_id" in l for l in foraneas)


def test_exporta_app_con_relaciones_entre_esquemas(url_bd, tmp_path):
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    rutas = {r.name: r for r in exportar(url_bd, tmp_path)}
    texto = rutas["app_erwin.sql"].read_text(encoding="utf-8")
    with psycopg.connect(url_bd) as c:
        tablas = [r[0] for r in c.execute("SELECT tablename FROM pg_tables WHERE schemaname = 'app'")]
        restricciones = [r[0] for r in c.execute(
            "SELECT conname FROM pg_constraint c JOIN pg_namespace n ON n.oid = c.connamespace "
            "WHERE n.nspname = 'app' AND contype IN ('p', 'u', 'f', 'c')")]
    assert all(f"CREATE TABLE app.{t} (" in texto for t in tablas)
    assert all(re.search(rf"CONSTRAINT {r}\b", texto) for r in restricciones)
    # Las dimensiones del DW van solo con su llave, para que erwin dibuje la relación
    assert "CREATE TABLE dw.dim_producto (\n    producto_key" in texto
    assert "CREATE TABLE dw.dim_tiempo (\n    fecha_key" in texto
    assert "descripcion" not in texto.split("CREATE TABLE app.rol")[0]
    assert re.search(r"fk_alerta_producto FOREIGN KEY \(producto_key\) REFERENCES dw\.dim_producto", texto)
    assert re.search(r"fk_alerta_tiempo FOREIGN KEY \(fecha_key\) REFERENCES dw\.dim_tiempo", texto)
    assert re.search(r"FOREIGN KEY \(asignada_por\) REFERENCES app\.usuario\(usuario_id\) ON DELETE SET NULL", texto)
    assert "CREATE UNIQUE INDEX uq_alerta_automatica" in texto
    assert "::" not in texto.split("-- Definiciones")[0]
    diccionario = rutas["diccionario_app.md"].read_text(encoding="utf-8")
    assert "dw_dim_producto ||..o{ alerta" in diccionario
    assert "| `fk_alerta_tiempo` | dw.dim_tiempo | alerta |" in diccionario
    assert "Identificante | 1 a 0..1" in diccionario          # umbral_riesgo: una fila por categoría
    assert diccionario.count("\n## `") == len(tablas)


def test_app_tiene_descripcion_en_cada_tabla_y_columna(url_bd):
    """13_comentarios_app.sql completa las descripciones que erwin y el diccionario muestran."""
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    with psycopg.connect(url_bd) as c:
        sin_comentario = c.execute("""
            SELECT c.relname || coalesce('.' || a.attname, '')
            FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
            LEFT JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped
            WHERE n.nspname = 'app' AND c.relkind = 'r'
              AND ((a.attname IS NULL AND obj_description(c.oid, 'pg_class') IS NULL)
                   OR (a.attname IS NOT NULL AND col_description(c.oid, a.attnum) IS NULL))
            UNION ALL
            SELECT c.relname FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE n.nspname = 'app' AND c.relkind = 'r' AND obj_description(c.oid, 'pg_class') IS NULL""").fetchall()
    assert sin_comentario == []


def test_exporta_auxiliares_aparte(url_bd, tmp_path):
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    rutas = {r.name: r for r in exportar(url_bd, tmp_path)}
    texto = rutas["auxiliares_erwin.sql"].read_text(encoding="utf-8")
    for esquema in ("staging", "simulacion", "monitoreo"):
        assert f"CREATE SCHEMA {esquema};" in texto
    assert "CREATE TABLE staging.stock (" in texto and "CREATE TABLE simulacion.producto (" in texto
    assert "operativo                boolean                    GENERATED ALWAYS AS" in texto
    assert "FOREIGN KEY" not in texto
    assert "CREATE TABLE dw." not in texto and "CREATE TABLE app." not in texto


PROHIBIDO_GENERICO = re.compile(
    r"ALTER TABLE|CONSTRAINT|ON DELETE|CREATE SCHEMA|COMMENT ON|CREATE (UNIQUE )?INDEX|DEFAULT|GENERATED|IDENTITY"
    r"|\bCASE\b|DISTINCT|COALESCE|~|::|\bWHERE\b|\btext\b|jsonb|serial|with time zone", re.IGNORECASE)


def _sin_comentarios(texto):
    return "\n".join(l for l in texto.splitlines() if not l.startswith("--"))


def _bloques(texto):
    """{tabla: cuerpo del CREATE TABLE}, en el orden del archivo."""
    return dict(re.findall(r"CREATE TABLE (\S+) \((.*?)\n\);", texto, re.DOTALL))


def test_ddl_generico_para_erwin_73(url_bd, tmp_path):
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    rutas = {r.relative_to(tmp_path).as_posix(): r for r in exportar(url_bd, tmp_path)}
    foraneas = {"dw": 14, "app": 13, "auxiliares": 0}
    for base, n in foraneas.items():
        con = rutas[f"erwin73/{base}_generico.sql"].read_text(encoding="utf-8")
        sin = rutas[f"erwin73/{base}_generico_sin_esquema.sql"].read_text(encoding="utf-8")
        for texto in (con, sin):
            codigo = _sin_comentarios(texto)
            assert texto.isascii()
            assert not PROHIBIDO_GENERICO.search(codigo), base
            # Solo CREATE TABLE: todas las restricciones van dentro de la tabla
            sentencias = [s.strip() for s in codigo.split(";") if s.strip()]
            assert all(s.startswith("CREATE TABLE ") for s in sentencias)
            assert codigo.count("FOREIGN KEY") == n
            # Cada tabla referenciada se crea antes de la que la referencia
            creadas = []
            for tabla, cuerpo in _bloques(codigo).items():
                for padre in re.findall(r"REFERENCES (\S+) \(", cuerpo):
                    assert padre in creadas or padre == tabla, (base, tabla, padre)
                creadas.append(tabla)
        assert not re.search(r"(TABLE|REFERENCES) \w+\.", sin)
        assert re.search(r"CREATE TABLE (dw|app|staging)\.", con)
    dw = _bloques(rutas["erwin73/dw_generico.sql"].read_text(encoding="utf-8"))
    assert re.search(r"stock\s+numeric\(12,3\)\s+NOT NULL", dw["dw.hechos_inventario"])
    assert "PRIMARY KEY (fecha_key, producto_key, lote)" in dw["dw.hechos_inventario"]
    assert "FOREIGN KEY (fecha_vencimiento_key) REFERENCES dw.dim_tiempo (fecha_key)" in dw["dw.hechos_inventario"]
    assert "UNIQUE (sku)" in dw["dw.dim_producto"]
    assert "CHECK ((ir BETWEEN 0 AND 1))" in dw["dw.hechos_riesgo"]
    assert "fecha_carga              timestamp        NOT NULL" in dw["dw.hechos_ventas"]
    app = _bloques(rutas["erwin73/app_generico.sql"].read_text(encoding="utf-8"))
    assert "FOREIGN KEY (producto_key) REFERENCES dw.dim_producto (producto_key)" in app["app.alerta"]
    assert "FOREIGN KEY (asignada_por) REFERENCES app.usuario (usuario_id)" in app["app.usuario_area"]


def test_readme_documenta_restricciones_del_ddl_generico(url_bd):
    """El README del modelo lista los nombres originales de las restricciones, la regla ON DELETE
    de cada llave foránea y los CHECK que no van en el DDL genérico."""
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    from merma_etl.modelo import AUXILIARES, accion_al_borrar, generar_ddl_generico, leer_modelo
    readme = (Path(__file__).resolve().parents[2] / "docs" / "modelo-datos" / "README.md").read_text(encoding="utf-8")
    for esquemas in (["dw"], ["app"], list(AUXILIARES)):
        tablas = leer_modelo(url_bd, esquemas)
        _, fuera = generar_ddl_generico(tablas, "x")
        for _, r in fuera:
            assert f"`{r.nombre}`" in readme, r.nombre
        for t in tablas:
            if t.externa:
                continue
            for r in t.restricciones:
                assert f"`{r.nombre}`" in readme, r.nombre
            for r in t.fks:
                assert f"`{r.nombre}` ({', '.join(r.columnas)}) → {r.esquema_ref}.{r.tabla_ref} " \
                       f"({accion_al_borrar(r)})" in readme, r.nombre


@pytest.mark.parametrize("tipo,generico", [
    ("timestamp with time zone", "timestamp"), ("text", "varchar(4000)"), ("jsonb", "varchar(4000)"),
    ("numeric(12,3)", "numeric(12,3)"), ("char(64)", "char(64)"), ("boolean", "boolean"),
])
def test_tipos_genericos(tipo, generico):
    assert tipo_generico(tipo) == generico


def test_tipo_sin_equivalencia_falla():
    with pytest.raises(ValueError):
        tipo_generico("uuid")


@pytest.mark.parametrize("definicion,esperado", [
    ("CHECK (((dia >= 1) AND (dia <= 31)))", "((dia BETWEEN 1 AND 31))"),
    ("CHECK (((origen)::text = ANY ((ARRAY['real'::character varying, 'simulado'::character varying])::text[])))",
     "((origen IN ('real', 'simulado')))"),
    ("CHECK ((((unidades_vendibles + ur) = stock)))", "((((unidades_vendibles + ur) = stock)))"),
    ("CHECK (((sku)::text ~ '^[0-9]+$'::text))", None),
    ("CHECK (((fecha_vencimiento_key IS NULL) = (dhr IS NULL)))", None),
    ("CHECK ((es_fin_de_semana = (dia_semana = ANY (ARRAY[6, 7]))))", None),
    ("CHECK (((accion)::text IS DISTINCT FROM 'x'::text) OR (COALESCE(u, (0)::numeric) = (0)::numeric))", None),
])
def test_check_simple(definicion, esperado):
    assert check_simple(definicion) == esperado


@pytest.mark.parametrize("entrada,salida", [
    ("CHECK ((stock >= (0)::numeric))", "CHECK ((stock >= 0))"),
    ("CHECK (((dia >= 1) AND (dia <= 31)))", "CHECK ((dia BETWEEN 1 AND 31))"),
    ("CHECK ((unidad_medida = ANY (ARRAY['UN'::bpchar, 'KG'::bpchar])))", "CHECK ((unidad_medida IN ('UN', 'KG')))"),
    ("CHECK (((origen)::text = ANY ((ARRAY['real'::character varying, 'simulado'::character varying])::text[])))",
     "CHECK (((origen) IN ('real', 'simulado')))"),
])
def test_expresiones_legibles(entrada, salida):
    assert limpiar_expresion(entrada) == salida
