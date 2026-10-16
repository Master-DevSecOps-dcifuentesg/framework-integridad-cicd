#!/usr/bin/env bash
# Crea en tuf-system los secretos de entrada del servidor TUF a partir del material de
# confianza de la instancia autogestionada (Fulcio, Rekor, CT-Log).
set -euo pipefail
CTX="${CTX:-kind-sigstore}"
T="${TRUST_DIR:-$(dirname "$0")/../lab/.trust}"
K="kubectl --context $CTX"
$K create namespace tuf-system --dry-run=client -o yaml | $K apply -f -
$K -n tuf-system create secret generic fulcio-server-secret --from-file=cert="$T/fulcio-chain.pem" --dry-run=client -o yaml | $K apply -f -
$K -n tuf-system create secret generic rekor-public-key    --from-file=key="$T/rekor.pub"          --dry-run=client -o yaml | $K apply -f -
$K -n tuf-system create secret generic ctlog-public-key    --from-file=public="$T/ctfe.pub"        --dry-run=client -o yaml | $K apply -f -
