#!/usr/bin/env bash
# Borra TODO lo que creó el proyecto, para que no siga cobrando. Pide confirmación escribiendo BORRAR.
set -uo pipefail
source "$(dirname "$0")/00-config.sh"
read -r -p "Esto elimina EC2, RDS, S3, red y rol del proyecto $PROYECTO. Escribe BORRAR para continuar: " ok
[ "$ok" = "BORRAR" ] || { echo "Cancelado."; exit 1; }

echo "Alarmas y SNS..."
aws cloudwatch delete-alarms --alarm-names "$PROYECTO-ec2-recuperar" "$PROYECTO-ec2-cpu-alta" "$PROYECTO-rds-cpu-alta" "$PROYECTO-rds-poco-disco"
[ -n "${TOPIC_ARN:-}" ] && aws sns delete-topic --topic-arn "$TOPIC_ARN"

echo "EC2..."
if [ -n "${INSTANCE_ID:-}" ]; then
  aws ec2 terminate-instances --instance-ids "$INSTANCE_ID" > /dev/null
  aws ec2 wait instance-terminated --instance-ids "$INSTANCE_ID"
fi
for ami in $(aws ec2 describe-images --owners self --filters "Name=tag:Proyecto,Values=$PROYECTO" --query 'Images[].ImageId' --output text); do
  snaps=$(aws ec2 describe-images --image-ids "$ami" --query 'Images[0].BlockDeviceMappings[].Ebs.SnapshotId' --output text)
  aws ec2 deregister-image --image-id "$ami"
  for s in $snaps; do aws ec2 delete-snapshot --snapshot-id "$s"; done
done

echo "RDS (instancias, réplicas de prueba y snapshots)..."
for db in $(aws rds describe-db-instances --query "DBInstances[?starts_with(DBInstanceIdentifier,'$PROYECTO')].DBInstanceIdentifier" --output text); do
  aws rds modify-db-instance --db-instance-identifier "$db" --no-deletion-protection --apply-immediately > /dev/null 2>&1
  aws rds delete-db-instance --db-instance-identifier "$db" --skip-final-snapshot --delete-automated-backups > /dev/null
done
for db in $(aws rds describe-db-instances --query "DBInstances[?starts_with(DBInstanceIdentifier,'$PROYECTO')].DBInstanceIdentifier" --output text); do
  aws rds wait db-instance-deleted --db-instance-identifier "$db"
done
for snap in $(aws rds describe-db-snapshots --snapshot-type manual --query "DBSnapshots[?starts_with(DBSnapshotIdentifier,'$PROYECTO')].DBSnapshotIdentifier" --output text); do
  aws rds delete-db-snapshot --db-snapshot-identifier "$snap" > /dev/null
done
aws rds delete-db-subnet-group --db-subnet-group-name "$PROYECTO-subredes"

echo "S3 (incluye versiones)..."
if aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then
  aws s3api delete-objects --bucket "$BUCKET" --delete "$(aws s3api list-object-versions --bucket "$BUCKET" --query '{Objects: Versions[].{Key:Key,VersionId:VersionId}}' --output json)" > /dev/null 2>&1
  aws s3api delete-objects --bucket "$BUCKET" --delete "$(aws s3api list-object-versions --bucket "$BUCKET" --query '{Objects: DeleteMarkers[].{Key:Key,VersionId:VersionId}}' --output json)" > /dev/null 2>&1
  aws s3 rb "s3://$BUCKET" --force
fi

echo "IAM y secretos..."
ROL="$PROYECTO-ec2"
aws iam remove-role-from-instance-profile --instance-profile-name "$ROL" --role-name "$ROL" 2>/dev/null
aws iam delete-instance-profile --instance-profile-name "$ROL" 2>/dev/null
for pol in AmazonSSMManagedInstanceCore CloudWatchAgentServerPolicy; do
  aws iam detach-role-policy --role-name "$ROL" --policy-arn "arn:aws:iam::aws:policy/$pol" 2>/dev/null
done
aws iam delete-role-policy --role-name "$ROL" --policy-name acceso-app 2>/dev/null
aws iam delete-role --role-name "$ROL" 2>/dev/null
for n in db_password db_host secret_key init_password; do aws ssm delete-parameter --name "/$PROYECTO/$n" 2>/dev/null; done

echo "Red..."
if [ -n "${VPC_ID:-}" ]; then
  aws ec2 delete-security-group --group-id "${SG_DB:-}" 2>/dev/null
  aws ec2 delete-security-group --group-id "${SG_WEB:-}" 2>/dev/null
  aws ec2 delete-route-table --route-table-id "${RT_PUB:-}" 2>/dev/null
  for s in "${SUB_PUB:-}" "${SUB_PRIV_A:-}" "${SUB_PRIV_B:-}"; do aws ec2 delete-subnet --subnet-id "$s" 2>/dev/null; done
  aws ec2 detach-internet-gateway --internet-gateway-id "${IGW_ID:-}" --vpc-id "$VPC_ID" 2>/dev/null
  aws ec2 delete-internet-gateway --internet-gateway-id "${IGW_ID:-}" 2>/dev/null
  aws ec2 delete-vpc --vpc-id "$VPC_ID"
fi
rm -f "$ESTADO_DIR/ids.env"
echo "Listo. Revisa en la consola (EC2, RDS, S3, VPC) que no quede nada y que Billing marque 0 recursos activos."
