#!/usr/bin/env bash
# Túnel SSM hacia la API de k3s de la EC2 de Sigstore (127.0.0.1:16443 -> instancia:6443).
# La API de k3s no se expone a internet. Mantener en ejecución mientras se opera el clúster.
set -euo pipefail
I="$(terraform -chdir="$(dirname "$0")/../infra/base" output -raw sigstore_instance_id)"
R="$(terraform -chdir="$(dirname "$0")/../infra/base" output -raw region)"
exec aws ssm start-session --region "$R" --target "$I" --document-name AWS-StartPortForwardingSession \
  --parameters '{"portNumber":["6443"],"localPortNumber":["16443"]}'
