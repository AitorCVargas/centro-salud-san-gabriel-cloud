#!/usr/bin/env bash
# Paso 2: bucket S3 privado y rol IAM de la EC2 (acceso mínimo, sin claves en el código).
set -euo pipefail
source "$(dirname "$0")/00-config.sh"
TMP=$(mktemp -d)

# --- S3 ---
if ! aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then
  aws s3api create-bucket --bucket "$BUCKET" > /dev/null   # us-east-1 no lleva LocationConstraint
fi
aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-versioning --bucket "$BUCKET" --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket "$BUCKET" --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
cat > "$TMP/ciclo.json" <<'JSON'
{"Rules":[
 {"ID":"expira-respaldos","Status":"Enabled","Filter":{"Prefix":"respaldos/"},
  "Expiration":{"Days":30},"NoncurrentVersionExpiration":{"NoncurrentDays":7}},
 {"ID":"limpia-versiones-antiguas","Status":"Enabled","Filter":{"Prefix":""},
  "NoncurrentVersionExpiration":{"NoncurrentDays":30}}
]}
JSON
aws s3api put-bucket-lifecycle-configuration --bucket "$BUCKET" --lifecycle-configuration "file://$TMP/ciclo.json"
guardar BUCKET "$BUCKET"

# --- IAM: rol para la EC2 ---
ROL="$PROYECTO-ec2"
cat > "$TMP/confianza.json" <<'JSON'
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}
JSON
cat > "$TMP/permisos.json" <<JSON
{"Version":"2012-10-17","Statement":[
 {"Sid":"ArchivosApp","Effect":"Allow","Action":["s3:GetObject","s3:PutObject","s3:DeleteObject"],"Resource":"arn:aws:s3:::$BUCKET/*"},
 {"Sid":"ListarBucket","Effect":"Allow","Action":"s3:ListBucket","Resource":"arn:aws:s3:::$BUCKET"},
 {"Sid":"LeerSecretos","Effect":"Allow","Action":["ssm:GetParameter","ssm:GetParameters"],"Resource":"arn:aws:ssm:$AWS_REGION:$CUENTA:parameter/$PROYECTO/*"}
]}
JSON
aws iam get-role --role-name "$ROL" > /dev/null 2>&1 || aws iam create-role --role-name "$ROL" \
  --assume-role-policy-document "file://$TMP/confianza.json" --tags "Key=Proyecto,Value=$PROYECTO" > /dev/null
aws iam put-role-policy --role-name "$ROL" --policy-name acceso-app --policy-document "file://$TMP/permisos.json"
aws iam attach-role-policy --role-name "$ROL" --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
aws iam attach-role-policy --role-name "$ROL" --policy-arn arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy
aws iam get-instance-profile --instance-profile-name "$ROL" > /dev/null 2>&1 || {
  aws iam create-instance-profile --instance-profile-name "$ROL" > /dev/null
  aws iam add-role-to-instance-profile --instance-profile-name "$ROL" --role-name "$ROL"
}
rm -rf "$TMP"
echo "Bucket $BUCKET y rol $ROL listos"
