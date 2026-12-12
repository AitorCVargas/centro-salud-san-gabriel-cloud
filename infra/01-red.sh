#!/usr/bin/env bash
# Paso 1: red. VPC, internet gateway, 1 subred pública (app) y 2 privadas (base de datos), firewalls (security groups).
# Sin NAT Gateway a propósito (cuesta ~32 USD/mes). La EC2 sale a internet por la subred pública.
set -euo pipefail
source "$(dirname "$0")/00-config.sh"
[ -n "${VPC_ID:-}" ] && { echo "La red ya existe ($VPC_ID). Nada que hacer."; exit 0; }

VPC_ID=$(aws ec2 create-vpc --cidr-block 10.0.0.0/16 --query Vpc.VpcId --output text)
guardar VPC_ID "$VPC_ID"
aws ec2 modify-vpc-attribute --vpc-id "$VPC_ID" --enable-dns-hostnames
etiquetar "$VPC_ID" "$PROYECTO-vpc"

IGW_ID=$(aws ec2 create-internet-gateway --query InternetGateway.InternetGatewayId --output text)
guardar IGW_ID "$IGW_ID"
aws ec2 attach-internet-gateway --internet-gateway-id "$IGW_ID" --vpc-id "$VPC_ID"
etiquetar "$IGW_ID" "$PROYECTO-igw"

crear_subred() { # nombre cidr zona
  local id
  id=$(aws ec2 create-subnet --vpc-id "$VPC_ID" --cidr-block "$2" --availability-zone "$3" --query Subnet.SubnetId --output text)
  etiquetar "$id" "$PROYECTO-$1"
  echo "$id"
}
SUB_PUB=$(crear_subred publica-a 10.0.1.0/24 us-east-1a);   guardar SUB_PUB "$SUB_PUB"
SUB_PRIV_A=$(crear_subred privada-a 10.0.11.0/24 us-east-1a); guardar SUB_PRIV_A "$SUB_PRIV_A"
SUB_PRIV_B=$(crear_subred privada-b 10.0.12.0/24 us-east-1b); guardar SUB_PRIV_B "$SUB_PRIV_B"
aws ec2 modify-subnet-attribute --subnet-id "$SUB_PUB" --map-public-ip-on-launch

RT_PUB=$(aws ec2 create-route-table --vpc-id "$VPC_ID" --query RouteTable.RouteTableId --output text)
guardar RT_PUB "$RT_PUB"
etiquetar "$RT_PUB" "$PROYECTO-rt-publica"
aws ec2 create-route --route-table-id "$RT_PUB" --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW_ID" > /dev/null
aws ec2 associate-route-table --route-table-id "$RT_PUB" --subnet-id "$SUB_PUB" > /dev/null

# Firewalls: la web recibe HTTP del mundo; la base solo acepta tráfico del firewall de la web.
SG_WEB=$(aws ec2 create-security-group --group-name "$PROYECTO-web" --description "App web San Gabriel" --vpc-id "$VPC_ID" --query GroupId --output text)
guardar SG_WEB "$SG_WEB"
etiquetar "$SG_WEB" "$PROYECTO-sg-web"
aws ec2 authorize-security-group-ingress --group-id "$SG_WEB" --protocol tcp --port 80 --cidr 0.0.0.0/0 > /dev/null

SG_DB=$(aws ec2 create-security-group --group-name "$PROYECTO-db" --description "PostgreSQL San Gabriel" --vpc-id "$VPC_ID" --query GroupId --output text)
guardar SG_DB "$SG_DB"
etiquetar "$SG_DB" "$PROYECTO-sg-db"
aws ec2 authorize-security-group-ingress --group-id "$SG_DB" --protocol tcp --port 5432 --source-group "$SG_WEB" > /dev/null

echo "Red lista: VPC $VPC_ID, subred pública $SUB_PUB, privadas $SUB_PRIV_A y $SUB_PRIV_B"
