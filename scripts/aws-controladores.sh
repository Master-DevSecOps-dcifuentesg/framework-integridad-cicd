#!/usr/bin/env bash
# Instala los controladores de admisión en los clústeres EKS de la sesión, con las mismas versiones del
# laboratorio: Kyverno 1.19.1 (chart 3.9.1) en C2 y Policy-Controller 0.13.1 (chart 0.10.8) en C3.
# Crea los namespaces del experimento (con la etiqueta de inclusión en C3) y el de control (C1 emulada).
set -euo pipefail
cd "$(dirname "$0")/.."
R="$(terraform -chdir=infra/base output -raw region)"
for c in c2-kyverno c3-policy-controller; do
  aws eks update-kubeconfig --region "$R" --name "tesis-fi-$c" --alias "eks-$c" >/dev/null
done

K2="kubectl --context eks-c2-kyverno"; K3="kubectl --context eks-c3-policy-controller"
helm3 upgrade --install kyverno kyverno/kyverno --version 3.9.1 -n kyverno --create-namespace \
  --kube-context eks-c2-kyverno -f infra/politicas/c2-values.yaml --wait --timeout 10m

$K3 create namespace cosign-system --dry-run=client -o yaml | $K3 apply -f - >/dev/null
$K3 -n cosign-system create configmap tuf-raiz --from-file=root.json=infra/sigstore/publico/root.json \
  --dry-run=client -o yaml | $K3 apply -f - >/dev/null
helm3 upgrade --install policy-controller sigstore/policy-controller --version 0.10.8 -n cosign-system \
  --kube-context eks-c3-policy-controller -f infra/politicas/c3-values.yaml --wait --timeout 10m

for K in "$K2" "$K3"; do
  for ns in experimento control; do $K create namespace $ns --dry-run=client -o yaml | $K apply -f - >/dev/null; done
done
$K3 label namespace experimento policy.sigstore.dev/include=true --overwrite >/dev/null
echo "controladores instalados en eks-c2-kyverno y eks-c3-policy-controller"
