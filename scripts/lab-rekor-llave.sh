#!/usr/bin/env bash
# Crea (si no existe) la llave de firma persistente de Rekor, fuera del control de Helm.
# Por defecto el chart usa --rekor_server.signer=memory: Rekor genera una llave nueva en cada arranque
# y toda evidencia anterior deja de verificar contra el trusted_root (bitácora, I15).
set -euo pipefail
CTX="${CTX:-kind-sigstore}"; K="kubectl --context $CTX -n rekor-system"
kubectl --context "$CTX" create namespace rekor-system --dry-run=client -o yaml | kubectl --context "$CTX" apply -f - >/dev/null
if $K get secret rekor-signer-lab >/dev/null 2>&1; then echo "rekor-signer-lab ya existe"; exit 0; fi
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$TMP/rekor.key" 2>/dev/null
$K create secret generic rekor-signer-lab --from-file=private="$TMP/rekor.key"
