"""Administración de usuarios y permisos por rol."""
import pytest

pytestmark = pytest.mark.requisito("RF-01", "RNF-01")


@pytest.mark.parametrize("quien", ["operario", "jefa"])
def test_solo_administrador_gestiona_usuarios(cliente, request, quien):
    """Crear y modificar usuarios es solo del administrador; la jefatura puede listarlos (RF-37)."""
    cabecera = request.getfixturevalue(quien)
    assert cliente.get("/usuarios", headers=cabecera).status_code == (403 if quien == "operario" else 200)
    assert cliente.post("/usuarios", headers=cabecera, json={"username": "x", "nombre": "X",
                                                             "clave": "ClaveLarga1"}).status_code == 403
    assert cliente.patch("/usuarios/1", headers=cabecera, json={"nombre": "Otro"}).status_code == 403


def test_administrador_crea_y_lista(cliente, admin):
    r = cliente.post("/usuarios", headers=admin, json={"username": "Repositor1", "nombre": "Repositor Uno",
                                                       "email": "repo1@ejemplo.cl", "clave": "Repositor123"})
    assert r.status_code == 201
    assert r.json()["username"] == "repositor1" and r.json()["rol"] == "operativo"
    assert "clave" not in r.json() and "password_hash" not in r.json()
    assert "repositor1" in {u["username"] for u in cliente.get("/usuarios", headers=admin).json()}


def test_usuario_duplicado(cliente, admin):
    datos = {"username": "duplicado", "nombre": "Dup", "clave": "Duplicado123"}
    assert cliente.post("/usuarios", headers=admin, json=datos).status_code == 201
    assert cliente.post("/usuarios", headers=admin, json=datos).status_code == 409


@pytest.mark.parametrize("datos", [
    {"username": "corto", "nombre": "C", "clave": "1234567"},           # clave corta
    {"username": "a b", "nombre": "Espacio", "clave": "ClaveLarga1"},   # usuario con espacio
    {"username": "rolraro", "nombre": "Rol", "clave": "ClaveLarga1", "rol": "gerente"},
    {"username": "correo", "nombre": "Correo", "clave": "ClaveLarga1", "email": "no-es-correo"},
])
def test_validacion_de_datos(cliente, admin, datos):
    assert cliente.post("/usuarios", headers=admin, json=datos).status_code == 422


def test_cambiar_clave_y_rol(cliente, admin):
    u = cliente.post("/usuarios", headers=admin, json={"username": "cambiante", "nombre": "Cambiante",
                                                       "clave": "Inicial1234"}).json()
    r = cliente.patch(f"/usuarios/{u['usuario_id']}", headers=admin, json={"rol": "jefatura", "clave": "Nueva12345"})
    assert r.json()["rol"] == "jefatura"
    assert cliente.post("/auth/login", data={"username": "cambiante", "password": "Inicial1234"}).status_code == 401
    assert cliente.post("/auth/login", data={"username": "cambiante", "password": "Nueva12345"}).status_code == 200


def test_administrador_no_puede_desactivarse(cliente, admin):
    yo = cliente.get("/auth/yo", headers=admin).json()
    assert cliente.patch(f"/usuarios/{yo['usuario_id']}", headers=admin, json={"activo": False}).status_code == 400
