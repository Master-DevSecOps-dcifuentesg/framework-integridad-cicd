#!/usr/bin/env bash
# Crea (o rota) la llave de acceso del usuario IAM de publicación en ECR y la guarda directamente como
# secretos de GitHub Actions del repositorio. La llave no se escribe en disco ni se muestra en pantalla.
#
# Uso:  ./scripts/aws-llave-publicacion.sh            crear o rotar
#       ./scripts/aws-llave-publicacion.sh --borrar   eliminar las llaves y los secretos (fin del experimento)
set -euo pipefail
USUARIO="${USUARIO:-tesis-fi-publicacion-ecr}"
REPO="${REPO:-Master-DevSecOps-dcifuentesg/framework-integridad-cicd}"

for k in $(aws iam list-access-keys --user-name "$USUARIO" --query 'AccessKeyMetadata[].AccessKeyId' --output text); do
  aws iam delete-access-key --user-name "$USUARIO" --access-key-id "$k"
  echo "llave anterior eliminada: ${k:0:8}…"
done

if [ "${1:-}" = "--borrar" ]; then
  gh secret delete AWS_ACCESS_KEY_ID --repo "$REPO" 2>/dev/null || true
  gh secret delete AWS_SECRET_ACCESS_KEY --repo "$REPO" 2>/dev/null || true
  echo "llaves y secretos eliminados"; exit 0
fi

JSON="$(aws iam create-access-key --user-name "$USUARIO" --output json)"
python3 -c 'import json,sys; print(json.loads(sys.stdin.read())["AccessKey"]["AccessKeyId"], end="")' <<<"$JSON" \
  | gh secret set AWS_ACCESS_KEY_ID --repo "$REPO"
python3 -c 'import json,sys; print(json.loads(sys.stdin.read())["AccessKey"]["SecretAccessKey"], end="")' <<<"$JSON" \
  | gh secret set AWS_SECRET_ACCESS_KEY --repo "$REPO"
unset JSON
echo "llave creada y guardada en los secretos de $REPO"
