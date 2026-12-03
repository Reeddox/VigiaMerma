"""Áreas por usuario (RF-37) y alertas enviadas por la jefatura (RF-39).

Pruebas contra PostgreSQL real: requieren TEST_DATABASE_URL (ver README). Comparten una
carga del ETL; cada prueba de alertas usa un producto que ninguna otra ha tocado.
"""
import shutil

import psycopg
import pytest

from merma_etl import carga
from merma_etl.db import aplicar_esquema, eliminar_esquema
from merma_etl.pipeline import ejecutar_etl

from .conftest import HOY

pytestmark = pytest.mark.integracion

FK_HOY = 20261027        # fecha de cálculo de la carga de prueba
FK_AYER = 20261026


@pytest.fixture(scope="module")
def bd(url_bd, datos_prueba, tmp_path_factory):
    """Base recién creada, una carga completa y usuarios con sus áreas."""
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    carpeta, _ = datos_prueba
    entrada = tmp_path_factory.mktemp("entrada_areas")
    for f in carpeta.iterdir():
        shutil.copy(f, entrada)
    # Con los umbrales por defecto los datos de prueba tienen solo 4 productos en riesgo alto, y
    # cada prueba necesita uno sin usar. Con estos quedan 18 en riesgo alto y 17 en riesgo bajo.
    with psycopg.connect(url_bd, autocommit=True) as c:
        c.execute("UPDATE app.umbral_riesgo SET umbral_medio = 0.05, umbral_alto = 0.1")
    ejecutar_etl(url_bd, entrada, hoy=HOY)
    u = {}
    with psycopg.connect(url_bd, autocommit=True) as c:
        for username, rol in (("jefa", "jefatura"), ("admin", "administrador"),
                              ("operario", "operativo"), ("omnicanal", "operativo")):
            u[username] = c.execute(
                "INSERT INTO app.usuario (username, nombre, password_hash, rol_id) "
                "SELECT %s, %s, 'x', rol_id FROM app.rol WHERE nombre = %s RETURNING usuario_id",
                (username, username.capitalize(), rol)).fetchone()[0]
        c.execute("INSERT INTO app.usuario_area (usuario_id, categoria_id, asignada_por) "
                  "SELECT %s, categoria_id, %s FROM app.categoria WHERE codigo IN ('lacteos', 'quesos')",
                  (u["operario"], u["jefa"]))
        c.execute("INSERT INTO app.usuario_area (usuario_id, categoria_id, asignada_por) "
                  "SELECT %s, categoria_id, %s FROM app.categoria", (u["omnicanal"], u["admin"]))
    return {"url": url_bd, "u": u}


# ---------------------------------------------------------------- utilidades

def _uno(url, sql, params=None):
    with psycopg.connect(url) as c:
        return c.execute(sql, params).fetchone()


def _todos(url, sql, params=None):
    with psycopg.connect(url) as c:
        return c.execute(sql, params).fetchall()


def _falla(url, sql):
    """Ejecuta una instrucción que debe ser rechazada por una restricción."""
    with psycopg.connect(url) as c:
        with pytest.raises(psycopg.errors.IntegrityError) as exc:
            c.execute(sql)
        c.rollback()
    return exc.value.diag.constraint_name


def _enviar(url, producto, instruccion, por, comentario=None, lote=None):
    return _uno(url, "SELECT app.enviar_alerta(%s, %s, %s, %s, %s)",
                (producto, instruccion, por, comentario, lote))[0]


def _alertas(url, producto):
    return _todos(url, """
        SELECT alerta_id, fecha_key, origen, estado, instruccion, comentario, lote, enviada_por,
               indice_riesgo, unidades_riesgo
        FROM app.alerta WHERE producto_key = %s ORDER BY alerta_id""", (producto,))


def _recalcular(url):
    """Vuelve a ejecutar el cálculo del índice del mismo día, como hace el ETL."""
    with psycopg.connect(url) as c:
        carga.calcular_indice(c, None, HOY)


def _producto_libre(url, nivel="alto"):
    """Un producto que ninguna prueba ha tocado.

    Riesgo alto: su única alerta es la automática de hoy, pendiente y sin instrucción.
    Otro nivel: no tiene alertas.
    """
    condicion = ("""(SELECT count(*) FROM app.alerta a WHERE a.producto_key = r.producto_key) = 1
                    AND EXISTS (SELECT 1 FROM app.alerta a WHERE a.producto_key = r.producto_key
                                AND a.fecha_key = r.fecha_key AND a.origen = 'automatica'
                                AND a.estado = 'pendiente' AND a.instruccion IS NULL)"""
                 if nivel == "alto" else
                 "NOT EXISTS (SELECT 1 FROM app.alerta a WHERE a.producto_key = r.producto_key)")
    fila = _uno(url, f"""
        SELECT r.producto_key FROM dw.hechos_riesgo r
        WHERE r.fecha_key = %s AND r.nivel = %s AND r.ir < 1 AND {condicion}
        ORDER BY r.producto_key LIMIT 1""", (FK_HOY, nivel))
    assert fila, f"no quedan productos de riesgo {nivel} sin usar en los datos de prueba"
    return fila[0]


# ---------------------------------------------------------------- RF-37: áreas por usuario

@pytest.mark.requisito("RF-37")
def test_usuario_con_varias_areas(bd):  # RF-37
    """Un usuario puede tener varias áreas y el operario omnicanal tiene las nueve."""
    url, u = bd["url"], bd["u"]
    areas = _todos(url, """
        SELECT c.codigo, ua.asignada_por, ua.asignada_en IS NOT NULL
        FROM app.usuario_area ua JOIN app.categoria c USING (categoria_id)
        WHERE ua.usuario_id = %s ORDER BY c.codigo""", (u["operario"],))
    assert areas == [("lacteos", u["jefa"], True), ("quesos", u["jefa"], True)]
    omnicanal = _uno(url, "SELECT count(*) FROM app.usuario_area WHERE usuario_id = %s", (u["omnicanal"],))[0]
    assert omnicanal == _uno(url, "SELECT count(*) FROM app.categoria")[0] == 9


@pytest.mark.requisito("RF-37")
def test_reglas_de_las_areas(bd):  # RF-37
    """No se repite un área, la categoría debe existir y las áreas se borran con el usuario."""
    url, u = bd["url"], bd["u"]
    assert _falla(url, f"INSERT INTO app.usuario_area (usuario_id, categoria_id) "
                       f"SELECT {u['operario']}, categoria_id FROM app.categoria WHERE codigo = 'lacteos'") \
        == "pk_usuario_area"
    assert _falla(url, f"INSERT INTO app.usuario_area (usuario_id, categoria_id) VALUES ({u['operario']}, 999)") \
        == "usuario_area_categoria_id_fkey"
    with psycopg.connect(url) as c:
        temporal = c.execute("INSERT INTO app.usuario (username, nombre, password_hash, rol_id) "
                             "SELECT 'temporal', 'Temporal', 'x', rol_id FROM app.rol WHERE nombre = 'operativo' "
                             "RETURNING usuario_id").fetchone()[0]
        c.execute("INSERT INTO app.usuario_area (usuario_id, categoria_id) SELECT %s, categoria_id "
                  "FROM app.categoria", (temporal,))
        c.execute("DELETE FROM app.usuario WHERE usuario_id = %s", (temporal,))
        assert c.execute("SELECT count(*) FROM app.usuario_area WHERE usuario_id = %s",
                         (temporal,)).fetchone()[0] == 0


@pytest.mark.requisito("RF-37", "RF-39")
def test_area_de_la_alerta_es_la_categoria_del_producto(bd):  # RF-37, RF-39
    """Cada alerta pertenece a la categoría de su producto; cada usuario ve las de sus áreas."""
    url, u = bd["url"], bd["u"]
    sin_area = _uno(url, """
        SELECT count(*) FROM app.alerta a JOIN dw.dim_producto p USING (producto_key)
        LEFT JOIN app.categoria c ON c.codigo = p.categoria_codigo
        WHERE c.categoria_id IS NULL""")[0]
    assert sin_area == 0

    def visibles(usuario_id):
        return _uno(url, """
            SELECT count(*) FROM app.alerta a JOIN dw.dim_producto p USING (producto_key)
            JOIN app.categoria c ON c.codigo = p.categoria_codigo
            JOIN app.usuario_area ua ON ua.categoria_id = c.categoria_id
            WHERE ua.usuario_id = %s""", (usuario_id,))[0]

    total = _uno(url, "SELECT count(*) FROM app.alerta")[0]
    de_sus_areas = _uno(url, """
        SELECT count(*) FROM app.alerta a JOIN dw.dim_producto p USING (producto_key)
        WHERE p.categoria_codigo IN ('lacteos', 'quesos')""")[0]
    assert visibles(u["omnicanal"]) == total > 0
    assert visibles(u["operario"]) == de_sus_areas < total


# ---------------------------------------------------------------- RF-39: alertas de la jefatura

_OBJETIVO = ("WHERE alerta_id = (SELECT min(alerta_id) FROM app.alerta "
             "WHERE origen = 'automatica' AND instruccion IS NULL)")
_ENVIO = "enviada_en = now(), enviada_por = (SELECT min(usuario_id) FROM app.usuario)"


@pytest.mark.requisito("RF-39")
@pytest.mark.parametrize("sql,restriccion", [
    (f"UPDATE app.alerta SET origen = 'manual' {_OBJETIVO}", "ck_alerta_origen"),
    (f"UPDATE app.alerta SET instruccion = 'tirar', {_ENVIO} {_OBJETIVO}", "ck_alerta_instruccion"),
    (f"UPDATE app.alerta SET instruccion = 'retirar' {_OBJETIVO}", "ck_alerta_envio"),
    (f"UPDATE app.alerta SET instruccion = 'retirar', enviada_por = 999999, enviada_en = now() {_OBJETIVO}",
     "fk_alerta_enviada_por"),
    (f"UPDATE app.alerta SET origen = 'jefatura' {_OBJETIVO}", "ck_alerta_jefatura"),
    (f"UPDATE app.alerta SET lote = 'L1' {_OBJETIVO}", "ck_alerta_lote"),
    (f"UPDATE app.alerta SET estado = 'pendiente', accion = 'retiro' {_OBJETIVO}", "ck_alerta_atencion"),
    (f"UPDATE app.alerta SET estado = 'atendida', accion = 'botar' {_OBJETIVO}", "ck_alerta_accion"),
    (f"UPDATE app.alerta SET estado = 'atendida', accion = 'retiro', unidades_accion = -1 {_OBJETIVO}",
     "ck_alerta_unidades_accion"),
    (f"UPDATE app.alerta SET estado = 'atendida', unidades_accion = 3 {_OBJETIVO}",
     "ck_alerta_unidades_con_accion"),
    (f"UPDATE app.alerta SET estado = 'atendida', accion = 'sin_accion', unidades_accion = 3 {_OBJETIVO}",
     "ck_alerta_sin_accion"),
    ("INSERT INTO app.alerta (producto_key, fecha_key, indice_riesgo, unidades_riesgo) "
     "SELECT producto_key, fecha_key, indice_riesgo, unidades_riesgo FROM app.alerta "
     "WHERE origen = 'automatica' LIMIT 1", "uq_alerta_automatica"),
])
def test_reglas_de_las_alertas(bd, sql, restriccion):  # RF-39
    assert _falla(bd["url"], sql) == restriccion


@pytest.mark.requisito("RF-39")
def test_registrar_la_atencion(bd):  # RF-39
    """Al atender se guardan la acción, las unidades y el comentario."""
    url = bd["url"]
    producto = _producto_libre(url)
    alerta_id = _alertas(url, producto)[0][0]
    with psycopg.connect(url) as c:
        c.execute("""UPDATE app.alerta SET estado = 'atendida', accion = 'rebaja', unidades_accion = 4.5,
                         comentario_atencion = 'Rebajado al 50 %%' WHERE alerta_id = %s""", (alerta_id,))
    fila = _uno(url, "SELECT estado, accion, unidades_accion, comentario_atencion FROM app.alerta "
                     "WHERE alerta_id = %s", (alerta_id,))
    assert (fila[0], fila[1], float(fila[2]), fila[3]) == ("atendida", "rebaja", 4.5, "Rebajado al 50 %")


@pytest.mark.requisito("RF-39")
def test_instruccion_se_agrega_a_la_alerta_sin_atender(bd):  # RF-39
    """Si el producto tiene una alerta sin atender, la instrucción se agrega a ella y queda pendiente."""
    url, u = bd["url"], bd["u"]
    producto = _producto_libre(url)
    alerta_id = _alertas(url, producto)[0][0]
    lote = _uno(url, "SELECT min(lote) FROM dw.hechos_inventario WHERE producto_key = %s", (producto,))[0]
    with psycopg.connect(url) as c:
        c.execute("UPDATE app.alerta SET estado = 'revisada', usuario_id = %s WHERE alerta_id = %s",
                  (u["operario"], alerta_id))

    assert _enviar(url, producto, "rebajar", u["jefa"], "Rebajar antes del mediodía", lote) == alerta_id
    [fila] = _alertas(url, producto)
    assert fila[2:8] == ("automatica", "pendiente", "rebajar", "Rebajar antes del mediodía", lote, u["jefa"])
    # Al volver a pendiente ya no muestra al trabajador que la había revisado.
    assert _uno(url, "SELECT usuario_id FROM app.alerta WHERE alerta_id = %s", (alerta_id,))[0] is None

    assert _enviar(url, producto, "retirar", u["admin"]) == alerta_id     # la última instrucción reemplaza
    [fila] = _alertas(url, producto)
    assert fila[2:8] == ("automatica", "pendiente", "retirar", None, None, u["admin"])


@pytest.mark.requisito("RF-39")
def test_instruccion_crea_alerta_si_no_hay_sin_atender(bd):  # RF-39
    """Sin alertas abiertas se crea una de la jefatura, aunque haya una automática atendida del mismo día."""
    url, u = bd["url"], bd["u"]
    producto = _producto_libre(url)
    automatica = _alertas(url, producto)[0][0]
    with psycopg.connect(url) as c:
        c.execute("UPDATE app.alerta SET estado = 'atendida', accion = 'retiro', unidades_accion = 2 "
                  "WHERE alerta_id = %s", (automatica,))

    nueva = _enviar(url, producto, "revisar", u["jefa"], "Revisar cadena de frío")
    assert nueva != automatica
    ir, ur = _uno(url, "SELECT ir, ur FROM dw.hechos_riesgo WHERE fecha_key = %s AND producto_key = %s",
                  (FK_HOY, producto))
    alertas = _alertas(url, producto)
    assert [(a[1], a[2], a[3]) for a in alertas] == [(FK_HOY, "automatica", "atendida"),
                                                     (FK_HOY, "jefatura", "pendiente")]
    assert alertas[1][8:10] == (ir, ur)

    _recalcular(url)                                   # el ETL actualiza la automática, no duplica
    assert [(a[0], a[2], a[3]) for a in _alertas(url, producto)] == [(automatica, "automatica", "atendida"),
                                                                    (nueva, "jefatura", "pendiente")]


@pytest.mark.requisito("RF-39")
def test_enviar_alerta_valida_usuario_lote_y_producto(bd):  # RF-39
    """Solo la jefatura o el administrador envían; el lote y el cálculo del producto deben existir."""
    url, u = bd["url"], bd["u"]
    producto = _uno(url, "SELECT min(producto_key) FROM dw.hechos_riesgo WHERE fecha_key = %s", (FK_HOY,))[0]
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        _enviar(url, producto, "retirar", u["operario"])
    with pytest.raises(psycopg.errors.ForeignKeyViolation):
        _enviar(url, producto, "retirar", u["jefa"], lote="NO-EXISTE")
    with pytest.raises(psycopg.errors.NoDataFound):
        _enviar(url, 999999, "retirar", u["jefa"])
    with pytest.raises(psycopg.errors.CheckViolation):
        _enviar(url, producto, "tirar", u["jefa"])


@pytest.mark.requisito("RF-36", "RF-39")
def test_etl_actualiza_la_automatica_de_hoy_con_instruccion(bd):  # RF-36, RF-39
    """Si la automática de hoy recibió una instrucción, el ETL del mismo día actualiza su IR y UR."""
    url, u = bd["url"], bd["u"]
    producto = _producto_libre(url)
    alerta_id = _enviar(url, producto, "reubicar", u["jefa"], "Pasar a la góndola de ofertas")
    with psycopg.connect(url) as c:                    # simula valores de una ejecución anterior
        c.execute("UPDATE app.alerta SET indice_riesgo = 0, unidades_riesgo = 0 WHERE alerta_id = %s",
                  (alerta_id,))

    _recalcular(url)
    ir, ur = _uno(url, "SELECT ir, ur FROM dw.hechos_riesgo WHERE fecha_key = %s AND producto_key = %s",
                  (FK_HOY, producto))
    [fila] = _alertas(url, producto)
    assert fila[0] == alerta_id
    assert fila[2:5] == ("automatica", "pendiente", "reubicar")
    assert fila[8:10] == (ir, ur) and ir > 0


@pytest.mark.requisito("RF-36", "RF-39")
def test_etl_no_crea_automatica_si_hay_alerta_de_jefatura_de_hoy(bd):  # RF-36, RF-39
    """Una alerta de la jefatura de hoy sin atender evita la automática del mismo producto."""
    url, u = bd["url"], bd["u"]
    producto = _producto_libre(url)
    with psycopg.connect(url) as c:
        c.execute("DELETE FROM app.alerta WHERE producto_key = %s", (producto,))
    _enviar(url, producto, "retirar", u["jefa"])

    _recalcular(url)
    assert [(a[1], a[2]) for a in _alertas(url, producto)] == [(FK_HOY, "jefatura")]


@pytest.mark.requisito("RF-36", "RF-39")
def test_etl_no_crea_automatica_si_hay_instruccion_de_un_dia_anterior(bd):  # RF-36, RF-39
    """Una instrucción de un día anterior sin atender evita la automática; al atenderla, vuelve a crearse."""
    url, u = bd["url"], bd["u"]
    producto = _producto_libre(url)
    with psycopg.connect(url) as c:
        c.execute("DELETE FROM app.alerta WHERE producto_key = %s", (producto,))
        anterior = c.execute("""
            INSERT INTO app.alerta (producto_key, fecha_key, indice_riesgo, unidades_riesgo,
                                    instruccion, enviada_por, enviada_en)
            VALUES (%s, %s, 0.9, 10, 'retirar', %s, now()) RETURNING alerta_id""",
            (producto, FK_AYER, u["jefa"])).fetchone()[0]

    _recalcular(url)
    assert [(a[0], a[1]) for a in _alertas(url, producto)] == [(anterior, FK_AYER)]

    with psycopg.connect(url) as c:
        c.execute("UPDATE app.alerta SET estado = 'atendida', accion = 'retiro', unidades_accion = 10 "
                  "WHERE alerta_id = %s", (anterior,))
    _recalcular(url)
    assert [(a[1], a[2], a[3]) for a in _alertas(url, producto)] == [(FK_AYER, "automatica", "atendida"),
                                                                     (FK_HOY, "automatica", "pendiente")]


@pytest.mark.requisito("RF-37", "RF-39")
def test_reaplicar_esquema_conserva_areas_y_alertas(bd):  # RF-37, RF-39
    """Los scripts son idempotentes: volver a aplicarlos no borra áreas ni instrucciones."""
    url = bd["url"]
    consulta = ("SELECT (SELECT count(*) FROM app.usuario_area), "
                "(SELECT count(*) FROM app.alerta WHERE instruccion IS NOT NULL), "
                "(SELECT count(*) FROM app.alerta)")
    antes = _uno(url, consulta)
    assert antes[1] > 0
    aplicar_esquema(url)
    assert _uno(url, consulta) == antes
    indices = {r[0] for r in _todos(url, "SELECT indexname FROM pg_indexes WHERE tablename = 'alerta'")}
    assert "uq_alerta_automatica" in indices and "uq_alerta" not in indices


@pytest.mark.requisito("RF-36", "RF-39")
def test_etl_no_borra_alertas_con_instruccion(bd):  # RF-36, RF-39
    """Al bajar el riesgo, el ETL borra las automáticas sin instrucción pero conserva las instruidas."""
    url, u = bd["url"], bd["u"]
    instruida = _producto_libre(url)
    de_jefatura = _producto_libre(url, nivel="bajo")
    _enviar(url, instruida, "retirar", u["jefa"])
    _enviar(url, de_jefatura, "revisar", u["jefa"])
    categoria = _uno(url, "SELECT categoria_codigo FROM dw.dim_producto WHERE producto_key = %s", (instruida,))[0]
    cambiar_umbral = ("UPDATE app.umbral_riesgo SET umbral_alto = %s "
                      "WHERE categoria_id = (SELECT categoria_id FROM app.categoria WHERE codigo = %s)")
    with psycopg.connect(url) as c:
        alto_original = c.execute("SELECT umbral_alto FROM app.umbral_riesgo u JOIN app.categoria c "
                                  "USING (categoria_id) WHERE c.codigo = %s", (categoria,)).fetchone()[0]
        c.execute(cambiar_umbral, (1, categoria))    # casi nada de la categoría queda en riesgo alto
    try:
        _recalcular(url)
        assert [a[4] for a in _alertas(url, instruida)] == ["retirar"]
        assert [(a[2], a[4]) for a in _alertas(url, de_jefatura)] == [("jefatura", "revisar")]
        sobrantes = _uno(url, """
            SELECT count(*) FROM app.alerta a
            JOIN dw.dim_producto p USING (producto_key)
            JOIN dw.hechos_riesgo r ON r.producto_key = a.producto_key AND r.fecha_key = a.fecha_key
            WHERE a.fecha_key = %s AND p.categoria_codigo = %s AND r.nivel <> 'alto'
              AND a.origen = 'automatica' AND a.estado = 'pendiente' AND a.instruccion IS NULL""",
                         (FK_HOY, categoria))[0]
        assert sobrantes == 0
    finally:
        with psycopg.connect(url) as c:
            c.execute(cambiar_umbral, (alto_original, categoria))
        _recalcular(url)
