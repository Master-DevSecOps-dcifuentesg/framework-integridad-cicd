#!/usr/bin/env bash
# Ejecuta una corrida del experimento (Fase 4) en los dos clústeres EKS y recoge el conjunto de datos.
#
# Uso:  ./scripts/aws-experimento.sh <corrida> <semilla> [piloto]
#   piloto: tamaños reducidos (A0=10, ataques=5, calentamiento=3) para verificar la instrumentación.
#
# Por clúster: reinicia el controlador (el cliente TUF conserva estado de proceso, H9), lanza el Job de
# medición con su plan y guarda la salida JSONL en experiments/datos/<corrida>/<cluster>.jsonl.
# El orden de los clústeres se contrabalancea según la paridad de la semilla.
set -euo pipefail
cd "$(dirname "$0")/.."
CORRIDA="${1:?corrida}"; SEMILLA="${2:?semilla}"; MODO="${3:-completa}"
ECR_URL="$(terraform -chdir=infra/base output -raw ecr_repositorio)"
SALIDA="experiments/datos/$CORRIDA"; mkdir -p "$SALIDA"

if [ "$MODO" = "piloto" ]; then N0=10; NA=5; CAL=3; else N0=300; NA=60; CAL=20; fi

declare -A COND=( [c2-kyverno]=C2 [c3-policy-controller]=C3 )
declare -A CTRL=( [c2-kyverno]="kyverno/kyverno-admission-controller" [c3-policy-controller]="cosign-system/policy-controller-webhook" )
ORDEN=(c2-kyverno c3-policy-controller); [ $((SEMILLA % 2)) -eq 1 ] && ORDEN=(c3-policy-controller c2-kyverno)
echo "corrida $CORRIDA, semilla $SEMILLA, modo $MODO, orden: ${ORDEN[*]}"

for i in "${!ORDEN[@]}"; do
  c="${ORDEN[$i]}"; K="kubectl --context eks-$c"; cond="${COND[$c]}"
  ns_ctrl="${CTRL[$c]%%/*}"; dep="${CTRL[$c]##*/}"

  $K -n "$ns_ctrl" rollout restart "deploy/$dep" >/dev/null
  $K -n "$ns_ctrl" rollout status "deploy/$dep" --timeout=300s >/dev/null

  $K apply -f experiments/medicion/rbac.yaml >/dev/null
  $K -n medicion delete job medicion --ignore-not-found --wait=true >/dev/null
  $K -n medicion create configmap cliente-medicion --from-file=experiments/medicion/cliente.py \
    --dry-run=client -o yaml | $K apply -f - >/dev/null
  PLAN=$(python3 - "$c" "$cond" "$ECR_URL" "$((SEMILLA * 10 + i))" "$CORRIDA" "$N0" "$NA" "$CAL" <<'PY'
import json, sys
c, cond, ecr, semilla, corrida, n0, na, cal = sys.argv[1:]
print(json.dumps({
  "corrida": corrida, "cluster": c, "semilla": int(semilla), "imagen_base": ecr, "calentamiento": int(cal),
  "condiciones": {cond: "experimento", "C1": "control"},
  "escenarios": {"A0": {"n": int(n0), "etiquetas": ["legitima"]},
                 "A1": {"n": int(na), "etiquetas": ["a1"]},
                 "A2": {"n": int(na), "etiquetas": ["intruso"]},
                 "A3": {"n": int(na), "etiquetas": ["a3", "a3m"]}},
}))
PY
)
  $K -n medicion create configmap plan-medicion --from-literal=plan.json="$PLAN" \
    --dry-run=client -o yaml | $K apply -f - >/dev/null
  $K apply -f experiments/medicion/job.yaml >/dev/null
  echo "[$c] Job lanzado; esperando…"
  $K -n medicion wait --for=condition=complete job/medicion --timeout=7200s >/dev/null \
    || { echo "[$c] el Job no completó" >&2; $K -n medicion logs job/medicion --tail=20 >&2; exit 1; }
  $K -n medicion logs job/medicion > "$SALIDA/$c.jsonl"
  python3 - "$SALIDA/$c.jsonl" <<'PY'
import json, sys, collections
r=[json.loads(l) for l in open(sys.argv[1]) if l.startswith("{")]
rep=[x for x in r if x.get("tipo")=="repeticion"]
c=collections.Counter((x["condicion"],x["escenario"],x["admitido"]) for x in rep if not x["warmup"])
print(f"  {len(rep)} repeticiones, excluidas: {sum(1 for x in rep if x['excluida'])}")
for k in sorted(c, key=str): print("   ", k, c[k])
PY
done
echo "datos en $SALIDA/"
