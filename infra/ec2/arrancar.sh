#!/usr/bin/env bash
# Corre DENTRO de la EC2 (la llama el user-data). Construye la imagen de la app y la arranca.
# Lee los secretos de SSM Parameter Store con el rol de la instancia: no hay claves en el código.
set -euo pipefail
R=us-east-1
p() { aws ssm get-parameter --region "$R" --with-decryption --name "/sangabriel/$1" --query Parameter.Value --output text; }
BUCKET=$(cat /opt/sangabriel/bucket.txt)

docker build -t sangabriel-app /opt/sangabriel/app
docker rm -f app 2>/dev/null || true
docker run -d --name app --restart always -p 80:8000 \
  -e DATABASE_URL="postgresql://sgadmin:$(p db_password)@$(p db_host):5432/sangabriel?sslmode=require" \
  -e SECRET_KEY="$(p secret_key)" -e INIT_PASSWORD="$(p init_password)" -e SEED_DEMO=1 \
  -e S3_BUCKET="$BUCKET" -e AWS_DEFAULT_REGION="$R" \
  sangabriel-app
