"""Áreas por usuario (RF-37), filtrado por área (RF-38) y alertas de la jefatura (RF-39)."""
import psycopg
import pytest
from psycopg.rows import dict_row

from .conftest import CLAVE, URL


def _bd(sql, params=None):
    with psycopg.connect(URL, row_factory=dict_row) as c:
        cur = c.execute(sql, params)
        return cur.fetchall() if cur.description else None


def _usuario(cliente, admin, username, areas, rol="operativo"):
    """Crea un usuario con sus áreas y devuelve (usuario_id, cabecera con su token)."""
    u = cliente.post("/usuarios", headers=admin, json={"username": username, "nombre": username.title(),
                                                       "rol": rol, "clave": CLAVE}).json()
    assert cliente.put(f"/usuarios/{u['usuario_id']}/areas", headers=admin, json={"areas": areas}).status_code == 200
    token = cliente.post("/auth/login", data={"username": username, "password": CLAVE}).json()["access_token"]
    return u["usuario_id"], {"Authorization": f"Bearer {token}"}


def _producto_sin_alertas(nivel="bajo", con_lotes=False, excluir_categoria=None):
    """Un producto del último cálculo que ninguna prueba ha tocado (sin alertas)."""
    fila = _bd("""
        SELECT p.sku, p.categoria_codigo, r.producto_key FROM dw.hechos_riesgo r
        JOIN dw.dim_producto p USING (producto_key)
        WHERE r.fecha_key = (SELECT max(fecha_key) FROM dw.hechos_riesgo) AND r.nivel = %s
          AND (NOT %s OR r.lotes > 0)
          AND (%s::text IS NULL OR p.categoria_codigo <> %s::text)
          AND NOT EXISTS (SELECT 1 FROM app.alerta a WHERE a.producto_key = r.producto_key)
        ORDER BY p.sku LIMIT 1""", (nivel, con_lotes, excluir_categoria, excluir_categoria))
    assert fila, f"no quedan productos de nivel {nivel} sin alertas en los datos de prueba"
    return fila[0]


def _alerta_automatica_libre():
    """Una alerta automática del último cálculo, pendiente y sin instrucción."""
    fila = _bd("""
        SELECT a.alerta_id, p.sku FROM app.alerta a JOIN dw.dim_producto p USING (producto_key)
        WHERE a.origen = 'automatica' AND a.estado = 'pendiente' AND a.instruccion IS NULL
          AND a.fecha_key = (SELECT max(fecha_key) FROM dw.hechos_riesgo)
        ORDER BY a.alerta_id LIMIT 1""")
    assert fila, "no quedan alertas automáticas sin usar en los datos de prueba"
    return fila[0]


# ---------------------------------------------------------------- RF-37: áreas por usuario

@pytest.mark.requisito("RF-37")
def test_login_y_yo_incluyen_las_areas(cliente, operario_lacteos, operario):  # RF-37
    """El inicio de sesión y GET /auth/yo devuelven las áreas del usuario."""
    r = cliente.post("/auth/login", data={"username": "operario_lacteos", "password": CLAVE}).json()
    assert r["usuario"]["areas"] == [{"codigo": "lacteos", "nombre": "Lácteos"}]
    assert cliente.get("/auth/yo", headers=operario_lacteos).json()["areas"] == [
        {"codigo": "lacteos", "nombre": "Lácteos"}]
    assert len(cliente.get("/auth/yo", headers=operario).json()["areas"]) == 9


@pytest.mark.requisito("RF-37")
def test_listar_areas(cliente, operario_sin_areas):  # RF-37
    """Cualquier usuario con sesión obtiene las áreas (categorías activas)."""
    areas = cliente.get("/areas", headers=operario_sin_areas).json()
    assert len(areas) == 9 and {"codigo": "carnes", "nombre": "Carnes"} in areas
    assert cliente.get("/areas").status_code == 401


@pytest.mark.requisito("RF-37")
def test_jefatura_lista_usuarios_con_sus_areas(cliente, jefa, operario):  # RF-37
    """La jefatura lista los usuarios con sus áreas; el operativo no puede."""
    usuarios = {u["username"]: u for u in cliente.get("/usuarios", headers=jefa).json()}
    assert [a["codigo"] for a in usuarios["operario_lacteos"]["areas"]] == ["lacteos"]
    assert usuarios["operario_sin_areas"]["areas"] == []
    assert cliente.get("/usuarios", headers=operario).status_code == 403


@pytest.mark.requisito("RF-37")
def test_jefatura_asigna_areas(cliente, jefa, admin):  # RF-37
    """PUT /usuarios/{id}/areas reemplaza las áreas y guarda quién las asignó."""
    u = cliente.post("/usuarios", headers=admin, json={"username": "repositor_areas", "nombre": "Repositor",
                                                       "clave": CLAVE}).json()
    ruta = f"/usuarios/{u['usuario_id']}/areas"
    r = cliente.put(ruta, headers=jefa, json={"areas": ["Carnes", "lacteos", "carnes"]})
    assert r.status_code == 200
    assert [a["codigo"] for a in r.json()["areas"]] == ["carnes", "lacteos"]
    jefa_id = cliente.get("/auth/yo", headers=jefa).json()["usuario_id"]
    asignadas = _bd("SELECT asignada_por FROM app.usuario_area WHERE usuario_id = %s", (u["usuario_id"],))
    assert [a["asignada_por"] for a in asignadas] == [jefa_id, jefa_id]

    r = cliente.put(ruta, headers=admin, json={"areas": ["quesos"]})   # reemplaza, no agrega
    assert [a["codigo"] for a in r.json()["areas"]] == ["quesos"]
    assert cliente.put(ruta, headers=jefa, json={"areas": []}).json()["areas"] == []


@pytest.mark.requisito("RF-37")
def test_asignar_areas_errores(cliente, jefa, operario):  # RF-37
    """Código inexistente → 422 sin cambiar nada; usuario inexistente → 404; operativo → 403."""
    lacteos_id = _bd("SELECT usuario_id FROM app.usuario WHERE username = 'operario_lacteos'")[0]["usuario_id"]
    r = cliente.put(f"/usuarios/{lacteos_id}/areas", headers=jefa, json={"areas": ["carnes", "flores"]})
    assert r.status_code == 422 and "flores" in r.json()["detail"]
    usuarios = {u["username"]: u for u in cliente.get("/usuarios", headers=jefa).json()}
    assert [a["codigo"] for a in usuarios["operario_lacteos"]["areas"]] == ["lacteos"]
    assert cliente.put("/usuarios/999999/areas", headers=jefa, json={"areas": ["carnes"]}).status_code == 404
    assert cliente.put(f"/usuarios/{lacteos_id}/areas", headers=operario,
                       json={"areas": ["carnes"]}).status_code == 403


# ---------------------------------------------------------------- RF-38: filtrado por área

@pytest.mark.requisito("RF-38")
def test_riesgo_filtrado_por_area(cliente, jefa, operario_lacteos, operario_sin_areas):  # RF-38
    """El operativo recibe solo los productos de sus áreas, con el resumen contado igual."""
    todo = cliente.get("/riesgo", headers=jefa).json()
    lacteos = cliente.get("/riesgo", headers=operario_lacteos).json()
    esperados = [p["sku"] for p in todo["productos"] if p["categoria"] == "Lácteos"]
    assert esperados and [p["sku"] for p in lacteos["productos"]] == esperados
    niveles = lacteos["resumen"]["alto"] + lacteos["resumen"]["medio"] + lacteos["resumen"]["bajo"]
    assert lacteos["total"] == niveles == len(esperados) < todo["total"]
    assert lacteos["fecha_calculo"] == todo["fecha_calculo"]

    vacio = cliente.get("/riesgo", headers=operario_sin_areas).json()
    assert vacio["productos"] == [] and vacio["total"] == 0
    assert vacio["resumen"] == {"alto": 0, "medio": 0, "bajo": 0, "sin_historial": 0}


@pytest.mark.requisito("RF-38")
def test_busqueda_filtrada_por_area(cliente, jefa, operario_lacteos):  # RF-38
    todos = cliente.get("/productos", params={"limite": 500}, headers=jefa).json()
    propios = cliente.get("/productos", params={"limite": 500}, headers=operario_lacteos).json()
    assert {p["categoria"] for p in propios} == {"Lácteos"}
    assert len(propios) == sum(p["categoria"] == "Lácteos" for p in todos) < len(todos)


@pytest.mark.requisito("RF-38")
def test_detalle_e_historial_solo_de_sus_areas(cliente, jefa, admin, operario_lacteos,
                                               operario_sin_areas):  # RF-38
    """Un operativo abre el detalle y el historial de los productos de sus áreas; los de otra
    área responden 403, como las alertas ajenas. La jefatura y el administrador ven todos."""
    todos = cliente.get("/productos", params={"limite": 500}, headers=jefa).json()
    propio = next(p["sku"] for p in todos if p["categoria"] == "Lácteos")
    ajeno = next(p["sku"] for p in todos if p["categoria"] != "Lácteos")
    for ruta in (f"/productos/{propio}", f"/productos/{propio}/historial"):
        assert cliente.get(ruta, headers=operario_lacteos).status_code == 200, ruta
    for ruta in (f"/productos/{ajeno}", f"/productos/{ajeno}/historial"):
        r = cliente.get(ruta, headers=operario_lacteos)
        assert (r.status_code, r.json()["detail"]) == (403, "El producto no es de sus áreas"), ruta
        assert cliente.get(ruta, headers=operario_sin_areas).status_code == 403, ruta
        assert cliente.get(ruta, headers=jefa).status_code == 200, ruta
        assert cliente.get(ruta, headers=admin).status_code == 200, ruta
    # Un SKU inexistente sigue respondiendo 404, también para el operativo
    assert cliente.get("/productos/00000000", headers=operario_lacteos).status_code == 404


@pytest.mark.requisito("RF-38")
def test_alertas_filtradas_por_area(cliente, jefa, admin, operario_sin_areas):  # RF-38
    """El operativo ve solo las alertas de sus áreas; la jefatura todas, y puede filtrar con ?area=."""
    todas = cliente.get("/alertas", headers=jefa).json()
    assert todas
    area = todas[0]["area"]
    _, propio = _usuario(cliente, admin, "op_area_" + area, [area])
    esperadas = [a["alerta_id"] for a in todas if a["area"] == area]
    assert [a["alerta_id"] for a in cliente.get("/alertas", headers=propio).json()] == esperadas
    assert [a["alerta_id"] for a in cliente.get("/alertas", params={"area": area}, headers=jefa).json()] \
        == esperadas
    assert len(esperadas) < len(todas) or len({a["area"] for a in todas}) == 1
    assert cliente.get("/alertas", headers=operario_sin_areas).json() == []


@pytest.mark.requisito("RF-38")
def test_operativo_no_cambia_alertas_de_otra_area(cliente, jefa, operario_lacteos):  # RF-38
    """PATCH sobre una alerta de otra área responde 403 y no la modifica."""
    sku = _producto_sin_alertas(excluir_categoria="lacteos")["sku"]
    alerta = cliente.post("/alertas", headers=jefa, json={"sku": sku, "instruccion": "revisar"}).json()
    r = cliente.patch(f"/alertas/{alerta['alerta_id']}", headers=operario_lacteos,
                      json={"estado": "atendida", "accion": "retiro"})
    assert r.status_code == 403
    assert alerta["alerta_id"] not in {a["alerta_id"] for a in
                                       cliente.get("/alertas", headers=operario_lacteos).json()}
    assert _bd("SELECT estado FROM app.alerta WHERE alerta_id = %s", (alerta["alerta_id"],))[0]["estado"] \
        == "pendiente"


# ---------------------------------------------------------------- RF-39: alertas de la jefatura

@pytest.mark.requisito("RF-39")
def test_jefatura_envia_alerta_nueva_y_agrega_instruccion(cliente, jefa, admin):  # RF-39
    """Sin alerta abierta se crea una de la jefatura; un segundo envío se agrega a la misma."""
    producto = _producto_sin_alertas(con_lotes=True)
    r = cliente.post("/alertas", headers=jefa, json={"sku": producto["sku"], "instruccion": "reubicar",
                                                     "comentario": "Mover a la entrada"})
    assert r.status_code == 200
    a = r.json()
    assert (a["sku"], a["origen"], a["estado"], a["instruccion"], a["comentario"], a["enviada_por"]) == \
        (producto["sku"], "jefatura", "pendiente", "reubicar", "Mover a la entrada", "Jefa")
    assert a["area"] == producto["categoria_codigo"] and a["unidad_medida"] and a["enviada_en"]

    lote = cliente.get(f"/productos/{producto['sku']}", headers=jefa).json()["lotes"][0]["lote"]
    r = cliente.post("/alertas", headers=admin, json={"sku": producto["sku"], "instruccion": "retirar",
                                                      "lote": lote.lower()})
    b = r.json()
    assert b["alerta_id"] == a["alerta_id"]                         # no se duplica
    assert (b["instruccion"], b["comentario"], b["lote"], b["enviada_por"]) == ("retirar", None, lote, "Admin")


@pytest.mark.requisito("RF-39")
def test_instruccion_sobre_alerta_automatica_revisada(cliente, jefa, operario):  # RF-39
    """La instrucción se agrega a la alerta automática abierta, que vuelve a quedar pendiente."""
    alerta = _alerta_automatica_libre()
    cliente.patch(f"/alertas/{alerta['alerta_id']}", headers=operario, json={"estado": "revisada"})
    r = cliente.post("/alertas", headers=jefa, json={"sku": alerta["sku"], "instruccion": "rebajar"}).json()
    assert r["alerta_id"] == alerta["alerta_id"]
    assert (r["origen"], r["estado"], r["instruccion"], r["atendida_por"]) == \
        ("automatica", "pendiente", "rebajar", None)


@pytest.mark.requisito("RF-39")
def test_enviar_alerta_errores(cliente, jefa, operario):  # RF-39
    """Operativo → 403; SKU inexistente o sin cálculo → 404; lote inexistente o instrucción inválida → 422."""
    sku = _producto_sin_alertas()["sku"]
    assert cliente.post("/alertas", headers=operario, json={"sku": sku, "instruccion": "retirar"}).status_code == 403
    r = cliente.post("/alertas", headers=jefa, json={"sku": "00000000", "instruccion": "retirar"})
    assert r.status_code == 404 and r.json()["detail"] == "No existe el producto"
    r = cliente.post("/alertas", headers=jefa, json={"sku": sku, "instruccion": "retirar", "lote": "NO-EXISTE"})
    assert r.status_code == 422 and "NO-EXISTE" in r.json()["detail"]
    assert cliente.post("/alertas", headers=jefa, json={"sku": sku, "instruccion": "tirar"}).status_code == 422
    assert _bd("SELECT count(*) AS n FROM app.alerta a JOIN dw.dim_producto p USING (producto_key) "
               "WHERE p.sku = %s", (sku,))[0]["n"] == 0                  # los errores no dejan nada

    _bd("""INSERT INTO dw.dim_producto (sku, descripcion, unidad_medida, costo_unitario, categoria_codigo,
                                         categoria_nombre, dias_anticipacion)
           VALUES ('20777777', 'Producto sin cálculo', 'UN', 100, 'lacteos', 'Lácteos', 3)""")
    try:
        r = cliente.post("/alertas", headers=jefa, json={"sku": "20777777", "instruccion": "revisar"})
        assert r.status_code == 404 and r.json()["detail"] == "El producto no tiene índice de riesgo calculado"
    finally:
        _bd("DELETE FROM dw.dim_producto WHERE sku = '20777777'")


@pytest.mark.requisito("RF-39")
def test_atender_registra_la_accion(cliente, operario):  # RF-39
    """Atendida exige la acción; se guardan acción, unidades y comentario, y se limpian al pasar a revisada."""
    alerta = _alerta_automatica_libre()
    ruta = f"/alertas/{alerta['alerta_id']}"
    r = cliente.patch(ruta, headers=operario, json={"estado": "atendida"})
    assert r.status_code == 422 and r.json()["detail"] == "Indique la acción realizada"
    r = cliente.patch(ruta, headers=operario, json={"estado": "atendida", "accion": "sin_accion", "unidades": 3})
    assert r.status_code == 422 and "unidades deben ser 0" in r.json()["detail"]
    assert cliente.patch(ruta, headers=operario, json={"estado": "atendida", "accion": "retiro",
                                                       "unidades": -1}).status_code == 422
    assert cliente.patch(ruta, headers=operario, json={"estado": "atendida", "accion": "botar"}).status_code == 422

    r = cliente.patch(ruta, headers=operario, json={"estado": "atendida", "accion": "rebaja", "unidades": 12.5,
                                                    "comentario": "Rebajado al 50 %"}).json()
    assert (r["estado"], r["accion"], r["unidades_accion"], r["comentario_atencion"], r["atendida_por"]) == \
        ("atendida", "rebaja", 12.5, "Rebajado al 50 %", "Operario")

    r = cliente.patch(ruta, headers=operario, json={"estado": "revisada", "accion": "retiro", "unidades": 4}).json()
    assert (r["estado"], r["accion"], r["unidades_accion"], r["comentario_atencion"]) == \
        ("revisada", None, None, None)


@pytest.mark.requisito("RF-39")
def test_alertas_con_instruccion_de_dias_anteriores(cliente, jefa, operario):  # RF-39
    """Por defecto se listan las del último cálculo más las instrucciones sin atender de días anteriores."""
    instruida = _producto_sin_alertas()
    jefa_id = cliente.get("/auth/yo", headers=jefa).json()["usuario_id"]
    fecha_anterior = _bd("SELECT max(fecha_key) AS fk FROM dw.dim_tiempo "
                         "WHERE fecha_key < (SELECT max(fecha_key) FROM dw.hechos_riesgo)")[0]["fk"]
    con_instruccion = _bd("""
        INSERT INTO app.alerta (producto_key, fecha_key, indice_riesgo, unidades_riesgo,
                                instruccion, enviada_por, enviada_en)
        VALUES (%s, %s, 0.8, 10, 'retirar', %s, now()) RETURNING alerta_id""",
        (instruida["producto_key"], fecha_anterior, jefa_id))[0]["alerta_id"]
    vieja = _producto_sin_alertas()
    sin_instruccion = _bd("""
        INSERT INTO app.alerta (producto_key, fecha_key, indice_riesgo, unidades_riesgo)
        VALUES (%s, %s, 0.8, 10) RETURNING alerta_id""", (vieja["producto_key"], fecha_anterior))[0]["alerta_id"]

    def ids(**params):
        return {a["alerta_id"] for a in cliente.get("/alertas", params=params, headers=operario).json()}

    assert con_instruccion in ids() and sin_instruccion not in ids()
    cliente.patch(f"/alertas/{con_instruccion}", headers=operario, json={"estado": "atendida", "accion": "retiro",
                                                                        "unidades": 10})
    assert con_instruccion not in ids()                            # atendida: ya no se arrastra
    assert {con_instruccion, sin_instruccion} <= ids(solo_ultimo_calculo="false")
