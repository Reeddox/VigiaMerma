"""Comandos de administración: crear usuario, listar y cambiar contraseña."""
import pytest

from app.cli import main

pytestmark = pytest.mark.requisito("RNF-02")


def test_crear_listar_y_cambiar_clave(cliente, capsys):
    assert main(["crear-usuario", "--username", "Repositor9", "--nombre", "Repositor Nueve",
                 "--clave", "Inicial1234"]) == 0
    assert main(["listar-usuarios"]) == 0
    salida = capsys.readouterr().out
    assert "repositor9" in salida and "operativo" in salida and "Inicial1234" not in salida

    assert main(["cambiar-clave", "--username", "REPOSITOR9", "--clave", "Nueva123456"]) == 0
    assert cliente.post("/auth/login", data={"username": "repositor9", "password": "Inicial1234"}).status_code == 401
    assert cliente.post("/auth/login", data={"username": "repositor9", "password": "Nueva123456"}).status_code == 200


def test_cambiar_clave_de_usuario_inexistente_o_clave_corta(cliente):
    assert main(["cambiar-clave", "--username", "nadie", "--clave", "Nueva123456"]) == 1
    assert main(["cambiar-clave", "--username", "operario", "--clave", "corta"]) == 1


@pytest.mark.requisito("RF-37")
def test_asignar_areas_desde_la_terminal(cliente, capsys):  # RF-37
    """asignar-areas acepta códigos separados por coma o "todas", y listar-usuarios las muestra."""
    assert main(["crear-usuario", "--username", "omnicanal", "--nombre", "Omnicanal", "--clave", "Inicial1234"]) == 0
    assert main(["asignar-areas", "--username", "OMNICANAL", "--areas", "lacteos, carnes"]) == 0
    assert "Áreas de omnicanal: Carnes, Lácteos" in capsys.readouterr().out
    assert main(["asignar-areas", "--username", "omnicanal", "--areas", "todas"]) == 0
    capsys.readouterr()
    assert main(["listar-usuarios"]) == 0
    linea = next(l for l in capsys.readouterr().out.splitlines() if l.startswith("omnicanal "))
    assert "áreas: carnes,congelados,frutas_verduras,lacteos,panaderia,pasteleria,pescados," \
           "platos_preparados,quesos" in linea


@pytest.mark.requisito("RF-37")
def test_asignar_areas_con_errores(cliente, capsys):  # RF-37
    assert main(["asignar-areas", "--username", "nadie", "--areas", "lacteos"]) == 1
    assert main(["asignar-areas", "--username", "operario", "--areas", "lacteos,flores"]) == 1
    assert "flores" in capsys.readouterr().err
    assert main(["listar-usuarios"]) == 0
    linea = next(l for l in capsys.readouterr().out.splitlines() if l.startswith("operario "))
    assert "frutas_verduras" in linea                       # el error no cambió sus 9 áreas
