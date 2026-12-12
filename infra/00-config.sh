#!/usr/bin/env bash
# Variables comunes. Los demás scripts hacen: source "$(dirname "$0")/00-config.sh"
# Los IDs de lo que se va creando quedan en ~/.sangabriel/ids.env para que cada paso use los anteriores.
export AWS_REGION=us-east-1
export AWS_DEFAULT_REGION=us-east-1
export PROYECTO=sangabriel
CUENTA=$(aws sts get-caller-identity --query Account --output text)
export CUENTA
export BUCKET="${PROYECTO}-${CUENTA}-adjuntos"
export ESTADO_DIR="$HOME/.${PROYECTO}"
mkdir -p "$ESTADO_DIR"
touch "$ESTADO_DIR/ids.env"

# guardar NOMBRE VALOR -> recuerda el ID para los siguientes scripts
guardar() {
  grep -v "^export $1=" "$ESTADO_DIR/ids.env" > "$ESTADO_DIR/ids.tmp" || true
  echo "export $1=\"$2\"" >> "$ESTADO_DIR/ids.tmp"
  mv "$ESTADO_DIR/ids.tmp" "$ESTADO_DIR/ids.env"
  export "$1=$2"
}
# shellcheck disable=SC1091
source "$ESTADO_DIR/ids.env"

# etiquetar ID NOMBRE
etiquetar() {
  aws ec2 create-tags --resources "$1" --tags "Key=Name,Value=$2" "Key=Proyecto,Value=$PROYECTO"
}
