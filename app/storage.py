"""Archivos adjuntos en S3. En local apunta a s3mock (S3_ENDPOINT); en AWS usa el rol de la EC2."""
import logging
import os
import uuid

import boto3
from botocore.exceptions import BotoCoreError, ClientError
from werkzeug.utils import secure_filename

log = logging.getLogger(__name__)
PERMITIDOS = {".pdf", ".png", ".jpg", ".jpeg"}
BUCKET = os.environ["S3_BUCKET"]
_cliente = None


class ErrorAlmacenamiento(Exception):
    """Mensaje apto para mostrar al usuario."""


def cliente():
    global _cliente
    if _cliente is None:
        _cliente = boto3.client("s3", endpoint_url=os.environ.get("S3_ENDPOINT") or None)
    return _cliente


def preparar_bucket():
    """Solo en local (s3mock): crea el bucket si falta. En AWS el bucket ya existe."""
    if not os.environ.get("S3_ENDPOINT"):
        return
    try:
        cliente().head_bucket(Bucket=BUCKET)
    except ClientError:
        cliente().create_bucket(Bucket=BUCKET)


def subir(archivo):
    nombre = secure_filename(archivo.filename)
    if os.path.splitext(nombre)[1].lower() not in PERMITIDOS:
        raise ErrorAlmacenamiento("Solo se permiten archivos PDF, PNG o JPG")
    key = f"atenciones/{uuid.uuid4().hex}-{nombre}"
    try:
        cliente().upload_fileobj(archivo.stream, BUCKET, key)
    except (BotoCoreError, ClientError) as exc:
        log.exception("Fallo al subir %s", key)
        raise ErrorAlmacenamiento("No se pudo subir el archivo a S3") from exc
    return key


def obtener(key):
    try:
        return cliente().get_object(Bucket=BUCKET, Key=key)
    except (BotoCoreError, ClientError) as exc:
        log.exception("Fallo al leer %s", key)
        raise ErrorAlmacenamiento("No se pudo leer el archivo de S3") from exc


def borrar(key):
    try:
        cliente().delete_object(Bucket=BUCKET, Key=key)
    except (BotoCoreError, ClientError):
        log.exception("No se pudo borrar %s (objeto huérfano)", key)
