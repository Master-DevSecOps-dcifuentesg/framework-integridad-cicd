#!/usr/bin/env bash
# Expone los servicios de la instancia autogestionada como NodePort con puertos fijos.
# Debe reejecutarse tras cada `helm upgrade` del chart scaffold, que restablece los Services.
set -euo pipefail
K="kubectl --context ${CTX:-kind-sigstore}"
$K -n fulcio-system patch svc fulcio-server -p '{"spec":{"type":"NodePort","ports":[{"name":"http","port":80,"nodePort":30080}]}}' >/dev/null
$K -n rekor-system  patch svc rekor-server  -p '{"spec":{"type":"NodePort","ports":[{"name":"3000-tcp","port":80,"nodePort":30081}]}}' >/dev/null
$K -n ctlog-system  patch svc ctlog         -p '{"spec":{"type":"NodePort","ports":[{"name":"6962-tcp","port":80,"nodePort":30082}]}}' >/dev/null
$K -n tuf-system    patch svc tuf-server    -p "{\"spec\":{\"type\":\"NodePort\",\"ports\":[{\"name\":\"$($K -n tuf-system get svc tuf-server -o jsonpath='{.spec.ports[0].name}')\",\"port\":80,\"nodePort\":30083}]}}" >/dev/null
echo "Fulcio :30080  Rekor :30081  CT-Log :30082  TUF :30083"
