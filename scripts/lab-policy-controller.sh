#!/usr/bin/env bash
# Instala o actualiza Sigstore Policy-Controller (condición C3) confiando en la CA del registro del laboratorio.
set -euo pipefail
cd "$(dirname "$0")/.."
CTX="${CTX:-kind-c3-policy-controller}"; K="kubectl --context $CTX"
$K create namespace cosign-system --dry-run=client -o yaml | $K apply -f - >/dev/null
$K -n cosign-system create configmap tuf-raiz --from-file=root.json=lab/.trust/tuf-root.json --dry-run=client -o yaml | $K apply -f - >/dev/null
$K -n cosign-system create configmap registro-ca --from-file=ca.crt=lab/.trust/registro/ca.crt --dry-run=client -o yaml | $K apply -f - >/dev/null
helm3 upgrade --install policy-controller sigstore/policy-controller --version 0.10.8 -n cosign-system \
  --kube-context "$CTX" -f lab/policy-controller/values.yaml --wait --timeout 10m
