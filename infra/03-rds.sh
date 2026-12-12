#!/usr/bin/env bash
# Paso 3: secretos en SSM Parameter Store (gratis, cifrados) y base de datos RDS PostgreSQL privada.
set -euo pipefail
source "$(dirname "$0")/00-config.sh"
: "${SUB_PRIV_A:?corre primero 01-red.sh}" "${SG_DB:?corre primero 01-red.sh}"

secreto() { # nombre valor: crea el parámetro cifrado solo si no existe
  aws ssm get-parameter --name "/$PROYECTO/$1" > /dev/null 2>&1 ||
    aws ssm put-parameter --name "/$PROYECTO/$1" --type SecureString --value "$2" > /dev/null
}
secreto db_password "$(openssl rand -hex 16)"
secreto secret_key "$(openssl rand -hex 32)"
secreto init_password "$(openssl rand -base64 12 | tr -d '/+=')"

aws rds describe-db-subnet-groups --db-subnet-group-name "$PROYECTO-subredes" > /dev/null 2>&1 ||
  aws rds create-db-subnet-group --db-subnet-group-name "$PROYECTO-subredes" \
    --db-subnet-group-description "Subredes privadas San Gabriel" --subnet-ids "$SUB_PRIV_A" "$SUB_PRIV_B" > /dev/null

if ! aws rds describe-db-instances --db-instance-identifier "$PROYECTO-db" > /dev/null 2>&1; then
  VERSION=$(aws rds describe-db-engine-versions --engine postgres \
    --query "DBEngineVersions[?starts_with(EngineVersion,'17.')].EngineVersion | [-1]" --output text)
  aws rds create-db-instance --db-instance-identifier "$PROYECTO-db" \
    --engine postgres --engine-version "$VERSION" --db-instance-class db.t3.micro \
    --allocated-storage 20 --storage-type gp3 --storage-encrypted \
    --master-username sgadmin --master-user-password "$(aws ssm get-parameter --name "/$PROYECTO/db_password" --with-decryption --query Parameter.Value --output text)" \
    --db-name sangabriel --vpc-security-group-ids "$SG_DB" --db-subnet-group-name "$PROYECTO-subredes" \
    --no-publicly-accessible --no-multi-az --backup-retention-period 7 --copy-tags-to-snapshot \
    --tags "Key=Proyecto,Value=$PROYECTO" > /dev/null
fi
echo "Esperando a que RDS esté disponible (5-10 min)..."
aws rds wait db-instance-available --db-instance-identifier "$PROYECTO-db"
HOST=$(aws rds describe-db-instances --db-instance-identifier "$PROYECTO-db" --query 'DBInstances[0].Endpoint.Address' --output text)
aws ssm put-parameter --name "/$PROYECTO/db_host" --type String --value "$HOST" --overwrite > /dev/null
echo "RDS listo: $HOST"
