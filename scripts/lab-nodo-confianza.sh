#!/usr/bin/env bash
# Configura containerd de un nodo kind para descargar del registro del laboratorio por HTTPS,
# confiando en la CA del laboratorio.  Uso: ./scripts/lab-nodo-confianza.sh <nodo>
set -euo pipefail
NODO="${1:?nombre del contenedor del nodo kind}"
CA="$(dirname "$0")/../lab/.trust/registro/ca.crt"
D=/etc/containerd/certs.d/kind-registry:5000
docker exec "$NODO" mkdir -p "$D"
docker cp "$CA" "$NODO:$D/ca.crt"
docker exec "$NODO" sh -c "printf '[host.\"https://kind-registry:5000\"]\n  capabilities = [\"pull\",\"resolve\"]\n  ca = \"$D/ca.crt\"\n' > $D/hosts.toml"
echo "$NODO: containerd confía en la CA del laboratorio para kind-registry:5000"
