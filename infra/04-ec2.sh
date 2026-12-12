#!/usr/bin/env bash
# Paso 4: sube el código a S3 y lanza la EC2 que lo descarga, construye la imagen y arranca la app.
# Requiere despliegue.zip en la carpeta actual (lo genera tools/empaquetar.py en tu laptop y se sube a CloudShell).
set -euo pipefail
source "$(dirname "$0")/00-config.sh"
: "${SUB_PUB:?corre primero 01-red.sh}" "${SG_WEB:?corre primero 01-red.sh}"
ZIP="${1:-$HOME/despliegue.zip}"
[ -f "$ZIP" ] || { echo "No encuentro $ZIP. Súbelo a CloudShell o pásalo como argumento."; exit 1; }
[ -n "${INSTANCE_ID:-}" ] && { echo "La EC2 ya existe ($INSTANCE_ID)."; exit 0; }

aws s3 cp "$ZIP" "s3://$BUCKET/despliegue/despliegue.zip"
sed "s/@BUCKET@/$BUCKET/g" "$(dirname "$0")/ec2/userdata.sh" > "$ESTADO_DIR/userdata.sh"

AMI=$(aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --query Parameter.Value --output text)
# IMDSv2 obligatorio; hop-limit 2 para que el contenedor Docker también pueda usar el rol de la instancia.
INSTANCE_ID=$(aws ec2 run-instances --image-id "$AMI" --instance-type t3.micro \
  --subnet-id "$SUB_PUB" --security-group-ids "$SG_WEB" \
  --iam-instance-profile "Name=$PROYECTO-ec2" \
  --metadata-options HttpTokens=required,HttpPutResponseHopLimit=2 \
  --block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=8,VolumeType=gp3,Encrypted=true}' \
  --user-data "file://$ESTADO_DIR/userdata.sh" \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$PROYECTO-app},{Key=Proyecto,Value=$PROYECTO}]" \
  --query 'Instances[0].InstanceId' --output text)
guardar INSTANCE_ID "$INSTANCE_ID"
aws ec2 wait instance-running --instance-ids "$INSTANCE_ID"
IP=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
guardar APP_IP "$IP"
echo "EC2 $INSTANCE_ID en marcha. La app tarda ~3 min en construirse. Prueba: http://$IP/health"
