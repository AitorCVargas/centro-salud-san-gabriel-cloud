"""Prueba de humo contra la base real del contenedor: docker compose exec app sh -c "pip install -q pytest && pytest -q" """
import os
import random

import pytest

from app import app, consultar

CLAVE = os.environ["INIT_PASSWORD"]


def entrar(usuario, clave=CLAVE):
    c = app.test_client()
    c.get("/login")
    with c.session_transaction() as s:
        token = s["csrf"]
    r = c.post("/login", data={"usuario": usuario, "clave": clave, "csrf": token})
    return c, r


def token(c):
    c.get("/")  # al renderizar una página se genera el token CSRF
    with c.session_transaction() as s:
        return s["csrf"]


def test_health():
    assert app.test_client().get("/health").data == b"ok"


def test_sin_sesion_redirige_a_login():
    r = app.test_client().get("/pacientes")
    assert r.status_code == 302 and "/login" in r.headers["Location"]


def test_clave_incorrecta_no_entra():
    c, r = entrar("admin", "clave-equivocada")
    assert r.status_code == 200 and c.get("/pacientes").status_code == 302


def test_post_sin_csrf_se_rechaza():
    c, _ = entrar("admin")
    assert c.post("/pacientes/nuevo", data={"dni": "12345678"}).status_code == 400


def test_alta_paciente_duplicado_y_historial():
    c, _ = entrar("recepcion")
    dni = str(random.randint(10_000_000, 99_999_999))
    datos = {"dni": dni, "nombres": "Prueba", "apellidos": "Test", "fecha_nac": "2000-01-01",
             "telefono": "", "csrf": token(c)}
    assert c.post("/pacientes/nuevo", data=datos).status_code == 302
    assert "Ya existe" in c.post("/pacientes/nuevo", data=datos, follow_redirects=True).get_data(as_text=True)
    with app.app_context():
        pid = consultar("SELECT id FROM pacientes WHERE dni = %s", (dni,))[0]["id"]
    assert c.get(f"/pacientes/{pid}/historial").status_code == 200
    admin, _ = entrar("admin")
    assert admin.post(f"/pacientes/{pid}/eliminar", data={"csrf": token(admin)}).status_code == 302


def test_recepcion_no_registra_atenciones():
    c, _ = entrar("recepcion")
    assert c.get("/atenciones/nuevo").status_code == 403


def test_medico_no_gestiona_medicos():
    c, _ = entrar("medico")
    assert c.get("/medicos/nuevo").status_code == 403


def test_adjunto_se_sube_y_se_descarga():
    import io
    c, _ = entrar("medico")
    with app.app_context():
        pid = consultar("SELECT id FROM pacientes ORDER BY id LIMIT 1")[0]["id"]
        mid = consultar("SELECT id FROM medicos ORDER BY id LIMIT 1")[0]["id"]
    datos = {"paciente_id": pid, "medico_id": mid, "diagnostico": "Prueba adjunto", "observaciones": "",
             "csrf": token(c), "archivo": (io.BytesIO(b"%PDF-1.4 contenido de prueba"), "examen.pdf")}
    assert c.post("/atenciones/nuevo", data=datos, content_type="multipart/form-data").status_code == 302
    with app.app_context():
        aid = consultar("SELECT id FROM atenciones WHERE diagnostico = 'Prueba adjunto' ORDER BY id DESC LIMIT 1")[0]["id"]
    r = c.get(f"/atenciones/{aid}/archivo")
    assert r.status_code == 200 and b"contenido de prueba" in r.data
    assert "examen.pdf" in r.headers["Content-Disposition"]
    admin, _ = entrar("admin")
    assert admin.post(f"/atenciones/{aid}/eliminar", data={"csrf": token(admin)}).status_code == 302
