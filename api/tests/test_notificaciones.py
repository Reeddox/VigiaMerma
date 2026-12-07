"""Notificaciones push al personal de sala (RF-40).

Nunca se llama a Firebase real: el envío (`notificaciones._enviar`) se reemplaza por uno
simulado que guarda los mensajes.
"""
import dataclasses

import pytest

from app import notificaciones

from .test_areas_alertas import _bd, _producto_sin_alertas


class EnvioSimulado:
    """Reemplaza el envío a Firebase: guarda los mensajes o falla, según se pida."""

    def __init__(self, falla: bool = False):
        self.mensajes = []
        self.falla = falla

    def __call__(self, mensajes):
        if self.falla:
            raise RuntimeError("Firebase no responde")
        self.mensajes.extend(mensajes)
        return len(mensajes)


@pytest.fixture
def envio(monkeypatch):
    """Firebase "configurado" (con una ruta ficticia) y el envío simulado."""
    monkeypatch.setattr(notificaciones, "config",
                        dataclasses.replace(notificaciones.config, firebase_credenciales="clave-ficticia.json"))
    simulado = EnvioSimulado()
    monkeypatch.setattr(notificaciones, "_enviar", simulado)
    return simulado


@pytest.fixture
def sin_credenciales(monkeypatch):
    monkeypatch.setattr(notificaciones, "config",
                        dataclasses.replace(notificaciones.config, firebase_credenciales=""))
    simulado = EnvioSimulado()
    monkeypatch.setattr(notificaciones, "_enviar", simulado)
    return simulado


# ---------------------------------------------------------------- módulo de notificaciones

@pytest.mark.requisito("RF-40")
def test_tema_corresponde_al_area():  # RF-40
    """El tema de FCM es area_<código del área>, el mismo al que se suscribe la app."""
    assert notificaciones.tema_de_area("lacteos") == "area_lacteos"
    assert notificaciones.tema_de_area("frutas_verduras") == "area_frutas_verduras"
    for invalido in ("", "con espacio", "lácteos"):
        with pytest.raises(ValueError):
            notificaciones.tema_de_area(invalido)


@pytest.mark.requisito("RF-40")
def test_sin_credenciales_no_se_envia_nada(sin_credenciales):  # RF-40
    """Sin FIREBASE_CREDENCIALES no se llama a Firebase y no hay error."""
    assert not notificaciones.configuradas()
    assert notificaciones.enviar_a_area("lacteos", "Título", "Mensaje") is False
    assert sin_credenciales.mensajes == []


@pytest.mark.requisito("RF-40")
def test_error_de_envio_no_lanza_excepcion(envio, caplog):  # RF-40
    """Si Firebase falla, el envío devuelve False y el error queda en el log."""
    envio.falla = True
    assert notificaciones.enviar_a_area("lacteos", "Título", "Mensaje") is False
    assert "No se pudo enviar la notificación" in caplog.text


@pytest.mark.requisito("RF-40")
def test_mensaje_abre_alertas_y_se_recorta(envio):  # RF-40
    """La notificación lleva pestana=alertas para que la app abra esa pestaña, y un texto acotado."""
    assert notificaciones.enviar_a_areas(["carnes", "quesos"], "T" * 100, "M" * 500, {"tipo": "aviso"}) == 2
    assert [m.topic for m in envio.mensajes] == ["area_carnes", "area_quesos"]
    m = envio.mensajes[0]
    assert m.data == {"pestana": "alertas", "tipo": "aviso"}
    assert len(m.notification.title) == notificaciones.LARGO_TITULO
    assert len(m.notification.body) == notificaciones.LARGO_MENSAJE


# ---------------------------------------------------------------- POST /alertas

@pytest.mark.requisito("RF-39", "RF-40")
def test_instruccion_se_notifica_al_tema_del_area(cliente, jefa, envio):  # RF-39, RF-40
    """Al enviar una instrucción, se notifica al tema del área del producto, sin datos sensibles."""
    producto = _producto_sin_alertas()
    r = cliente.post("/alertas", headers=jefa, json={"sku": producto["sku"], "instruccion": "retirar",
                                                     "comentario": "Comentario interno"})
    assert r.status_code == 200
    alerta = r.json()
    assert len(envio.mensajes) == 1
    m = envio.mensajes[0]
    assert m.topic == f"area_{producto['categoria_codigo']}" == f"area_{alerta['area']}"
    assert m.notification.title == "Nueva instrucción: Retirar"
    assert m.notification.body == f"{alerta['descripcion']} · {alerta['categoria']}"
    assert "Comentario interno" not in m.notification.body
    assert m.data == {"pestana": "alertas", "tipo": "instruccion", "alerta_id": str(alerta["alerta_id"])}


@pytest.mark.requisito("RF-40")
def test_error_de_envio_no_rompe_post_alertas(cliente, jefa, envio):  # RF-40
    """Si Firebase falla, la alerta se crea igual y POST /alertas responde 200."""
    envio.falla = True
    producto = _producto_sin_alertas()
    r = cliente.post("/alertas", headers=jefa, json={"sku": producto["sku"], "instruccion": "revisar"})
    assert r.status_code == 200
    assert _bd("SELECT 1 FROM app.alerta WHERE alerta_id = %s", (r.json()["alerta_id"],))


@pytest.mark.requisito("RF-40")
def test_post_alertas_sin_credenciales_funciona_igual(cliente, jefa, sin_credenciales):  # RF-40
    """Sin Firebase configurado, la alerta se crea y no se intenta enviar nada."""
    producto = _producto_sin_alertas()
    r = cliente.post("/alertas", headers=jefa, json={"sku": producto["sku"], "instruccion": "rebajar"})
    assert r.status_code == 200
    assert sin_credenciales.mensajes == []


# ---------------------------------------------------------------- POST /notificaciones

@pytest.mark.requisito("RF-40")
def test_aviso_a_un_area(cliente, jefa, envio):  # RF-40
    """La jefatura envía un aviso al tema de un área (el código se acepta en mayúsculas)."""
    r = cliente.post("/notificaciones", headers=jefa,
                     json={"area": "Lacteos", "titulo": "Inventario", "mensaje": "Mañana se cuenta la sala"})
    assert r.status_code == 200
    assert r.json() == {"areas": ["lacteos"], "enviadas": 1, "configuradas": True}
    m = envio.mensajes[0]
    assert m.topic == "area_lacteos"
    assert (m.notification.title, m.notification.body) == ("Inventario", "Mañana se cuenta la sala")
    assert m.data == {"pestana": "alertas", "tipo": "aviso"}


@pytest.mark.requisito("RF-40")
def test_aviso_a_todas_las_areas_activas(cliente, admin, envio):  # RF-40
    """Con area="todas" se envía al tema de cada área activa (las de GET /areas)."""
    activas = sorted(a["codigo"] for a in cliente.get("/areas", headers=admin).json())
    r = cliente.post("/notificaciones", headers=admin,
                     json={"area": "todas", "titulo": "Aviso", "mensaje": "Reunión a las 9:00"})
    assert r.status_code == 200
    assert r.json()["areas"] == activas and r.json()["enviadas"] == len(activas) == 9
    assert sorted(m.topic for m in envio.mensajes) == [f"area_{a}" for a in activas]


@pytest.mark.requisito("RF-40")
def test_aviso_errores_y_permisos(cliente, jefa, operario, envio):  # RF-40
    """Operativo → 403; área inexistente → 404; título vacío → 422. En ningún caso se envía."""
    cuerpo = {"area": "lacteos", "titulo": "Aviso", "mensaje": "Texto"}
    assert cliente.post("/notificaciones", headers=operario, json=cuerpo).status_code == 403
    assert cliente.post("/notificaciones", json=cuerpo).status_code == 401
    assert cliente.post("/notificaciones", headers=jefa, json={**cuerpo, "area": "flores"}).status_code == 404
    assert cliente.post("/notificaciones", headers=jefa, json={**cuerpo, "titulo": "  "}).status_code == 422
    assert envio.mensajes == []


@pytest.mark.requisito("RF-40")
def test_aviso_sin_credenciales_o_con_error(cliente, jefa, sin_credenciales, monkeypatch):  # RF-40
    """Sin Firebase o si el envío falla, el aviso responde 200 con enviadas = 0."""
    cuerpo = {"area": "carnes", "titulo": "Aviso", "mensaje": "Texto"}
    r = cliente.post("/notificaciones", headers=jefa, json=cuerpo)
    assert r.status_code == 200 and r.json() == {"areas": ["carnes"], "enviadas": 0, "configuradas": False}

    monkeypatch.setattr(notificaciones, "config",
                        dataclasses.replace(notificaciones.config, firebase_credenciales="clave-ficticia.json"))
    sin_credenciales.falla = True
    r = cliente.post("/notificaciones", headers=jefa, json=cuerpo)
    assert r.status_code == 200 and r.json() == {"areas": ["carnes"], "enviadas": 0, "configuradas": True}
