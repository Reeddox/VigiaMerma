"""Notificaciones push de riesgo alto después de la carga (RF-40).

Nunca se llama a Firebase real: el envío (`notificaciones._enviar`) se reemplaza por uno
simulado. Las pruebas de integración requieren TEST_DATABASE_URL.
"""
import shutil

import psycopg
import pytest

from merma_etl import carga, notificaciones
from merma_etl.db import aplicar_esquema, conectar, eliminar_esquema
from merma_etl.pipeline import ejecutar_etl

from .conftest import HOY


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
    monkeypatch.setenv("FIREBASE_CREDENCIALES", "clave-ficticia.json")
    simulado = EnvioSimulado()
    monkeypatch.setattr(notificaciones, "_enviar", simulado)
    return simulado


# ---------------------------------------------------------------- sin base de datos

@pytest.mark.requisito("RF-40")
def test_tema_corresponde_al_area():  # RF-40
    """El tema de FCM es area_<código del área>, el mismo al que se suscribe la app."""
    assert notificaciones.tema_de_area("lacteos") == "area_lacteos"
    assert notificaciones.tema_de_area("platos_preparados") == "area_platos_preparados"
    for invalido in ("", "con espacio", "lácteos"):
        with pytest.raises(ValueError):
            notificaciones.tema_de_area(invalido)


@pytest.mark.requisito("RF-40")
def test_texto_de_la_notificacion():  # RF-40
    """Una sola notificación por área, con la cantidad de productos y sin otros datos."""
    assert notificaciones.texto_riesgo_alto(3, "Lácteos") == "3 productos en riesgo alto en Lácteos"
    assert notificaciones.texto_riesgo_alto(1, "Carnes") == "1 producto en riesgo alto en Carnes"


@pytest.mark.requisito("RF-40")
def test_una_notificacion_por_area_con_alertas_nuevas(envio):  # RF-40
    """Se envía un mensaje por área con alertas nuevas; las áreas sin alertas nuevas se omiten."""
    enviadas = notificaciones.notificar_riesgo_alto([("carnes", "Carnes", 2), ("lacteos", "Lácteos", 0),
                                                     ("quesos", "Quesos", 1)])
    assert enviadas == 2
    assert [(m.topic, m.notification.body) for m in envio.mensajes] == [
        ("area_carnes", "2 productos en riesgo alto en Carnes"),
        ("area_quesos", "1 producto en riesgo alto en Quesos")]
    assert envio.mensajes[0].data == {"pestana": "alertas", "tipo": "riesgo_alto"}


@pytest.mark.requisito("RF-40")
def test_sin_credenciales_no_se_envia_nada(envio, monkeypatch):  # RF-40
    """Sin FIREBASE_CREDENCIALES no se llama a Firebase y no hay error."""
    monkeypatch.setenv("FIREBASE_CREDENCIALES", "")
    assert notificaciones.notificar_riesgo_alto([("carnes", "Carnes", 2)]) == 0
    assert envio.mensajes == []


@pytest.mark.requisito("RF-40")
def test_error_de_envio_no_lanza_excepcion(envio, caplog):  # RF-40
    """Si Firebase falla, se devuelve 0 y el error queda en el log."""
    envio.falla = True
    assert notificaciones.notificar_riesgo_alto([("carnes", "Carnes", 2)]) == 0
    assert "No se pudieron enviar" in caplog.text


# ---------------------------------------------------------------- con la carga del ETL

@pytest.fixture
def entrada(url_bd, datos_prueba, tmp_path):
    """Base recién creada y una carpeta con los archivos de prueba, sin cargar."""
    eliminar_esquema(url_bd)
    aplicar_esquema(url_bd)
    carpeta, _ = datos_prueba
    for f in carpeta.iterdir():
        shutil.copy(f, tmp_path)
    return tmp_path


def _automaticas_por_area(url):
    with psycopg.connect(url) as c:
        return [tuple(f) for f in c.execute("""
            SELECT 'area_' || p.categoria_codigo, count(*)::int FROM app.alerta a
            JOIN dw.dim_producto p USING (producto_key)
            WHERE a.origen = 'automatica' GROUP BY 1 ORDER BY 1""")]


@pytest.mark.integracion
@pytest.mark.requisito("RF-36", "RF-40")
def test_carga_notifica_una_vez_por_area(url_bd, entrada, envio):  # RF-36, RF-40
    """La carga envía una notificación por área con alertas automáticas nuevas, con su cantidad;
    repetir el cálculo del mismo día no vuelve a notificar."""
    resumen = ejecutar_etl(url_bd, entrada, hoy=HOY)
    esperadas = _automaticas_por_area(url_bd)
    assert esperadas, "los datos de prueba deben tener productos en riesgo alto"
    assert resumen.notificaciones_enviadas == len(esperadas)
    assert [m.topic for m in envio.mensajes] == [tema for tema, _ in esperadas]
    for m, (_, n) in zip(envio.mensajes, esperadas):
        assert m.notification.body.startswith(f"{n} producto")

    # Mismo día: las alertas solo se actualizan, no son nuevas
    envio.mensajes.clear()
    assert ejecutar_etl(url_bd, entrada, hoy=HOY).notificaciones_enviadas == 0
    with conectar(url_bd) as c:
        fecha, _, _ = carga.calcular_indice(c, None)
        assert carga.alertas_nuevas_por_area(c, fecha) == []
        c.commit()
    assert envio.mensajes == []


@pytest.mark.integracion
@pytest.mark.requisito("RF-40")
def test_error_de_envio_no_rompe_la_carga(url_bd, entrada, envio):  # RF-40
    """Si Firebase falla, la carga termina bien y las alertas quedan guardadas."""
    envio.falla = True
    resumen = ejecutar_etl(url_bd, entrada, hoy=HOY)
    assert resumen.estado in ("exitoso", "con_rechazos")
    assert resumen.alertas_generadas > 0 and resumen.notificaciones_enviadas == 0
    assert _automaticas_por_area(url_bd)
    with psycopg.connect(url_bd) as c:
        estado = c.execute("SELECT estado FROM app.etl_ejecucion WHERE ejecucion_id = %s",
                           (resumen.ejecucion_id,)).fetchone()[0]
    assert estado == resumen.estado


@pytest.mark.integracion
@pytest.mark.requisito("RF-40")
def test_carga_sin_credenciales_funciona_igual(url_bd, entrada, envio, monkeypatch):  # RF-40
    """Sin FIREBASE_CREDENCIALES la carga crea las alertas y no intenta enviar nada."""
    monkeypatch.setenv("FIREBASE_CREDENCIALES", "")
    resumen = ejecutar_etl(url_bd, entrada, hoy=HOY)
    assert resumen.alertas_generadas > 0 and resumen.notificaciones_enviadas == 0
    assert envio.mensajes == []
