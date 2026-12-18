# Framework de Integridad Verificable para CI/CD Cloud-native

Artefactos reproducibles del trabajo final de maestría **"Framework de Integridad Verificable para CI/CD
Cloud-native: Diseño, Implementación y Evaluación"**.

- **Autor:** David Alejandro Cifuentes González
- **Director:** Jairo Hernán Aponte Melo
- **Programa:** Maestría en Ingeniería de Sistemas y Computación — Universidad Nacional de Colombia
- **Línea:** Ingeniería de Software
- **Grupo:** ColSWE - Colectivo de Investigación en Ingeniería de Software
- **Metodología:** Design Science Research (Hevner et al., Peffers et al.)

## Qué es esto

Un framework que integra **SLSA provenance v1.0** + **atestaciones in-toto/DSSE** + **firmas keyless
Sigstore**, aplicado mediante **controladores de admisión de Kubernetes**, evaluado empíricamente en un
estudio experimental controlado.

Este repositorio contiene el artefacto reproducible: diseño, laboratorio local, infraestructura en AWS,
políticas de admisión, pipeline de referencia, instrumentación, conjunto de datos y análisis.
Para replicar el estudio, ver la [guía de replicación](docs/replicacion.md).

## Resultados

| | C2 · Kyverno 1.19.1 | C3 · Policy-Controller 0.13.1 |
|--|--|--|
| Detección A1 / A2 / A3 | 60/60 cada uno (cota inferior 95 %: 0,957) | 60/60 cada uno (cota inferior 95 %: 0,957) |
| Falsos positivos A0 | 0/300 (cota superior 95 %: 0,89 %) | 0/300 (cota superior 95 %: 0,89 %) |
| Sobrecosto de admisión Δp95 | 1.254 ms — no cumple p95 < 500 ms | 361 ms — cumple |

La condición sin verificación (C1) admitió los 360 ataques. Una réplica con el orden de clústeres invertido
reprodujo los resultados. La diferencia de latencia se debe a que Kyverno reinicializa su cliente TUF en cada
verificación ([bitácora de Fase 4](docs/fase-4/bitacora.md), H22). Detalle: `experiments/resultados/`.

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
  fase-2/          Diseño del artefacto y protocolo experimental (especificación inicial)
  fase-3/          Bitácora de implementación: decisiones, incidencias (I*) y hallazgos (H*)
  fase-4/          Bitácora de experimentación
  diagramas/       Fuentes de las figuras (Mermaid y matplotlib) y sus exportaciones
  replicacion.md   Guía de replicación en tres niveles
app/               Aplicación de referencia de los escenarios
lab/               Laboratorio local en kind: clústeres, Sigstore, registro, controladores y políticas
infra/
  base/            Terraform permanente: VPC, ECR, DNS y EC2 de Sigstore
  sesion/          Terraform efímero: clústeres EKS de C2 y C3
  sigstore/        Instancia de Sigstore en AWS (k3s, TUF persistente, Caddy)
  politicas/       Políticas y valores de Helm de C2 y C3 usados en el experimento
policies/          Especificación de políticas de la Fase 2 (superada por lab/ e infra/politicas/)
experiments/
  medicion/        Cliente de medición (Job en el clúster) y RBAC
  datos/           Conjunto de datos JSONL de pilotos y corridas
  analisis/        Análisis estadístico y figuras (contenedor fijado)
  resultados/      Informes y figuras generados
scripts/           Laboratorio (lab-*), AWS (aws-*) y exportación de figuras
.github/workflows/ Pipeline de referencia: construcción, firma y procedencia, escenario A2
```

## Estado por fase

| Fase | Objetivo | Estado |
|------|----------|--------|
| **F1** — Fundamentación y revisión de literatura | OE1 | ✅ Completada |
| **F2** — Diseño del artefacto y protocolo experimental | OE2 | ✅ Completada |
| **F3** — Implementación del framework | OE3 | ✅ Completada |
| **F4** — Ejecución del protocolo experimental | OE4 | ✅ Completada |
| **F5** — Síntesis, documentación y validación | — | 🟡 En revisión del director |

El seguimiento detallado vive en el
[tablero del proyecto](https://github.com/orgs/Master-DevSecOps-dcifuentesg/projects/1) y en las
[issues](https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/issues), organizadas
por fase (`Fase N`), tipo (`type: *`) y milestone (`F1`–`F5`).

## Documentos de diseño (F2)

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
