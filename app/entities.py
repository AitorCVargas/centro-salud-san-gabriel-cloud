"""Definición de las 5 entidades: el CRUD genérico de app.py se arma a partir de esto."""


def campo(col, label, tipo="text", opciones=None, req=True):
    return {"col": col, "label": label, "tipo": tipo, "opciones": opciones, "req": req}


# Un SELECT como "opciones" llena un <select> con filas (id, t).
PACIENTES_OPC = "SELECT id, apellidos || ', ' || nombres AS t FROM pacientes ORDER BY 2"
MEDICOS_OPC = "SELECT id, apellidos || ', ' || nombres AS t FROM medicos ORDER BY 2"
ESPECIALIDADES_OPC = "SELECT id, nombre AS t FROM especialidades ORDER BY 2"
ESTADOS_CITA = [("programada", "Programada"), ("atendida", "Atendida"), ("cancelada", "Cancelada")]

ENTIDADES = {
    "pacientes": {
        "titulo": "Pacientes", "uno": "paciente", "alta": "Nuevo paciente",
        "tabla": "pacientes",
        "editan": {"admin", "recepcion"},
        "campos": [
            campo("dni", "DNI (8 dígitos)"),
            campo("nombres", "Nombres"),
            campo("apellidos", "Apellidos"),
            campo("fecha_nac", "Fecha de nacimiento", "date"),
            campo("telefono", "Teléfono", req=False),
        ],
        "listar": """SELECT id, dni, apellidos, nombres, fecha_nac, telefono FROM pacientes
                     WHERE dni ILIKE %(q)s OR apellidos ILIKE %(q)s OR nombres ILIKE %(q)s
                     ORDER BY apellidos, nombres LIMIT 200""",
    },
    "medicos": {
        "titulo": "Médicos", "uno": "médico", "alta": "Nuevo médico",
        "tabla": "medicos",
        "editan": {"admin"},
        "campos": [
            campo("cmp", "CMP"),
            campo("nombres", "Nombres"),
            campo("apellidos", "Apellidos"),
            campo("especialidad_id", "Especialidad", "select", ESPECIALIDADES_OPC),
        ],
        "listar": """SELECT m.id, m.cmp, m.apellidos, m.nombres, e.nombre AS especialidad
                     FROM medicos m JOIN especialidades e ON e.id = m.especialidad_id
                     WHERE m.apellidos ILIKE %(q)s OR e.nombre ILIKE %(q)s
                     ORDER BY m.apellidos LIMIT 200""",
    },
    "especialidades": {
        "titulo": "Especialidades", "uno": "especialidad", "alta": "Nueva especialidad",
        "tabla": "especialidades",
        "editan": {"admin"},
        "campos": [campo("nombre", "Nombre")],
        "listar": "SELECT id, nombre FROM especialidades WHERE nombre ILIKE %(q)s ORDER BY nombre",
    },
    "citas": {
        "titulo": "Citas", "uno": "cita", "alta": "Nueva cita",
        "tabla": "citas",
        "editan": {"admin", "recepcion"},
        "campos": [
            campo("paciente_id", "Paciente", "select", PACIENTES_OPC),
            campo("medico_id", "Médico", "select", MEDICOS_OPC),
            campo("fecha_hora", "Fecha y hora", "datetime-local"),
            campo("motivo", "Motivo", req=False),
            campo("estado", "Estado", "select", ESTADOS_CITA),
        ],
        "listar": """SELECT c.id, to_char(c.fecha_hora, 'YYYY-MM-DD HH24:MI') AS fecha_hora,
                            p.apellidos || ', ' || p.nombres AS paciente,
                            m.apellidos AS medico, c.estado, c.motivo
                     FROM citas c JOIN pacientes p ON p.id = c.paciente_id
                                  JOIN medicos m ON m.id = c.medico_id
                     WHERE p.apellidos ILIKE %(q)s OR p.dni ILIKE %(q)s
                     ORDER BY c.fecha_hora DESC LIMIT 200""",
    },
    "atenciones": {
        "titulo": "Atenciones", "uno": "atención", "alta": "Nueva atención",
        "tabla": "atenciones",
        "editan": {"admin", "medico"},
        "archivo": True,
        "campos": [
            campo("paciente_id", "Paciente", "select", PACIENTES_OPC),
            campo("medico_id", "Médico", "select", MEDICOS_OPC),
            campo("diagnostico", "Diagnóstico"),
            campo("observaciones", "Observaciones", "textarea", req=False),
        ],
        "listar": """SELECT a.id, to_char(a.fecha, 'YYYY-MM-DD HH24:MI') AS fecha,
                            p.apellidos || ', ' || p.nombres AS paciente,
                            m.apellidos AS medico, a.diagnostico,
                            (a.archivo_key IS NOT NULL) AS adjunto
                     FROM atenciones a JOIN pacientes p ON p.id = a.paciente_id
                                       JOIN medicos m ON m.id = a.medico_id
                     WHERE p.apellidos ILIKE %(q)s OR p.dni ILIKE %(q)s OR a.diagnostico ILIKE %(q)s
                     ORDER BY a.fecha DESC LIMIT 200""",
    },
}
