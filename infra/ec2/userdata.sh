#!/bin/bash
# User-data de la EC2 (Amazon Linux 2023). 04-ec2.sh reemplaza @BUCKET@ antes de lanzarla.
set -euxo pipefail
export AWS_DEFAULT_REGION=us-east-1
dnf install -y docker unzip cronie
systemctl enable --now docker crond
mkdir -p /opt/sangabriel
echo "@BUCKET@" > /opt/sangabriel/bucket.txt
aws s3 cp "s3://@BUCKET@/despliegue/despliegue.zip" /tmp/despliegue.zip
unzip -o /tmp/despliegue.zip -d /opt/sangabriel
bash /opt/sangabriel/infra/ec2/arrancar.sh
echo "0 7 * * * root bash /opt/sangabriel/infra/ec2/respaldo.sh >> /var/log/respaldo.log 2>&1" > /etc/cron.d/respaldo
