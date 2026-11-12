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
