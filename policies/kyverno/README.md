# Condición C2 — Kyverno

Manifiestos de la condición experimental **C2**: verificación de imágenes mediante la regla
`verifyImages` de Kyverno.

| Archivo | Contenido |
|---------|-----------|
| [`verify-images-slsa.yaml`](verify-images-slsa.yaml) | `ClusterPolicy` que implementa V1–V5 |

## Parámetros a sustituir

Los manifiestos están parametrizados; los valores concretos se materializan en la **Fase 3**
(issue `#44` — despliegue de la instancia auto-gestionada de Sigstore).

| Marcador | Origen |
|----------|--------|
| `<registro>/<repositorio>` | Registro OCI del experimento |
| `<dominio-lab>` | Dominio del entorno de laboratorio |
| Certificado raíz de Fulcio | Emitido por `sigstore/scaffolding` |
| Claves públicas de Rekor y CT-Log | Emitidas por `sigstore/scaffolding` |

> El material criptográfico **no se versiona en este repositorio**. Se inyecta en el momento del
> despliegue desde el estado de `sigstore/scaffolding`.

## Instalación (Fase 3)

```bash
# 1. Kyverno
helm repo add kyverno https://kyverno.github.io/kyverno
helm install kyverno kyverno/kyverno \
  --namespace kyverno --create-namespace \
  --version <version-fijada>

# 2. Namespace del experimento
kubectl create namespace experimento

# 3. Política (tras sustituir los parámetros)
kubectl apply -f verify-images-slsa.yaml
```

## Verificación

```bash
# La política debe quedar en estado Ready
kubectl get clusterpolicy verify-images-slsa -o jsonpath='{.status.conditions}'

# Imagen firmada legítimamente -> admitida, con la referencia mutada a digest
kubectl apply -f ../testdata/a0-legitimo.yaml
kubectl get pod -n experimento -o jsonpath='{.items[*].spec.containers[*].image}'
# Debe mostrar una referencia @sha256:..., no el tag original

# Imagen sin firma -> rechazada
kubectl apply -f ../testdata/a1-tag-rewrite.yaml   # debe fallar
```

## Notas de configuración

- **`failurePolicy: Fail`** es deliberado. Con `Ignore`, una caída del webhook convertiría el control
  de seguridad en un bypass silencioso, lo que invalidaría el experimento y sería una mala práctica en
  producción.
- **`background: false`** evita que el escaneo en segundo plano introduzca carga no atribuible a la ruta
  de admisión, que es lo que mide RQ2.
- **`validationFailureAction`**: desde Kyverno v1.13 este campo está en proceso de sustitución por
  `spec.rules[].validate.failureAction` para reglas `validate`. Antes de ejecutar el experimento debe
  verificarse cuál es el campo efectivo en la versión exactamente instalada y dejarlo registrado en la
  lista de verificación de configuración del Entregable F3.
- **Métricas**: la instrumentación de RQ2 usa
  `apiserver_admission_webhook_admission_duration_seconds` del API server, no las métricas propias de
  Kyverno, para que la medición sea idéntica en C2 y C3.

## Referencias

- [Kyverno — Verify Images](https://kyverno.io/docs/writing-policies/verify-images/)
- [Kyverno — Keyless signing](https://kyverno.io/docs/writing-policies/verify-images/sigstore/#keyless-signing-and-verification)
