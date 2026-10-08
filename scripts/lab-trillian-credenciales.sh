#!/usr/bin/env bash
# Crea (si no existe) el secreto con las credenciales de MySQL de Trillian, fuera del control de Helm.
# Debe ejecutarse antes de instalar el chart scaffold (bitácora, I14).
set -euo pipefail
K="kubectl --context ${CTX:-kind-sigstore} -n trillian-system"
kubectl --context "${CTX:-kind-sigstore}" create namespace trillian-system --dry-run=client -o yaml \
  | kubectl --context "${CTX:-kind-sigstore}" apply -f - >/dev/null
if $K get secret trillian-mysql-lab >/dev/null 2>&1; then echo "trillian-mysql-lab ya existe"; exit 0; fi
gen(){ openssl rand -hex 16; }
$K create secret generic trillian-mysql-lab --from-literal=mysql-user=mysql --from-literal=mysql-database=trillian \
  --from-literal=mysql-password="$(gen)" --from-literal=mysql-root-password="$(gen)"
