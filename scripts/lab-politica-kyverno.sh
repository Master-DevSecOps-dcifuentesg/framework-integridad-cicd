#!/usr/bin/env bash
# Renderiza la ImageValidatingPolicy de C2 con la raíz TUF del laboratorio y la aplica.
set -euo pipefail
cd "$(dirname "$0")/.."
CTX="${CTX:-kind-c2-kyverno}"
OUT=lab/kyverno/politica-lab.generada.yaml
python3 - lab/kyverno/politica-lab.yaml lab/.trust/tuf-root.json "$OUT" <<'PY'
import base64, sys
plantilla, raiz, salida = sys.argv[1:]
root = base64.b64encode(open(raiz, "rb").read()).decode()
open(salida, "w").write(open(plantilla).read().replace("__TUF_ROOT_B64__", root))
PY
kubectl --context "$CTX" create namespace experimento --dry-run=client -o yaml | kubectl --context "$CTX" apply -f - >/dev/null
kubectl --context "$CTX" apply -f "$OUT"
