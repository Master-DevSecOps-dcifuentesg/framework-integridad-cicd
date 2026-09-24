#!/usr/bin/env bash
# Instala o actualiza Kyverno (condición C2) confiando en la CA del registro del laboratorio.
#
# global.caCertificates.data reemplaza el almacén de CA de los contenedores de Kyverno. Se inyecta
# solo la CA del laboratorio: en kind Kyverno únicamente necesita confiar en el registro (el material
# de Sigstore va inline en la política y el API server usa su propia CA). Incluir además el almacén
# del sistema excede el límite de 1 MiB del secreto de release de Helm (bitácora, I11).
# En la etapa EKS (ECR, CA pública) este archivo no se aplica.
set -euo pipefail
cd "$(dirname "$0")/.."
CTX="${CTX:-kind-c2-kyverno}"
GEN=lab/kyverno/values-ca.generada.yaml
{ echo "global:"; echo "  caCertificates:"; echo "    data: |"; sed 's/^/      /' lab/.trust/registro/ca.crt; } > "$GEN"
helm3 upgrade --install kyverno kyverno/kyverno --version 3.9.1 -n kyverno --create-namespace \
  --kube-context "$CTX" -f lab/kyverno/values.yaml -f "$GEN" --wait --timeout 10m
