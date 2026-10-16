#!/usr/bin/env bash
# Renderiza y aplica las políticas de C2 (raíz TUF pública embebida) y C3 en los clústeres EKS, y reinicia
# los controladores: el cliente TUF conserva estado de proceso (bitácora, H9).
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=infra/politicas/c2-kyverno.generada.yaml
sed "s|__TUF_ROOT_B64__|$(base64 -w0 infra/sigstore/publico/root.json)|" infra/politicas/c2-kyverno.yaml > "$OUT"
kubectl --context eks-c2-kyverno apply -f "$OUT" 2>&1 | grep -v "^Warning"
kubectl --context eks-c3-policy-controller apply -f infra/politicas/c3-policy-controller.yaml
kubectl --context eks-c2-kyverno -n kyverno rollout restart deploy/kyverno-admission-controller >/dev/null
kubectl --context eks-c3-policy-controller -n cosign-system rollout restart deploy/policy-controller-webhook >/dev/null
kubectl --context eks-c2-kyverno -n kyverno rollout status deploy/kyverno-admission-controller --timeout=180s
kubectl --context eks-c3-policy-controller -n cosign-system rollout status deploy/policy-controller-webhook --timeout=180s
