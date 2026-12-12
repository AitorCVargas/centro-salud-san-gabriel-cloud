# Centro de Salud San Gabriel en AWS

![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![Flask](https://img.shields.io/badge/Flask-Gunicorn-000000?logo=flask)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-17-4169E1?logo=postgresql&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-EC2%20%7C%20RDS%20%7C%20S3-FF9900?logo=amazonaws&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)

Examen final de **Cloud Computing** (Universidad Nacional de Cañete). Es el caso "Modernización tecnológica del Centro de Salud San Gabriel": una aplicación web para llevar pacientes, citas, atenciones e historial clínico, desplegada en AWS con una arquitectura de tres capas.

**Video de demostración:** [ver en Google Drive](https://drive.google.com/file/d/1MgC9fkkG3AkzTi_I95u-k0CMJccI8px6/view?usp=sharing)

> Todos los datos son ficticios. El entorno de AWS se eliminó al terminar la demostración para no generar costos, así que no hay una URL en vivo. El video y las capturas muestran el sistema funcionando.

## Arquitectura

![Arquitectura en AWS](docs/arquitectura.svg)

| Capa | Servicio | Detalle |
|------|----------|---------|
| Red | VPC | Subred pública para la aplicación y dos subredes privadas para la base de datos, sin NAT Gateway |
| Cómputo | EC2 t3.micro | Docker, acceso por SSM, metadatos IMDSv2, rol de IAM con permisos mínimos |
| Datos | RDS PostgreSQL 17 | Privada, cifrada, respaldos de 7 días |
| Archivos | S3 | Acceso público bloqueado, versiones y ciclo de vida |
| Secretos | Parameter Store | Contraseñas y clave de la aplicación, cifradas |
| Monitoreo | CloudWatch y SNS | Alarmas de CPU y disco con aviso por correo |
| Costos | Budgets | Presupuesto de 1 USD con aviso al 80 % |

Cada capa tiene su propio grupo de seguridad: la base de datos solo acepta conexiones desde la aplicación.

## Qué hace la aplicación

- Registro y búsqueda de pacientes por DNI, nombre o apellido.
- Médicos y especialidades.
- Citas, con control de horarios duplicados por médico.
- Atenciones con archivo adjunto (por ejemplo un resultado de laboratorio) guardado en S3.
- Historial completo por paciente.
- Tres roles (administrador, recepción y médico) con permisos verificados en cada ruta.
- Seguridad: contraseñas con hash, token CSRF, cookies HttpOnly y SameSite, cabeceras de seguridad y consultas parametrizadas.

## Capturas

| Aplicación | Historial del paciente | Control por rol |
|---|---|---|
| ![Inicio](docs/evidencias/fig7a-app-inicio.jpg) | ![Historial](docs/evidencias/fig7e-app-historial-paciente.jpg) | ![403](docs/evidencias/fig7h-rol-recepcion-403-atencion.jpg) |

| Red y seguridad | Recuperación desde snapshot | Alarmas |
|---|---|---|
| ![VPC](docs/evidencias/fig1-vpc-subredes.jpg) | ![Restauración](docs/evidencias/fig9c-rds-original-y-restaurada.jpg) | ![CloudWatch](docs/evidencias/fig10-cloudwatch-alarmas.jpg) |

Todas las evidencias están en [`docs/evidencias`](docs/evidencias).

## Correr en local

Necesitas Docker. El `docker-compose.yml` levanta la app, PostgreSQL y un S3 simulado.

```powershell
copy .env.example .env
docker compose up -d --build
```

Abre http://127.0.0.1:18080. Los usuarios son `admin`, `recepcion` y `medico`, y la clave es `INIT_PASSWORD` del archivo `.env`.

Pruebas (8 en total):

```powershell
docker compose exec -T app sh -c "pip install -q pytest && python -m pytest -q -p no:cacheprovider"
```

### Local contra AWS

| Local (Docker)   | AWS                      |
|------------------|--------------------------|
| contenedor `db`  | RDS PostgreSQL           |
| contenedor `s3`  | S3 (rol IAM, sin claves) |
| contenedor `app` | EC2 con Docker           |

En AWS no se define `S3_ENDPOINT` y `DATABASE_URL` apunta a RDS.

## Desplegar en AWS

Los scripts de [`infra`](infra) crean todo con AWS CLI, pensados para correr en CloudShell, en este orden:

| Script | Qué crea |
|---|---|
| `00-config.sh` | Variables comunes |
| `01-red.sh` | VPC, subredes, Internet Gateway y grupos de seguridad |
| `02-s3-iam.sh` | Bucket de adjuntos y rol de IAM |
| `03-rds.sh` | Base de datos PostgreSQL privada |
| `04-ec2.sh` | Instancia con Docker y la aplicación |
| `05-alarmas.sh` | Alarmas, SNS y Budgets |
| `99-borrar.sh` | Borra todo el entorno |

## Costos

Encendido de forma continua cuesta unos 27 USD al mes (EC2, RDS, disco e IPv4 pública). El laboratorio estuvo encendido unas 3 horas y costó cerca de 0,12 USD (estimado por horas de uso).

## Estructura

```
app/            aplicación Flask, esquema SQL y pruebas
infra/          scripts de AWS y de la instancia
docs/           diagrama, evidencias y guion del video
docker-compose.yml
```

## Limitaciones

Una sola instancia y una sola zona de disponibilidad, sin balanceador ni Auto Scaling, y sin HTTPS propio en la instancia. El informe explica cada mejora propuesta (Multi-AZ, ALB con Auto Scaling, WAF, doble factor y auditoría de accesos).

## Autor

Aitor Baruc Candela Vargas, código 2201010047. Docente: Jose Fernando Sotelo Vicente.
