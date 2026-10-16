#!/usr/bin/env bash
# Preparación de los escenarios de amenaza en ECR y validación funcional en los clústeres EKS.
#
#   etiquetar <tag> <digest>    apunta <tag> a <digest> dentro de ECR (sin descargar la imagen)
#   sustituta                   publica la variante sustituta SIN firmar (insumo de A1 y de "sin firma")
#   a3 <digest> [builder|material]
#                               adultera la atestación SLSA de <digest> sin volver a firmar y elimina la original
#   matriz                      despliega cada escenario en C2, C3 y en el namespace de control (C1) e imprime
#                               el resultado
set -euo pipefail
cd "$(dirname "$0")/.."
R="$(terraform -chdir=infra/base output -raw region)"
ECR_URL="$(terraform -chdir=infra/base output -raw ecr_repositorio)"   # <registro>/app-referencia
REGISTRO="${ECR_URL%/*}"; REPO="${ECR_URL##*/}"

etiquetar() {  # <tag> <digest>
  local tag="$1" digest="$2" man mt
  man="$(aws ecr batch-get-image --region "$R" --repository-name "$REPO" --image-ids imageDigest="$digest" \
          --query 'images[0].imageManifest' --output text)"
  mt="$(aws ecr batch-get-image --region "$R" --repository-name "$REPO" --image-ids imageDigest="$digest" \
          --query 'images[0].imageManifestMediaType' --output text)"
  aws ecr put-image --region "$R" --repository-name "$REPO" --image-tag "$tag" \
    --image-manifest "$man" --image-manifest-media-type "$mt" >/dev/null 2>&1 \
    || { aws ecr batch-delete-image --region "$R" --repository-name "$REPO" --image-ids imageTag="$tag" >/dev/null
         aws ecr put-image --region "$R" --repository-name "$REPO" --image-tag "$tag" \
           --image-manifest "$man" --image-manifest-media-type "$mt" >/dev/null; }
  echo "$REPO:$tag -> $digest"
}

case "${1:-}" in
  etiquetar) etiquetar "$2" "$3" ;;

  sustituta)
    aws ecr get-login-password --region "$R" | docker login --username AWS --password-stdin "$REGISTRO" >/dev/null
    docker build -q --build-arg VARIANTE=sustituta -t "$ECR_URL:sustituta" app/ >/dev/null
    docker push -q "$ECR_URL:sustituta"
    aws ecr describe-images --region "$R" --repository-name "$REPO" --image-ids imageTag=sustituta \
      --query 'imageDetails[0].imageDigest' --output text ;;

  a3)
    digest="$2"; campo="${3:-builder}"
    salida="$(REGISTRO_USUARIO=AWS REGISTRO_CLAVE="$(aws ecr get-login-password --region "$R")" \
      python3 scripts/lab-adulterar-atestacion.py "$REPO" "$digest" --campo "$campo" \
        --registro "https://$REGISTRO" --ca sistema --no-borrar)"
    echo "$salida"
    original="$(echo "$salida" | awk '/referrer original/{print $3}')"
    aws ecr batch-delete-image --region "$R" --repository-name "$REPO" --image-ids imageDigest="$original" \
      --query 'imageIds[0].imageDigest' --output text | sed 's/^/referrer original eliminado: /' ;;

  matriz)
    resultado() {  # <contexto> <namespace> <nombre> <tag>
      local K="kubectl --context $1 -n $2" r
      $K delete pod "$3" --ignore-not-found --wait=true >/dev/null 2>&1
      # imagePullPolicy: Always — sin ello, en C1 la caché del nodo puede ocultar A1 (bitácora, H19).
      r="$(printf 'apiVersion: v1\nkind: Pod\nmetadata: { name: %s }\nspec:\n  containers:\n    - name: app\n      image: %s:%s\n      imagePullPolicy: Always\n      securityContext: { allowPrivilegeEscalation: false, runAsNonRoot: true }\n' \
            "$3" "$ECR_URL" "$4" | $K apply -f - 2>&1 | grep -v '^Warning' || true)"
      if echo "$r" | grep -q created; then
        local img; img="$($K get pod "$3" -o jsonpath='{.spec.containers[0].image}')"
        [[ "$img" == *@sha256:* ]] && echo "Admite (mutado)" || echo "Admite"
        # Un t3.small admite 11 pods: se elimina cada pod tras registrar el resultado (bitácora, I25).
        $K delete pod "$3" --wait=false >/dev/null 2>&1
      else echo "Rechaza"; fi
    }
    printf "%-26s %-18s %-18s %-18s\n" "Escenario (etiqueta)" "C1 sin verif." "C2 Kyverno" "C3 Policy-Ctrl"
    for e in "A0:legitima" "sin-firma:sustituta" "A1:a1" "A2:intruso" "A3-builder:a3" "A3-material:a3m"; do
      n="${e%%:*}"; t="${e##*:}"; p="$(echo "$n" | tr 'A-Z' 'a-z')"
      printf "%-26s %-18s %-18s %-18s\n" "$n ($t)" \
        "$(resultado eks-c2-kyverno control "$p" "$t")" \
        "$(resultado eks-c2-kyverno experimento "$p" "$t")" \
        "$(resultado eks-c3-policy-controller experimento "$p" "$t")"
    done ;;

  *) sed -n '2,13p' "$0"; exit 1 ;;
esac
