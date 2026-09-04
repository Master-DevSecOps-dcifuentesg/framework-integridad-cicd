# Condición C3 — Sigstore Policy-Controller

Manifiestos de la condición experimental **C3**: verificación de imágenes mediante
`ClusterImagePolicy` de Sigstore Policy-Controller.

| Archivo | Contenido |
|---------|-----------|
| [`cluster-image-policy.yaml`](cluster-image-policy.yaml) | `ClusterImagePolicy` + `TrustRoot` de la instancia auto-gestionada |

## Parámetros a sustituir

| Marcador | Origen |
|----------|--------|
| `<registro>/<repositorio>` | Registro OCI del experimento |
| `<dominio-lab>` | Dominio del entorno de laboratorio |
| `certChain`, `publicKey` | Material emitido por `sigstore/scaffolding` (base64) |

> El material criptográfico **no se versiona en este repositorio**.

## Instalación (Fase 3)

```bash
# 1. Policy-Controller
helm repo add sigstore https://sigstore.github.io/helm-charts
helm install policy-controller sigstore/policy-controller \
  --namespace cosign-system --create-namespace \
  --version <version-fijada>

# 2. Namespace del experimento — DEBE llevar la etiqueta de inclusión.
#    Sin ella, Policy-Controller no intercepta las peticiones del namespace
#    y toda imagen sería admitida sin verificar.
kubectl create namespace experimento
kubectl label namespace experimento policy.sigstore.dev/include=true

# 3. TrustRoot y política (tras sustituir los parámetros)
kubectl apply -f cluster-image-policy.yaml
```

## Verificación

```bash
# El TrustRoot y la política deben existir y estar reconciliados
kubectl get trustroot sigstore-lab
kubectl get clusterimagepolicy verify-images-slsa -o yaml

# La etiqueta de inclusión debe estar presente — es el error de configuración
# más frecuente y produce falsos negativos silenciosos
kubectl get namespace experimento -o jsonpath='{.metadata.labels}'

# Imagen firmada legítimamente -> admitida
kubectl apply -f ../testdata/a0-legitimo.yaml

# Imagen sin firma -> rechazada
kubectl apply -f ../testdata/a1-tag-rewrite.yaml   # debe fallar
```

## Equivalencia con la condición C2

La política de C3 debe comprobar exactamente lo mismo que la de C2. Esta correspondencia se documenta y
se verifica en
[`docs/fase-2/02-especificacion-politicas.md`](../../docs/fase-2/02-especificacion-politicas.md#5-equivalencia-semántica-entre-c2-y-c3).

Si las dos políticas no fueran equivalentes, cualquier diferencia observada en RQ3 podría deberse a la
política y no al mecanismo de enforcement, lo que invalidaría la comparación.

## Notas de configuración

- **Etiqueta de namespace**: `policy.sigstore.dev/include=true` es obligatoria. Su omisión no produce
  error visible; simplemente el namespace deja de estar sujeto a la política. Es un punto de fricción
  operativa que debe quedar registrado para el análisis cualitativo de la Fase 5.
- **`mode: enforce`**: con `warn`, el incumplimiento solo se registra y la petición se admite.
- **Instancia auto-gestionada**: `trustRootRef` es lo que hace que Policy-Controller confíe en la CA y
  los logs del laboratorio en lugar de en la instancia pública de Sigstore.
- **Métricas**: la instrumentación de RQ2 usa
  `apiserver_admission_webhook_admission_duration_seconds` del API server, idéntica a la de C2.

## Referencias

- [Sigstore Policy-Controller](https://github.com/sigstore/policy-controller)
- [ClusterImagePolicy — documentación](https://docs.sigstore.dev/policy-controller/overview/)
- [`sigstore/scaffolding`](https://github.com/sigstore/scaffolding)
