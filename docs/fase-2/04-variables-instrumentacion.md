# Variables e instrumentación

> **Entregable F2 · OE2** — Fase 2, entregable «tabla de variables con instrumentación».
> Issues relacionadas: `#23` (variables dependientes e instrumentación), `#39` (sección 2.8 del documento).

Este documento fija la **definición operacional** de cada variable: qué es, cómo se mide y con qué
instrumento. Sin esta definición no hay validez de constructo para RQ1 ni RQ2.

## 1. Variables independientes

| Variable | Tipo | Niveles | Operacionalización |
|----------|------|---------|--------------------|
| `condicion` | Categórica nominal | C1, C2, C3 | Clúster en el que se ejecuta el despliegue |
| `escenario` | Categórica nominal | A0, A1, A2, A3 | Artefacto y manifiesto aplicados (ver [`policies/testdata/`](../../policies/testdata/)) |

## 2. Variables dependientes

| Variable | Tipo | Unidad | Instrumento | Responde |
|----------|------|--------|-------------|----------|
| `admitido` | Binaria | {0, 1} | Código de salida de `kubectl apply` + confirmación por evento de Kubernetes | RQ1 |
| `motivo_rechazo` | Texto | — | `stderr` de `kubectl` y campo `message` del evento | RQ1, análisis cualitativo F5 |
| `latencia_admision_ms` | Continua | ms | `apiserver_admission_webhook_admission_duration_seconds` del API server | RQ2, RQ3 |
| `latencia_e2e_ms` | Continua | ms | `t₁ − t₀` medidos por el script alrededor de `kubectl apply` | RQ2 |
| `latencia_pipeline_s` | Continua | s | Marcas temporales de los pasos del workflow de GitHub Actions | RQ2 |
| `imagen_admitida` | Texto | — | `.spec.containers[].image` del objeto persistido | Verifica V1 (mutación a digest) |
| `rekor_uuid` | Texto | — | Salida de `cosign` / consulta a Rekor | Trazabilidad, capa 3 |
| `rekor_log_index` | Entero | — | ídem | Trazabilidad, capa 3 |

### 2.1 Métricas derivadas

| Métrica | Definición | Criterio |
|---------|-----------|----------|
| Tasa de detección | Proporción de ejecuciones con `admitido = 0` en celdas A1/A2/A3 | ≥ 95 % |
| Tasa de falsos positivos | Proporción de ejecuciones con `admitido = 0` en celdas A0 | < 1 % |
| p50 / p95 / p99 de latencia | Percentiles de `latencia_admision_ms` por condición | p95 < 500 ms |
| Overhead atribuible | Diferencia de percentiles respecto de C1 | — |

### 2.2 Por qué dos medidas de latencia

`latencia_admision_ms` se toma de la métrica del API server y aísla el tiempo de la llamada al webhook.
`latencia_e2e_ms` se mide desde el cliente e incluye latencia de red, autenticación y el resto del
procesamiento del API server.

La medida **confirmatoria de RQ2 es `latencia_admision_ms`**, porque es la única atribuible al mecanismo
de verificación. `latencia_e2e_ms` se reporta como contexto: es lo que percibe un operador, pero contiene
componentes que no dependen de la condición experimental.

## 3. Variables controladas

| Variable | Valor fijado | Riesgo si varía |
|----------|--------------|-----------------|
| Versión de Kubernetes | EKS v1.30+, idéntica en ambos clústeres | Cambios en la ruta de admisión del API server |
| Tipo y número de nodos | 1 × `t3.small` por clúster | Diferencias de CPU alteran la latencia del webhook |
| Región y zona de AWS | Misma para ambos clústeres | Latencia de red hacia el registro y hacia Sigstore |
| Imagen de referencia | Mismo Dockerfile, mismo tamaño | El tamaño del manifiesto afecta la resolución de digest |
| Instancia de Sigstore | Una única instancia auto-gestionada compartida | Dos instancias introducirían latencias distintas por condición |
| Registro OCI | Único registro para todas las condiciones | ídem |
| Versiones de Kyverno / Policy-Controller | Fijadas y registradas | Cambios de comportamiento entre versiones |
| Versión de cosign | Fijada | Cambios en el formato de firma o atestación |
| Carga del clúster | Sin otras cargas de trabajo | Contención de recursos en el nodo |
| Horario de ejecución | Registrado por ejecución | Permite detectar deriva temporal a posteriori |

## 4. Esquema del dataset

Formato: **JSONL** (una ejecución por línea), consolidado a CSV para el análisis.

```jsonc
{
  "run_id": "c2-a1-0042",              // identificador único de la ejecución
  "timestamp": "2026-10-01T14:23:11Z", // inicio de la ejecución (UTC)
  "condicion": "C2",                   // C1 | C2 | C3
  "escenario": "A1",                   // A0 | A1 | A2 | A3
  "repeticion": 42,                    // índice dentro de la celda
  "warmup": false,                     // true = se excluye del análisis
  "admitido": 0,                       // 1 = admitido, 0 = rechazado
  "motivo_rechazo": "...",             // texto del webhook; null si admitido
  "latencia_admision_ms": 187.4,       // métrica del API server
  "latencia_e2e_ms": 342.9,            // medida desde el cliente
  "imagen_solicitada": "…:v1.2.3",     // referencia del manifiesto
  "imagen_admitida": "…@sha256:…",     // referencia persistida; null si rechazado
  "digest_esperado": "sha256:…",       // digest legítimo de referencia
  "rekor_uuid": "…",                   // null si no aplica
  "rekor_log_index": 1043,             // null si no aplica
  "evento_k8s": "…",                   // mensaje del evento de admisión
  "excluida": false,                   // true si se descarta del análisis
  "motivo_exclusion": null             // obligatorio si excluida = true
}
```

### 4.1 Diccionario de campos

| Campo | Tipo | Nulo | Notas |
|-------|------|------|-------|
| `run_id` | string | no | Clave primaria; patrón `<condicion>-<escenario>-<repeticion>` |
| `timestamp` | ISO-8601 UTC | no | Permite detectar deriva temporal |
| `condicion` | enum | no | C1 / C2 / C3 |
| `escenario` | enum | no | A0 / A1 / A2 / A3 |
| `repeticion` | int | no | 1-indexado dentro de la celda |
| `warmup` | bool | no | Las ejecuciones de calentamiento se conservan en el dataset pero se excluyen del análisis |
| `admitido` | int | no | Variable dependiente principal de RQ1 |
| `motivo_rechazo` | string | sí | Insumo del análisis cualitativo de la Fase 5 |
| `latencia_admision_ms` | float | sí | Nulo en C1 (no hay webhook de verificación) |
| `latencia_e2e_ms` | float | no | Siempre medible |
| `imagen_admitida` | string | sí | Verifica V1: debe contener `@sha256:` cuando `admitido = 1` |
| `rekor_uuid`, `rekor_log_index` | string / int | sí | Nulos cuando el artefacto no tiene entrada en Rekor |
| `excluida` | bool | no | Toda exclusión debe justificarse; el criterio VE6 lo exige |

### 4.2 Metadatos de la corrida

Cada corrida completa genera además un archivo de metadatos con las versiones fijadas de todas las
herramientas, los identificadores de los clústeres, el digest legítimo de referencia y la semilla de
aleatorización. Sin la semilla, el orden de ejecución no sería reproducible.

## 5. Instrumentación

### 5.1 Latencia de admisión

Se obtiene del histograma del API server, que expone el tiempo de cada llamada a webhook etiquetado por
nombre del webhook y operación:

```bash
kubectl get --raw /metrics \
  | grep 'apiserver_admission_webhook_admission_duration_seconds'
```

Se usa **la misma fuente en C2 y C3**. Emplear las métricas internas de cada producto introduciría
diferencias de definición —qué incluye cada uno dentro de «su» tiempo— que confundirían la comparación
de RQ3.

### 5.2 Resultado de admisión

El código de salida de `kubectl apply` es la señal primaria. Se confirma con el evento de Kubernetes,
porque un código de salida distinto de cero también puede deberse a un error de red o de autenticación,
que no es un rechazo por política:

```bash
kubectl get events -n experimento \
  --field-selector reason=FailedCreate \
  -o json
```

Toda ejecución cuyo fallo no corresponda a un rechazo por política se marca `excluida = true` con su
motivo.

### 5.3 Verificación de la mutación a digest

Confirma que V1 se aplicó:

```bash
kubectl get deployment <nombre> -n experimento \
  -o jsonpath='{.spec.template.spec.containers[*].image}'
```

El valor debe contener `@sha256:` y coincidir con `digest_esperado` en las ejecuciones de A0.

### 5.4 Trazabilidad en Rekor

```bash
cosign verify-attestation \
  --certificate-identity "<subject autorizado>" \
  --certificate-oidc-issuer "https://token.actions.githubusercontent.com" \
  --rekor-url "https://rekor.<dominio-lab>" \
  <imagen>@<digest>
```

## 6. Validez de constructo

| Métrica | ¿Mide lo que dice medir? | Amenaza | Mitigación |
|---------|--------------------------|---------|------------|
| Tasa de detección | Sí, si el ataque es efectivo en ausencia del control | Un ataque mal construido produciría detección aparente | Criterio VE3: verificar que C1 admite los tres ataques |
| Latencia de admisión | Sí, aísla la llamada al webhook | Cachés del controlador podrían subestimarla | Nombre único por objeto; descarte del calentamiento |
| Falsos positivos | Sí | Un A0 mal preparado inflaría la tasa | Verificación previa de la firma y la atestación de la imagen legítima |
| Comparación C2 vs C3 | Solo si las políticas son equivalentes | Políticas asimétricas | Criterio VE2 y tabla de equivalencia semántica |
| Complejidad de configuración | Parcialmente | «Líneas de YAML» es un proxy imperfecto de complejidad | Se complementa con conteo de pasos manuales y registro de incidencias (Fase 5) |

La última fila es una limitación reconocida: la complejidad operativa se mide con proxies, y así se
reportará. Es preferible declararlo a presentar un número con más precisión aparente de la que tiene.
