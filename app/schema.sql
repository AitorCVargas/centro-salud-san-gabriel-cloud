CREATE TABLE IF NOT EXISTS usuarios (
    id          serial PRIMARY KEY,
    usuario     text UNIQUE NOT NULL,
    clave_hash  text NOT NULL,
    rol         text NOT NULL CHECK (rol IN ('admin', 'recepcion', 'medico'))
);

CREATE TABLE IF NOT EXISTS especialidades (
    id      serial PRIMARY KEY,
    nombre  text UNIQUE NOT NULL
);

CREATE TABLE IF NOT EXISTS medicos (
    id               serial PRIMARY KEY,
    nombres          text NOT NULL,
    apellidos        text NOT NULL,
    cmp              text UNIQUE NOT NULL,
    especialidad_id  int NOT NULL REFERENCES especialidades(id)
);

CREATE TABLE IF NOT EXISTS pacientes (
    id          serial PRIMARY KEY,
    dni         text UNIQUE NOT NULL CHECK (dni ~ '^[0-9]{8}$'),
    nombres     text NOT NULL,
    apellidos   text NOT NULL,
    fecha_nac   date NOT NULL,
    telefono    text
);

CREATE TABLE IF NOT EXISTS citas (
    id           serial PRIMARY KEY,
    paciente_id  int NOT NULL REFERENCES pacientes(id),
    medico_id    int NOT NULL REFERENCES medicos(id),
    fecha_hora   timestamp NOT NULL,
    motivo       text,
    estado       text NOT NULL DEFAULT 'programada'
                 CHECK (estado IN ('programada', 'atendida', 'cancelada'))
);

-- Un médico no puede tener dos citas activas a la misma hora.
CREATE UNIQUE INDEX IF NOT EXISTS citas_medico_horario
    ON citas (medico_id, fecha_hora) WHERE estado <> 'cancelada';

CREATE TABLE IF NOT EXISTS atenciones (
    id             serial PRIMARY KEY,
    paciente_id    int NOT NULL REFERENCES pacientes(id),
    medico_id      int NOT NULL REFERENCES medicos(id),
    fecha          timestamp NOT NULL DEFAULT now(),
    diagnostico    text NOT NULL,
    observaciones  text,
    archivo_key    text
);

CREATE INDEX IF NOT EXISTS atenciones_paciente ON atenciones (paciente_id, fecha DESC);
