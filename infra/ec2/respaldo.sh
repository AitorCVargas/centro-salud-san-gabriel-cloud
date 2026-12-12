#!/usr/bin/env bash
# Respaldo lógico diario de PostgreSQL a S3 (además de los respaldos automáticos de RDS).
# Usa la imagen postgres:17 para que pg_dump tenga la misma versión que el servidor.
set -euo pipefail
R=us-east-1
export AWS_DEFAULT_REGION=$R
p() { aws ssm get-parameter --region "$R" --with-decryption --name "/sangabriel/$1" --query Parameter.Value --output text; }
BUCKET=$(cat /opt/sangabriel/bucket.txt)
DESTINO="s3://$BUCKET/respaldos/sangabriel-$(date +%F-%H%M).dump"
docker run --rm -e PGPASSWORD="$(p db_password)" postgres:17 \
  pg_dump -h "$(p db_host)" -U sgadmin -d sangabriel -Fc | aws s3 cp - "$DESTINO"
echo "Respaldo guardado en $DESTINO"
