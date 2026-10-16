#!/usr/bin/env bash
# Obtiene por SSM el kubeconfig del k3s de la EC2 de Sigstore y lo registra como contexto
# "aws-sigstore" apuntando a 127.0.0.1:16443, donde lo expone el túnel de scripts/aws-sigstore-tunel.sh.
set -euo pipefail
I="$(terraform -chdir="$(dirname "$0")/../infra/base" output -raw sigstore_instance_id)"
R="$(terraform -chdir="$(dirname "$0")/../infra/base" output -raw region)"
DEST="$HOME/.kube/tesis-aws-sigstore.yaml"
C=$(aws ssm send-command --region "$R" --instance-ids "$I" --document-name AWS-RunShellScript \
      --parameters 'commands=["cat /etc/rancher/k3s/k3s.yaml"]' --query Command.CommandId --output text)
aws ssm wait command-executed --region "$R" --command-id "$C" --instance-id "$I"
umask 077; mkdir -p "$HOME/.kube"
aws ssm get-command-invocation --region "$R" --command-id "$C" --instance-id "$I" --query StandardOutputContent --output text \
  | sed -e 's#https://127.0.0.1:6443#https://127.0.0.1:16443#' -e 's/: default$/: aws-sigstore/' > "$DEST"
echo "kubeconfig en $DEST (contexto aws-sigstore). Exportar: KUBECONFIG=\$HOME/.kube/config:$DEST"
