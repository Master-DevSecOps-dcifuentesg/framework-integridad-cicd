#!/usr/bin/env bash
# Aplica la ClusterImagePolicy de C3 y
# etiqueta el namespace del experimento: sin policy.sigstore.dev/include=true,
# Policy-Controller no intercepta el namespace y admite todo sin verificar.
set -euo pipefail
cd "$(dirname "$0")/.."
CTX="${CTX:-kind-c3-policy-controller}"; K="kubectl --context $CTX"
OUT=lab/policy-controller/politica-lab.generada.yaml
T=lab/.trust
cp lab/policy-controller/politica-lab.yaml "$OUT"
$K create namespace experimento --dry-run=client -o yaml | $K apply -f - >/dev/null
$K label namespace experimento policy.sigstore.dev/include=true --overwrite >/dev/null
$K apply -f "$OUT"
