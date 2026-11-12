"""RF-01, RNF-01 y RNF-02."""
from datetime import datetime, timedelta, timezone

import jwt
import psycopg
import pytest

from .conftest import CLAVE

PROTEGIDAS = ["/auth/yo", "/riesgo", "/productos", "/productos/20999999",
              "/productos/20999999/historial", "/alertas", "/usuarios"]


@pytest.mark.requisito("RF-01", "RNF-01")
def test_login_correcto_entrega_token_con_expiracion(cliente):
    r = cliente.post("/auth/login", data={"username": "operario", "password": CLAVE})
    assert r.status_code == 200
    cuerpo = r.json()
    assert cuerpo["token_type"] == "bearer" and cuerpo["expira_en"] == 480 * 60
    assert cuerpo["usuario"]["rol"] == "operativo"
    assert "password_hash" not in cuerpo["usuario"]
    carga = jwt.decode(cuerpo["access_token"], options={"verify_signature": False})
    assert carga["exp"] - carga["iat"] == 480 * 60


@pytest.mark.requisito("RF-01")
def test_usuario_sin_distinguir_mayusculas(cliente):
    assert cliente.post("/auth/login", data={"username": " OPERARIO ", "password": CLAVE}).status_code == 200


@pytest.mark.parametrize("usuario,clave", [("operario", "otra-clave"), ("no-existe", CLAVE), ("operario", "")])
@pytest.mark.requisito("RF-01")
def test_credenciales_incorrectas_se_rechazan(cliente, usuario, clave):
    r = cliente.post("/auth/login", data={"username": usuario, "password": clave})
    assert r.status_code in (401, 422)


@pytest.mark.requisito("RNF-01")
def test_mensaje_no_revela_si_el_usuario_existe(cliente):
    a = cliente.post("/auth/login", data={"username": "operario", "password": "mala-clave"}).json()
    b = cliente.post("/auth/login", data={"username": "fantasma", "password": "mala-clave"}).json()
    assert a == b


@pytest.mark.parametrize("ruta", PROTEGIDAS)
@pytest.mark.requisito("RNF-01")
def test_sin_sesion_no_hay_acceso(cliente, ruta):  # RNF-01
    assert cliente.get(ruta).status_code == 401


@pytest.mark.requisito("RNF-01")
def test_token_alterado_o_expirado(cliente, operario):
    token = operario["Authorization"].split()[1]
    assert cliente.get("/riesgo", headers={"Authorization": f"Bearer {token}x"}).status_code == 401
    vencido = jwt.encode({"sub": "1", "exp": datetime.now(timezone.utc) - timedelta(minutes=1)},
                         "clave-de-pruebas-que-no-se-usa-en-produccion-123456", algorithm="HS256")
    assert cliente.get("/riesgo", headers={"Authorization": f"Bearer {vencido}"}).status_code == 401
    otra_firma = jwt.encode({"sub": "1", "exp": datetime.now(timezone.utc) + timedelta(hours=1)},
                            "otra-clave-cualquiera-de-al-menos-32-caracteres", algorithm="HS256")
    assert cliente.get("/riesgo", headers={"Authorization": f"Bearer {otra_firma}"}).status_code == 401


@pytest.mark.requisito("RNF-02")
def test_contrasenas_guardadas_con_bcrypt(base):  # RNF-02
    with psycopg.connect(base) as c:
        hashes = [r[0] for r in c.execute("SELECT password_hash FROM app.usuario")]
    assert hashes and all(h.startswith("$2b$12$") and CLAVE not in h for h in hashes)


@pytest.mark.requisito("RNF-01")
def test_accesos_quedan_registrados(cliente, base):
    cliente.post("/auth/login", data={"username": "operario", "password": "intento-fallido"})
    with psycopg.connect(base) as c:
        exitos, fallos = c.execute("SELECT count(*) FILTER (WHERE exito), count(*) FILTER (WHERE NOT exito) "
                                   "FROM app.registro_acceso WHERE username = 'operario'").fetchone()
    assert exitos >= 1 and fallos >= 1


@pytest.mark.requisito("RF-01")
def test_yo(cliente, jefa):
    assert cliente.get("/auth/yo", headers=jefa).json()["username"] == "jefa"


@pytest.mark.requisito("RNF-01")
def test_usuario_desactivado_pierde_acceso_aunque_tenga_token(cliente, admin):
    r = cliente.post("/usuarios", headers=admin, json={"username": "temporal", "nombre": "Temporal",
                                                       "rol": "operativo", "clave": "OtraClave123"})
    assert r.status_code == 201
    token = cliente.post("/auth/login", data={"username": "temporal", "password": "OtraClave123"}).json()
    cabecera = {"Authorization": f"Bearer {token['access_token']}"}
    assert cliente.get("/riesgo", headers=cabecera).status_code == 200
    cliente.patch(f"/usuarios/{r.json()['usuario_id']}", headers=admin, json={"activo": False})
    assert cliente.get("/riesgo", headers=cabecera).status_code == 401
    assert cliente.post("/auth/login", data={"username": "temporal", "password": "OtraClave123"}).status_code == 401
