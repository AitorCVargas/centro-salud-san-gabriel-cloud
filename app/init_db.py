"""Crea las tablas y los usuarios iniciales. Corre al arrancar el contenedor (idempotente)."""
import os
from pathlib import Path

import psycopg
from werkzeug.security import generate_password_hash

import storage

USUARIOS = (("admin", "admin"), ("recepcion", "recepcion"), ("medico", "medico"))

# Datos ficticios (DNI 0000000x) solo para demo.
DEMO = """
INSERT INTO especialidades (nombre) VALUES ('Medicina General'), ('Pediatría'), ('Ginecología'), ('Odontología');
INSERT INTO medicos (nombres, apellidos, cmp, especialidad_id) VALUES
  ('Lucía', 'Ramos Prueba', '900001', 1), ('Mateo', 'Quispe Prueba', '900002', 2), ('Carla', 'Soto Prueba', '900003', 3);
INSERT INTO pacientes (dni, nombres, apellidos, fecha_nac, telefono) VALUES
  ('00000001', 'Ana', 'Paciente Uno', '1990-05-10', '900000001'),
  ('00000002', 'Luis', 'Paciente Dos', '1985-11-02', '900000002'),
  ('00000003', 'Rosa', 'Paciente Tres', '2015-03-21', '900000003');
INSERT INTO citas (paciente_id, medico_id, fecha_hora, motivo) VALUES
  (1, 1, now() + interval '1 day', 'Control general'), (3, 2, now() + interval '2 days', 'Control niño sano');
INSERT INTO atenciones (paciente_id, medico_id, diagnostico, observaciones) VALUES
  (1, 1, 'Resfriado común', 'Reposo e hidratación (dato de prueba).');
"""


def main():
    storage.preparar_bucket()
    with psycopg.connect(os.environ["DATABASE_URL"]) as conn:
        conn.execute((Path(__file__).parent / "schema.sql").read_text(encoding="utf-8"))
        if conn.execute("SELECT count(*) FROM usuarios").fetchone()[0]:
            return
        clave = os.environ.get("INIT_PASSWORD", "")
        if len(clave) < 8:
            raise SystemExit("INIT_PASSWORD (mínimo 8 caracteres) es obligatoria para crear los usuarios iniciales")
        for usuario, rol in USUARIOS:
            conn.execute("INSERT INTO usuarios (usuario, clave_hash, rol) VALUES (%s, %s, %s)",
                         (usuario, generate_password_hash(clave), rol))
        if os.environ.get("SEED_DEMO") == "1":
            conn.execute(DEMO)


if __name__ == "__main__":
    main()
