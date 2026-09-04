# Framework de Integridad Verificable para CI/CD Cloud-native

Artefactos reproducibles del trabajo final de maestría **"Framework de Integridad Verificable para CI/CD
Cloud-native: Diseño, Implementación y Evaluación"**.

- **Autor:** David Alejandro Cifuentes González
- **Director:** Jairo Hernán Aponte Melo
- **Programa:** Maestría en Ingeniería de Sistemas y Computación — Universidad Nacional de Colombia
- **Línea:** Ingeniería de Software
- **Metodología:** Design Science Research (Hevner et al., Peffers et al.)

## Qué es esto

Un framework que integra **SLSA provenance v1.0** + **atestaciones in-toto/DSSE** + **firmas keyless
Sigstore**, aplicado mediante **controladores de admisión de Kubernetes**, evaluado empíricamente en un
estudio experimental controlado.

Este repositorio contiene el artefacto reproducible: arquitectura, políticas de admisión, pipeline de
referencia, protocolo experimental y —al cierre del trabajo— el dataset de experimentos.

## Preguntas de investigación

| RQ | Pregunta | Criterio de éxito |
|----|----------|-------------------|
| **RQ1** | ¿Con qué eficacia detecta el framework integrado las amenazas A1 (tag rewrite), A2 (identity spoofing) y A3 (build process compromise)? | Tasa de detección ≥ 95 % |
| **RQ2** | ¿Cuál es el overhead operativo que introduce la verificación en el flujo de despliegue continuo? | Latencia de admisión p95 < 500 ms |
| **RQ3** | ¿Existen diferencias estadísticamente significativas entre Kyverno y Sigstore Policy-Controller? | — (contraste estadístico) |

Adicionalmente: tasa de falsos positivos < 1 %.

## Diseño experimental

|  | **A0** legítimo | **A1** TagRewrite | **A2** OIDCMismatch | **A3** AttestationTampered |
|--|--|--|--|--|
| **C1** sin verificación | admite | admite | admite | admite |
| **C2** Kyverno | admite | rechaza | rechaza | rechaza |
| **C3** Policy-Controller | admite | rechaza | rechaza | rechaza |

## Estructura

```
docs/
  fase-2/       Entregable F2 — diseño del artefacto y protocolo experimental
  diagramas/    Fuentes Mermaid (.mmd) y exportaciones PNG de las figuras
policies/
  kyverno/            ClusterPolicy verifyImages (condición C2)
  policy-controller/  ClusterImagePolicy (condición C3)
  testdata/           Manifiestos de prueba: A0 legítimo y ataques A1/A2/A3
experiments/
  protocolo/    Instrumentación y datasets (Fase 4)
scripts/        Utilidades de build, exportación de diagramas y análisis
```

## Estado por fase

| Fase | Objetivo | Estado |
|------|----------|--------|
| **F1** — Fundamentación y revisión de literatura | OE1 | ✅ Completada |
| **F2** — Diseño del artefacto y protocolo experimental | OE2 | 🟡 En curso |
| **F3** — Implementación del framework | OE3 | ⬜ Pendiente |
| **F4** — Ejecución del protocolo experimental | OE4 | ⬜ Pendiente |
| **F5** — Síntesis, documentación y validación | — | ⬜ Pendiente |

El seguimiento detallado vive en el
[tablero del proyecto](https://github.com/orgs/Master-DevSecOps-dcifuentesg/projects/1) y en las
[issues](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues), organizadas
por fase (`Fase N`), tipo (`type: *`) y milestone (`F1`–`F5`).

## Entregable F2 (actual)

| Documento | Contenido |
|-----------|-----------|
| [Arquitectura](docs/fase-2/01-arquitectura.md) | Framework en 3 capas: CI/CD, admission control y auditabilidad |
| [Especificación de políticas](docs/fase-2/02-especificacion-politicas.md) | Identidades OIDC autorizadas y predicados SLSA requeridos |
| [Protocolo experimental](docs/fase-2/03-protocolo-experimental.md) | Diseño factorial, procedimiento y plan de análisis estadístico |
| [Variables e instrumentación](docs/fase-2/04-variables-instrumentacion.md) | Definición operacional de variables y esquema del dataset |
| [Índice del entregable](docs/fase-2/README.md) | Trazabilidad entregable → issues |

## Consideraciones éticas

Los experimentos se ejecutan sobre una **instancia auto-gestionada de Sigstore** (Fulcio + Rekor + CT-Log
vía [`sigstore/scaffolding`](https://github.com/sigstore/scaffolding)) para no contaminar los logs de
transparencia públicos con firmas experimentales. No se manipulan repositorios de terceros y los datos
recolectados no contienen información personal identificable.

## Licencia

[Apache License 2.0](LICENSE). Los lineamientos de propiedad intelectual aplicables son los del
Acuerdo 035 de 2003 del Consejo Académico de la Universidad Nacional de Colombia.
