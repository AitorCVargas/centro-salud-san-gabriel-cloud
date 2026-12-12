#!/usr/bin/env bash
# Paso 5: alarmas de CloudWatch. Uso: ./05-alarmas.sh tu-correo@ejemplo.com
# - La EC2 se recupera sola si falla el hardware (acción ec2:recover).
# - Avisos por correo (SNS) si sube el CPU o falta disco en la base.
set -euo pipefail
source "$(dirname "$0")/00-config.sh"
: "${INSTANCE_ID:?corre primero 04-ec2.sh}"
CORREO="${1:?Uso: $0 correo@ejemplo.com}"

TOPIC=$(aws sns create-topic --name "$PROYECTO-alertas" --query TopicArn --output text)
aws sns subscribe --topic-arn "$TOPIC" --protocol email --notification-endpoint "$CORREO" > /dev/null
guardar TOPIC_ARN "$TOPIC"

aws cloudwatch put-metric-alarm --alarm-name "$PROYECTO-ec2-recuperar" \
  --namespace AWS/EC2 --metric-name StatusCheckFailed_System --dimensions "Name=InstanceId,Value=$INSTANCE_ID" \
  --statistic Maximum --period 60 --evaluation-periods 2 --threshold 1 --comparison-operator GreaterThanOrEqualToThreshold \
  --alarm-actions "arn:aws:automate:$AWS_REGION:ec2:recover" "$TOPIC"

aws cloudwatch put-metric-alarm --alarm-name "$PROYECTO-ec2-cpu-alta" \
  --namespace AWS/EC2 --metric-name CPUUtilization --dimensions "Name=InstanceId,Value=$INSTANCE_ID" \
  --statistic Average --period 300 --evaluation-periods 2 --threshold 70 --comparison-operator GreaterThanThreshold \
  --alarm-actions "$TOPIC"

aws cloudwatch put-metric-alarm --alarm-name "$PROYECTO-rds-cpu-alta" \
  --namespace AWS/RDS --metric-name CPUUtilization --dimensions "Name=DBInstanceIdentifier,Value=$PROYECTO-db" \
  --statistic Average --period 300 --evaluation-periods 2 --threshold 80 --comparison-operator GreaterThanThreshold \
  --alarm-actions "$TOPIC"

aws cloudwatch put-metric-alarm --alarm-name "$PROYECTO-rds-poco-disco" \
  --namespace AWS/RDS --metric-name FreeStorageSpace --dimensions "Name=DBInstanceIdentifier,Value=$PROYECTO-db" \
  --statistic Minimum --period 300 --evaluation-periods 1 --threshold 2000000000 --comparison-operator LessThanThreshold \
  --alarm-actions "$TOPIC"

echo "Alarmas creadas. Confirma la suscripción en el correo que te llegará de AWS Notifications."
