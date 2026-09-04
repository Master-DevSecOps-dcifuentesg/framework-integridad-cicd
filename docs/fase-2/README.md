# Entregable F2 — Diseño del artefacto y protocolo experimental

> **Fase 2 · OE2** — «Diseñar el framework de verificación integrando SLSA provenance, atestaciones
> in-toto/DSSE y firmas keyless Sigstore, especificando arquitectura de componentes, políticas de
> verificación y protocolo experimental con definición operacional de variables dependientes e
> independientes.»

## Contenido del entregable

| Componente comprometido en la propuesta | Dónde está |
|-----------------------------------------|------------|
| Arquitectura documentada (3 capas) | [`01-arquitectura.md`](01-arquitectura.md) |
| Especificación de políticas de verificación | [`02-especificacion-politicas.md`](02-especificacion-politicas.md) |
| Protocolo experimental y plan de análisis | [`03-protocolo-experimental.md`](03-protocolo-experimental.md) |
| Tabla de variables con instrumentación | [`04-variables-instrumentacion.md`](04-variables-instrumentacion.md) |
| Diagramas (arquitectura, firma keyless, verificación) | [`../diagramas/`](../diagramas/) |
| Manifiestos de política Kyverno | [`../../policies/kyverno/`](../../policies/kyverno/) |
| Manifiestos de política Policy-Controller | [`../../policies/policy-controller/`](../../policies/policy-controller/) |
| Casos de prueba (A0/A1/A2/A3) | [`../../policies/testdata/`](../../policies/testdata/) |

## Figuras

| Figura | Fuente | Imagen |
|--------|--------|--------|
| 2.1 Arquitectura en 3 capas | [`.mmd`](../diagramas/arquitectura-3-capas.mmd) | [`.png`](../diagramas/arquitectura-3-capas.png) |
| 2.2 Flujo de firma keyless | [`.mmd`](../diagramas/flujo-firma-keyless.mmd) | [`.png`](../diagramas/flujo-firma-keyless.png) |
| 2.3 Flujo de verificación en admisión | [`.mmd`](../diagramas/flujo-verificacion-admission.mmd) | [`.png`](../diagramas/flujo-verificacion-admission.png) |

Regenerar las imágenes: `./scripts/render-diagramas.sh`

## Trazabilidad con las issues

| Issue | Tarea | Artefacto |
|-------|-------|-----------|
| [#19](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/19) | Arquitectura en 3 capas | `01-arquitectura.md` |
| [#20](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/20) | Identidades OIDC autorizadas | `02-especificacion-politicas.md` §1 |
| [#21](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/21) | Predicados SLSA requeridos | `02-especificacion-politicas.md` §2 |
| [#22](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/22) | Variables independientes | `03-protocolo-experimental.md` §2–3 |
| [#23](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/23) | Variables dependientes e instrumentación | `04-variables-instrumentacion.md` |
| [#24](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/24) | Tamaño de muestra y análisis estadístico | `03-protocolo-experimental.md` §3.1–3.2, §5 |
| [#25](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/25) | Diagrama de arquitectura | `arquitectura-3-capas.mmd/.png` |
| [#26](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/26) | Diagrama de firma keyless | `flujo-firma-keyless.mmd/.png` |
| [#27](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/27) | Diagrama de verificación en admisión | `flujo-verificacion-admission.mmd/.png` |
| [#28](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/28) | Manifiestos Kyverno | `policies/kyverno/` |
| [#29](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/29) | Manifiestos Policy-Controller | `policies/policy-controller/` |
| [#30](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/30) | Casos de prueba | `policies/testdata/` |
| [#31](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/31) | Consolidación del entregable | este documento |

## Decisiones que quedan fijadas en esta fase

1. **Diseño factorial 3 × 4** (C1/C2/C3 × A0/A1/A2/A3), con A0 y C1 como controles.
2. **Tamaño de muestra derivado del criterio**, no convencional: n = 300 en las celdas A0 (para sostener
   falsos positivos < 1 %) y n = 60 en las celdas de ataque (para sostener detección ≥ 95 %).
   Total: 1 440 ejecuciones.
3. **Medida confirmatoria de RQ2**: `apiserver_admission_webhook_admission_duration_seconds`, la misma
   fuente en C2 y C3.
4. **Equivalencia semántica** entre las políticas de C2 y C3 como precondición de validez de RQ3, con
   tabla de correspondencia verificable.
5. **Instancia auto-gestionada de Sigstore** por razones éticas y de control de variables de confusión.

## Qué queda pendiente para la Fase 3

Los manifiestos están **parametrizados**: los endpoints de la instancia auto-gestionada, el registro OCI
y el material criptográfico se materializan al desplegar el laboratorio. El material criptográfico no se
versiona en este repositorio.

La validación de los manifiestos contra un clúster real (`kubectl --dry-run=server`, `kyverno test`) es
parte de la Fase 3, issue
[#48](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues/48).
