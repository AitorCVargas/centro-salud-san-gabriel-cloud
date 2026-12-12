import os
import secrets
from datetime import date, datetime

import psycopg
from flask import (Flask, Response, abort, flash, g, redirect,
                   render_template, request, session, url_for)
from psycopg.rows import dict_row
from werkzeug.security import check_password_hash

import storage
from entities import ENTIDADES

app = Flask(__name__)
app.config.update(
    SECRET_KEY=os.environ["SECRET_KEY"],
    SESSION_COOKIE_HTTPONLY=True,
    SESSION_COOKIE_SAMESITE="Lax",
    SESSION_COOKIE_SECURE=os.environ.get("SESSION_SECURE") == "1",
    MAX_CONTENT_LENGTH=5 * 1024 * 1024,
)
PUBLICOS = {"login", "health", "static"}


# ---------- base de datos ----------
def db():
    if "db" not in g:
        g.db = psycopg.connect(os.environ["DATABASE_URL"], row_factory=dict_row)
    return g.db


@app.teardown_appcontext
def cerrar_db(_exc):
    conn = g.pop("db", None)
    if conn is not None:
        conn.close()


def consultar(sql, params=None):
    with db().cursor() as cur:
        cur.execute(sql, params)
        return cur.fetchall()


def uno(sql, params=None):
    filas = consultar(sql, params)
    return filas[0] if filas else None


# ---------- sesión y CSRF ----------
@app.context_processor
def globales():
    if "csrf" not in session:
        session["csrf"] = secrets.token_hex(16)
    return {"csrf": session["csrf"], "entidades": ENTIDADES,
            "rol": session.get("rol"), "usuario": session.get("usuario")}


@app.before_request
def csrf_y_sesion():
    if request.method == "POST":
        token = session.get("csrf")
        if not token or not secrets.compare_digest(token, request.form.get("csrf", "")):
            abort(400)
    if request.endpoint not in PUBLICOS and "usuario" not in session:
        return redirect(url_for("login"))


@app.after_request
def cabeceras(resp):
    resp.headers["X-Content-Type-Options"] = "nosniff"
    resp.headers["X-Frame-Options"] = "DENY"
    return resp


@app.get("/health")
def health():
    try:
        consultar("SELECT 1")
    except psycopg.Error:
        return "db error", 503
    return "ok"


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        u = uno("SELECT usuario, clave_hash, rol FROM usuarios WHERE usuario = %s",
                (request.form.get("usuario", "").strip(),))
        if u and check_password_hash(u["clave_hash"], request.form.get("clave", "")):
            session.clear()
            session.update(usuario=u["usuario"], rol=u["rol"])
            return redirect(url_for("inicio"))
        flash("Usuario o clave incorrectos", "error")
    return render_template("login.html")


@app.post("/logout")
def logout():
    session.clear()
    return redirect(url_for("login"))


@app.get("/")
def inicio():
    conteos = uno("""SELECT (SELECT count(*) FROM pacientes) AS pacientes,
                            (SELECT count(*) FROM citas WHERE estado = 'programada') AS citas,
                            (SELECT count(*) FROM atenciones) AS atenciones""")
    proximas = consultar("""SELECT to_char(c.fecha_hora, 'YYYY-MM-DD HH24:MI') AS fecha, p.id AS paciente_id,
                                   p.apellidos || ', ' || p.nombres AS paciente, m.apellidos AS medico, c.motivo
                            FROM citas c JOIN pacientes p ON p.id = c.paciente_id
                                         JOIN medicos m ON m.id = c.medico_id
                            WHERE c.estado = 'programada' AND c.fecha_hora >= now()
                            ORDER BY c.fecha_hora LIMIT 6""")
    return render_template("index.html", conteos=conteos, proximas=proximas)


# ---------- CRUD genérico ----------
def entidad(nombre):
    return ENTIDADES.get(nombre) or abort(404)


def opciones(c):
    o = c["opciones"]
    if isinstance(o, str):
        return [(r["id"], r["t"]) for r in consultar(o)]
    return o or []


def valores_de_fila(fila):
    salida = {}
    for k, v in fila.items():
        if isinstance(v, datetime):
            v = v.strftime("%Y-%m-%dT%H:%M")
        elif isinstance(v, date):
            v = v.isoformat()
        salida[k] = v
    return salida


def leer_form(cfg):
    vals = {}
    for c in cfg["campos"]:
        v = request.form.get(c["col"], "").strip() or None
        if v is None and c["req"]:
            raise ValueError(f"Falta el campo: {c['label']}")
        vals[c["col"]] = v
    return vals


def guardar(cfg, reg_id, actual):
    vals = leer_form(cfg)
    archivo = request.files.get("archivo")
    nueva_key = None
    if cfg.get("archivo") and archivo and archivo.filename:
        nueva_key = storage.subir(archivo)
        vals["archivo_key"] = nueva_key
    tabla = cfg["tabla"]  # viene de entities.py, nunca del usuario
    if reg_id is None:
        cols = list(vals)
        marcas = ", ".join(f"%({c})s" for c in cols)
        sql = f"INSERT INTO {tabla} ({', '.join(cols)}) VALUES ({marcas})"
    else:
        sql = f"UPDATE {tabla} SET {', '.join(f'{c} = %({c})s' for c in vals)} WHERE id = %(_id)s"
        vals["_id"] = reg_id
    try:
        with db().cursor() as cur:
            cur.execute(sql, vals)
        db().commit()
    except psycopg.Error:
        db().rollback()
        if nueva_key:
            storage.borrar(nueva_key)
        raise
    if actual and nueva_key and actual.get("archivo_key"):
        storage.borrar(actual["archivo_key"])


@app.get("/<nombre>")
def listar(nombre):
    cfg = entidad(nombre)
    q = request.args.get("q", "").strip()
    filas = consultar(cfg["listar"], {"q": f"%{q}%"})
    return render_template("lista.html", nombre=nombre, cfg=cfg, filas=filas, q=q,
                           puede_editar=session["rol"] in cfg["editan"])


@app.route("/<nombre>/nuevo", methods=["GET", "POST"])
@app.route("/<nombre>/<int:reg_id>/editar", methods=["GET", "POST"])
def formulario(nombre, reg_id=None):
    cfg = entidad(nombre)
    if session["rol"] not in cfg["editan"]:
        abort(403)
    actual = None
    if reg_id is not None:
        actual = uno(f"SELECT * FROM {cfg['tabla']} WHERE id = %s", (reg_id,)) or abort(404)
    valores = valores_de_fila(actual) if actual else {}
    if request.method == "POST":
        valores = request.form
        try:
            guardar(cfg, reg_id, actual)
            flash("Guardado correctamente", "ok")
            return redirect(url_for("listar", nombre=nombre))
        except (ValueError, storage.ErrorAlmacenamiento) as exc:
            flash(str(exc), "error")
        except psycopg.errors.UniqueViolation:
            flash("Ya existe ese dato (o el médico ya tiene una cita a esa hora)", "error")
        except psycopg.Error:
            app.logger.exception("Error guardando %s", nombre)
            flash("Datos no válidos", "error")
    campos = [dict(c, opciones=opciones(c)) for c in cfg["campos"]]
    return render_template("form.html", nombre=nombre, cfg=cfg, campos=campos,
                           valores=valores, editando=actual is not None)


@app.post("/<nombre>/<int:reg_id>/eliminar")
def eliminar(nombre, reg_id):
    cfg = entidad(nombre)
    if session["rol"] != "admin":
        abort(403)
    try:
        fila = uno(f"DELETE FROM {cfg['tabla']} WHERE id = %s RETURNING *", (reg_id,))
        db().commit()
    except psycopg.errors.ForeignKeyViolation:
        db().rollback()
        flash("No se puede eliminar: tiene registros relacionados", "error")
    else:
        if fila and fila.get("archivo_key"):
            storage.borrar(fila["archivo_key"])
        flash("Eliminado", "ok")
    return redirect(url_for("listar", nombre=nombre))


# ---------- historial y archivos ----------
@app.get("/pacientes/<int:reg_id>/historial")
def historial(reg_id):
    paciente = uno("SELECT *, date_part('year', age(fecha_nac))::int AS edad FROM pacientes WHERE id = %s", (reg_id,)) or abort(404)
    atenciones = consultar(
        """SELECT a.id, to_char(a.fecha, 'YYYY-MM-DD HH24:MI') AS fecha,
                  m.apellidos || ', ' || m.nombres AS medico, e.nombre AS especialidad,
                  a.diagnostico, a.observaciones, a.archivo_key
           FROM atenciones a JOIN medicos m ON m.id = a.medico_id
                             JOIN especialidades e ON e.id = m.especialidad_id
           WHERE a.paciente_id = %s ORDER BY a.fecha DESC""", (reg_id,))
    citas = consultar(
        """SELECT to_char(c.fecha_hora, 'YYYY-MM-DD HH24:MI') AS fecha_hora,
                  m.apellidos AS medico, c.estado, c.motivo
           FROM citas c JOIN medicos m ON m.id = c.medico_id
           WHERE c.paciente_id = %s ORDER BY c.fecha_hora DESC""", (reg_id,))
    return render_template("historial.html", paciente=paciente, atenciones=atenciones, citas=citas)


@app.get("/atenciones/<int:reg_id>/archivo")
def descargar(reg_id):
    fila = uno("SELECT archivo_key FROM atenciones WHERE id = %s", (reg_id,))
    if not fila or not fila["archivo_key"]:
        abort(404)
    try:
        obj = storage.obtener(fila["archivo_key"])
    except storage.ErrorAlmacenamiento:
        abort(502)
    nombre = fila["archivo_key"].rsplit("/", 1)[-1].split("-", 1)[-1]
    return Response(obj["Body"].iter_chunks(), mimetype=obj.get("ContentType", "application/octet-stream"),
                    headers={"Content-Disposition": f'attachment; filename="{nombre}"'})
