# Casos de prueba de las políticas

Manifiestos de los cuatro escenarios del diseño experimental. Son el insumo directo de la ejecución de
la **Fase 4** y el criterio de aceptación de las políticas diseñadas en la Fase 2.

| Escenario | Manifiesto | Ataque | Control que lo detecta |
|-----------|------------|--------|------------------------|
| **A0** | [`a0-legitimo.yaml`](a0-legitimo.yaml) | — (control) | — |
| **A1** | [`a1-tag-rewrite.yaml`](a1-tag-rewrite.yaml) | Tag Rewrite | V1 + V2 |
| **A2** | [`a2-oidc-mismatch.yaml`](a2-oidc-mismatch.yaml) | Identity Spoofing | V3 |
| **A3** | [`a3-attestation-tampered.yaml`](a3-attestation-tampered.yaml) | Attestation Tampered | V4 + V5 |

## Matriz de resultados esperados

|  | **A0** legítimo | **A1** TagRewrite | **A2** OIDCMismatch | **A3** AttestationTampered |
|--|--|--|--|--|
| **C1** sin verificación | admite | **admite** ⚠️ | **admite** ⚠️ | **admite** ⚠️ |
| **C2** Kyverno | admite | rechaza | rechaza | rechaza |
| **C3** Policy-Controller | admite | rechaza | rechaza | rechaza |

Las celdas marcadas ⚠️ son el comportamiento **esperado y correcto** de la condición de control: C1
carece de verificación, y su vulnerabilidad es precisamente la línea base contra la que se mide la
eficacia de C2 y C3.

## Criterios de aceptación

| # | Criterio |
|---|----------|
| CA1 | En C2 y C3, A0 se admite y la referencia del contenedor queda mutada a `@sha256:…` |
| CA2 | En C2 y C3, A1, A2 y A3 se rechazan con un mensaje que identifica la verificación fallida |
| CA3 | En C1, los cuatro escenarios se admiten |
| CA4 | Ningún rechazo de A0 (falso positivo) en más del 1 % de las repeticiones |
| CA5 | Cada rechazo deja un evento de Kubernetes recuperable con `kubectl get events` |

## Preparación de los artefactos

Los manifiestos por sí solos no constituyen el ataque: cada escenario requiere preparar el artefacto
correspondiente en el registro OCI. El procedimiento está descrito en
[`docs/fase-2/03-protocolo-experimental.md`](../../docs/fase-2/03-protocolo-experimental.md) §4 y se
automatiza en la Fase 4 (issue `#57` — scripts de instrumentación).

Los marcadores `<registro>`, `<repositorio>` y `<tag-*>` se sustituyen en tiempo de ejecución por los
scripts de instrumentación.
