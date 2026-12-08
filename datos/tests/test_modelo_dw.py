"""Reglas del modelo dimensional (esquema dw): llaves, roles, dominios y documentación."""
import psycopg
import pytest

from merma_etl.db import aplicar_esquema, eliminar_esquema

pytestmark = [pytest.mark.integracion, pytest.mark.requisito("RF-14", "RNF-03")]


@pytest.fixture(scope="module")
def url(url_bd):
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    with psycopg.connect(url_bd, autocommit=True) as c:
        c.execute("""INSERT INTO dw.dim_producto (sku, descripcion, unidad_medida, costo_unitario,
                         categoria_codigo, categoria_nombre, dias_anticipacion)
                     VALUES ('20010001', 'Leche', 'UN', 890, 'lacteos', 'Lácteos', 3)""")
    return url_bd


def _falla(url, sql):
    """Ejecuta una instrucción que debe ser rechazada por una restricción."""
    with psycopg.connect(url) as c:
        with pytest.raises(psycopg.errors.IntegrityError) as exc:
            c.execute(sql)
        c.rollback()
    return exc.value.diag.constraint_name


def _consulta(url, sql):
    with psycopg.connect(url) as c:
        return c.execute(sql).fetchall()


def test_dw_es_autocontenido(url):
    """Ninguna llave foránea del esquema dw apunta a otro esquema."""
    externas = _consulta(url, """
        SELECT conname FROM pg_constraint c
        JOIN pg_class t ON t.oid = c.conrelid JOIN pg_namespace n ON n.oid = t.relnamespace
        JOIN pg_class r ON r.oid = c.confrelid JOIN pg_namespace nr ON nr.oid = r.relnamespace
        WHERE c.contype = 'f' AND n.nspname = 'dw' AND nr.nspname <> 'dw'""")
    assert externas == []


def test_llaves_primarias_de_los_hechos(url):
    pk = dict(_consulta(url, """
        SELECT t.relname, string_agg(a.attname, ',' ORDER BY k.ord)
        FROM pg_constraint c JOIN pg_class t ON t.oid = c.conrelid
        JOIN pg_namespace n ON n.oid = t.relnamespace AND n.nspname = 'dw'
        CROSS JOIN LATERAL unnest(c.conkey) WITH ORDINALITY AS k(attnum, ord)
        JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum = k.attnum
        WHERE c.contype = 'p' GROUP BY t.relname"""))
    assert pk["hechos_inventario"] == "fecha_key,producto_key,lote"
    assert pk["hechos_riesgo_lote"] == "fecha_key,producto_key,lote"
    assert pk["hechos_ventas"] == "fecha_key,producto_key"
    assert pk["hechos_riesgo"] == "fecha_key,producto_key"
    assert pk["hechos_merma"] == "merma_key"


def test_dim_tiempo_cumple_dos_roles(url):
    fks = _consulta(url, """
        SELECT conname FROM pg_constraint WHERE contype = 'f'
        AND confrelid = 'dw.dim_tiempo'::regclass AND conrelid = 'dw.hechos_inventario'::regclass
        ORDER BY conname""")
    assert [f[0] for f in fks] == ["fk_inventario_tiempo", "fk_inventario_vencimiento"]


def test_todas_las_restricciones_tienen_nombre_estandar(url):
    nombres = _consulta(url, """
        SELECT conname, contype FROM pg_constraint c JOIN pg_namespace n ON n.oid = c.connamespace
        WHERE n.nspname = 'dw' AND contype IN ('p', 'f', 'u', 'c')""")
    prefijo = {"p": "pk_", "f": "fk_", "u": "uq_", "c": "ck_"}
    malos = [n for n, t in nombres if not n.startswith(prefijo[t])]
    assert malos == []


def test_todas_las_tablas_y_columnas_estan_documentadas(url):
    sin_comentario = _consulta(url, """
        SELECT c.relname || '.' || coalesce(a.attname, '(tabla)')
        FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace AND n.nspname = 'dw'
        LEFT JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped
        WHERE c.relkind = 'r'
          AND (obj_description(c.oid, 'pg_class') IS NULL
               OR (a.attname IS NOT NULL AND col_description(c.oid, a.attnum) IS NULL))""")
    assert sin_comentario == []


@pytest.mark.parametrize("sql,restriccion", [
    ("INSERT INTO dw.hechos_inventario (fecha_key, producto_key, lote, stock, fecha_vencimiento_key) "
     "VALUES (20261026, 1, 'L1', -1, 20261030)", "ck_inventario_stock"),
    ("INSERT INTO dw.hechos_inventario (fecha_key, producto_key, lote, stock) VALUES (20261026, 1, 'L1', 5)",
     "ck_inventario_vencimiento"),
    ("INSERT INTO dw.hechos_inventario (fecha_key, producto_key, lote, stock, fecha_vencimiento_key) "
     "VALUES (20261026, 1, 'lote 1', 5, 20261030)", "ck_inventario_lote"),
    ("INSERT INTO dw.hechos_inventario (fecha_key, producto_key, lote, stock, fecha_vencimiento_key) "
     "VALUES (20261026, 999, 'L1', 5, 20261030)", "fk_inventario_producto"),
    ("INSERT INTO dw.hechos_inventario (fecha_key, producto_key, lote, stock, fecha_vencimiento_key) "
     "VALUES (19990101, 1, 'L1', 5, 20261030)", "fk_inventario_tiempo"),
    ("INSERT INTO dw.hechos_riesgo_lote (fecha_key, producto_key, lote, fecha_vencimiento_key, stock, dhr, "
     "unidades_vendibles, ur) VALUES (20261027, 1, 'L1', 20261104, 30, 1, 20, 5)", "ck_riesgo_lote_cuadre"),
    ("INSERT INTO dw.hechos_ventas (fecha_key, producto_key, unidades) VALUES (20261026, 1, -3)",
     "ck_ventas_unidades"),
    ("INSERT INTO dw.dim_producto (sku, descripcion, categoria_codigo, categoria_nombre, dias_anticipacion) "
     "VALUES ('abc 1', 'X', 'lacteos', 'Lácteos', 3)", "ck_dim_producto_sku"),
    ("INSERT INTO dw.dim_producto (sku, descripcion, unidad_medida, categoria_codigo, categoria_nombre, "
     "dias_anticipacion) VALUES ('20019999', 'X', 'LT', 'lacteos', 'Lácteos', 3)", "ck_dim_producto_unidad"),
    ("INSERT INTO dw.dim_tiempo VALUES (20311230, '2031-12-31', 31, 3, 'miércoles', 1, 2032, 12, 'diciembre', "
     "4, 2031, '2031-12', false)", "ck_dim_tiempo_key"),                  # llave no coincide con la fecha
    ("INSERT INTO dw.dim_tiempo VALUES (20311231, '2031-12-31', 31, 3, 'miércoles', 1, 2032, 12, 'diciembre', "
     "4, 2031, '2031-12', true)", "ck_dim_tiempo_fin_semana"),            # miércoles marcado como fin de semana
])
def test_reglas_de_dominio(url, sql, restriccion):
    assert _falla(url, sql) == restriccion


_RIESGO = ("INSERT INTO dw.hechos_riesgo (fecha_key, producto_key, fecha_vencimiento_key, stock, lotes, "
           "dias_anticipacion, dias_vpd, vpd, dhr, dc, ur, ir, nivel, umbral_medio, umbral_alto, dias_historial) "
           "VALUES (20261027, 1, 20261104, 120, {lotes}, 3, 7, {vpd}, 5, {dc}, {ur}, {ir}, '{nivel}', 0.25, 0.5, 7)")


@pytest.mark.parametrize("valores,restriccion", [
    (dict(vpd=15, dc=8, ur=45, ir=0.375, nivel="alto"), "ck_riesgo_nivel"),     # nivel no coincide con IR
    (dict(vpd=15, dc=8, ur=150, ir=1, nivel="alto"), "ck_riesgo_ur"),           # UR mayor que el stock
    (dict(vpd=0, dc=8, ur=120, ir=1, nivel="alto"), "ck_riesgo_dc"),            # DC con VPD 0
    (dict(vpd=15, dc=8, ur=45, ir=1.2, nivel="alto"), "ck_riesgo_ir"),          # IR fuera de 0..1
    (dict(vpd=15, dc=8, ur=45, ir=0.375, nivel="medio", lotes=0), "ck_riesgo_lotes"),  # stock sin lotes
])
def test_reglas_de_coherencia_del_indice(url, valores, restriccion):
    assert _falla(url, _RIESGO.format(**{"lotes": 1, **valores})) == restriccion


def test_registro_de_riesgo_valido(url):
    with psycopg.connect(url) as c:
        c.execute(_RIESGO.format(vpd=15, dc=8, ur=45, ir=0.375, nivel="medio", lotes=1))
        c.rollback()
