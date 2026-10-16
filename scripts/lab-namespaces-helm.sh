#!/usr/bin/env bash
# Marca los namespaces que crean los scripts de secretos persistentes (antes de instalar el chart scaffold)
# para que Helm los adopte. Sin esto, una instalación nueva falla: "Namespace ... exists and cannot be
# imported into the current release" (bitácora, I19).
set -euo pipefail
K="kubectl --context ${CTX:-kind-sigstore}"
for ns in "$@"; do
  $K label namespace "$ns" app.kubernetes.io/managed-by=Helm --overwrite >/dev/null
  $K annotate namespace "$ns" meta.helm.sh/release-name=scaffold meta.helm.sh/release-namespace=default --overwrite >/dev/null
  echo "$ns: adoptable por Helm"
done
