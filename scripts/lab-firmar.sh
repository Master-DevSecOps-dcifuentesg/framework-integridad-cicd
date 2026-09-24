#!/usr/bin/env bash
# Pipeline emulado del laboratorio local: genera la procedencia SLSA v1.0 de una imagen,
# la firma de forma keyless y la atesta, con la identidad de una service account.
#
# Uso:  ./scripts/lab-firmar.sh <service-account> <imagen@sha256:...>
#   service-account: constructor (autorizada) | intruso (escenario A2)
#
# Ejemplo:
#   ./scripts/lab-firmar.sh constructor kind-registry:5000/app-referencia@sha256:e513...
set -euo pipefail

SA="${1:?service account requerida (constructor|intruso)}"
IMAGEN="${2:?referencia de imagen por digest requerida}"
[[ "$IMAGEN" == *@sha256:* ]] || { echo "La imagen debe referenciarse por digest (…@sha256:…)" >&2; exit 1; }

CTX="${CTX:-kind-sigstore}"
COSIGN="ghcr.io/sigstore/cosign/cosign:v3.1.3@sha256:9e5c2f2edc34351160407ca3416c61855bdf9403c3c5936e0f0be7fc261611b8"
BUSYBOX="busybox:1.37-musl@sha256:5cec3fc171c87218698e85a52af7087de727372aae264a787b8112901a5b0092"
REPO_URL="https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd"
COMMIT="$(git -C "$(dirname "$0")/.." rev-parse HEAD)"
JOB="firma-${SA}-$(date +%s)"

kubectl --context "$CTX" apply -f - <<EOF
apiVersion: batch/v1
kind: Job
metadata:
  name: ${JOB}
  namespace: pipeline
  labels: { app.kubernetes.io/part-of: pipeline-emulado, identidad: ${SA} }
spec:
  backoffLimit: 0
  ttlSecondsAfterFinished: 3600
  template:
    spec:
      serviceAccountName: ${SA}
      restartPolicy: Never
      securityContext: { runAsNonRoot: true, runAsUser: 65532, runAsGroup: 65532 }
      volumes:
        - name: trabajo
          emptyDir: {}
        - name: confianza
          configMap: { name: sigstore-confianza }
        # Token OIDC de la service account, con la audiencia que exige Fulcio.
        - name: oidc
          projected:
            sources:
              - serviceAccountToken: { audience: sigstore, expirationSeconds: 600, path: token }
      initContainers:
        # 1. Procedencia SLSA v1.0 (predicado). En el laboratorio local la genera el propio
        #    constructor; en la etapa EKS la genera el servicio de construcción de GitHub (nivel L3).
        - name: procedencia
          image: ${BUSYBOX}
          env:
            - { name: POD_UID, valueFrom: { fieldRef: { fieldPath: metadata.uid } } }
          command: ["sh", "-c"]
          args:
            - |
              INICIO=\$(date -u +%Y-%m-%dT%H:%M:%SZ)
              cat > /trabajo/procedencia.json <<JSON
              {
                "buildDefinition": {
                  "buildType": "https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/buildtypes/lab/v1",
                  "externalParameters": { "source": "${REPO_URL}", "ref": "refs/heads/main", "dockerfile": "app/Dockerfile" },
                  "resolvedDependencies": [
                    { "uri": "git+${REPO_URL}@refs/heads/main", "digest": { "gitCommit": "${COMMIT}" } },
                    { "uri": "pkg:docker/busybox@1.37-musl", "digest": { "sha256": "5cec3fc171c87218698e85a52af7087de727372aae264a787b8112901a5b0092" } }
                  ]
                },
                "runDetails": {
                  "builder": { "id": "https://kubernetes.io/namespaces/pipeline/serviceaccounts/${SA}" },
                  "metadata": { "invocationId": "\${POD_UID}", "startedOn": "\${INICIO}", "finishedOn": "\${INICIO}" }
                }
              }
              JSON
              cat /trabajo/procedencia.json
          volumeMounts: [ { name: trabajo, mountPath: /trabajo } ]
        # 2. Firma keyless: certificado efímero de Fulcio + registro en Rekor.
        - name: firmar
          image: ${COSIGN}
          env: [ { name: HOME, value: /trabajo }, { name: SSL_CERT_FILE, value: /confianza/registro-ca.crt } ]
          args: [ "sign", "--yes",
                  "--identity-token=/var/run/sigstore/token",
                  "--signing-config=/confianza/signing_config.json",
                  "--trusted-root=/confianza/trusted_root.json",
                  "${IMAGEN}" ]
          volumeMounts:
            - { name: trabajo, mountPath: /trabajo }
            - { name: confianza, mountPath: /confianza }
            - { name: oidc, mountPath: /var/run/sigstore }
        # 3. Atestación: la procedencia envuelta en un sobre DSSE y firmada con el mismo flujo.
        - name: atestar
          image: ${COSIGN}
          env: [ { name: HOME, value: /trabajo }, { name: SSL_CERT_FILE, value: /confianza/registro-ca.crt } ]
          args: [ "attest", "--yes",
                  "--type=slsaprovenance1", "--predicate=/trabajo/procedencia.json",
                  "--identity-token=/var/run/sigstore/token",
                  "--signing-config=/confianza/signing_config.json",
                  "--trusted-root=/confianza/trusted_root.json",
                  "${IMAGEN}" ]
          volumeMounts:
            - { name: trabajo, mountPath: /trabajo }
            - { name: confianza, mountPath: /confianza }
            - { name: oidc, mountPath: /var/run/sigstore }
      containers:
        - name: fin
          image: ${BUSYBOX}
          command: ["echo", "firma y atestación completadas para ${IMAGEN}"]
EOF

echo "Esperando al Job ${JOB}..."
if kubectl --context "$CTX" -n pipeline wait --for=condition=complete "job/${JOB}" --timeout=180s >/dev/null 2>&1; then
  echo "OK: ${JOB}"
else
  echo "FALLÓ: ${JOB}" >&2
  for c in procedencia firmar atestar; do
    echo "--- ${c} ---" >&2
    kubectl --context "$CTX" -n pipeline logs "job/${JOB}" -c "$c" --tail=15 >&2 || true
  done
  exit 1
fi
