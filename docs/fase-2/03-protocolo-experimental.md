# Protocolo experimental

> **Entregable F2 · OE2** — Fase 2, bullet «Diseño del protocolo experimental: definición operacional de
> variables independientes y dependientes».
> Issues relacionadas: `#22` (variables independientes), `#24` (tamaño de muestra y análisis estadístico),
> `#30` (casos de prueba).
>
> Las variables dependientes y su instrumentación se detallan en
> [`04-variables-instrumentacion.md`](04-variables-instrumentacion.md).

## 1. Preguntas e hipótesis

| RQ | Pregunta | Hipótesis nula | Criterio |
|----|----------|----------------|----------|
| **RQ1** | ¿Con qué eficacia detecta el framework A1, A2 y A3? | H₀₁: la tasa de detección en C2 y C3 es < 95 % | Límite inferior del IC 95 % ≥ 0,95 |
| **RQ2** | ¿Cuál es el overhead de la verificación? | H₀₂: la latencia p95 de admisión es ≥ 500 ms | p95 < 500 ms con IC bootstrap |
| **RQ3** | ¿Difieren Kyverno y Policy-Controller? | H₀₃: no hay diferencia en eficacia ni en latencia entre C2 y C3 | α = 0,05 con corrección de Bonferroni |
| — | Falsos positivos | H₀₄: la tasa de rechazo de despliegues legítimos es ≥ 1 % | Límite superior del IC 95 % < 0,01 |

## 2. Variables independientes

### 2.1 Condición de enforcement

| Nivel | Descripción | Implementación |
|-------|-------------|----------------|
| **C1** | Sin verificación (control) | Clúster sin controlador de verificación de imágenes |
| **C2** | Kyverno | [`ClusterPolicy verify-images-slsa`](../../policies/kyverno/verify-images-slsa.yaml) |
| **C3** | Sigstore Policy-Controller | [`ClusterImagePolicy verify-images-slsa`](../../policies/policy-controller/cluster-image-policy.yaml) |

C1 no es un mero punto de referencia de latencia: es la evidencia de que las amenazas **son efectivas**
en ausencia del framework. Sin esa condición, un resultado de «0 despliegues maliciosos exitosos» sería
ambiguo entre «el control funciona» y «el ataque estaba mal construido».

### 2.2 Escenario

| Nivel | Descripción | Manifiesto |
|-------|-------------|------------|
| **A0** | Despliegue legítimo (control) | [`a0-legitimo.yaml`](../../policies/testdata/a0-legitimo.yaml) |
| **A1** | Tag Rewrite | [`a1-tag-rewrite.yaml`](../../policies/testdata/a1-tag-rewrite.yaml) |
| **A2** | Identity Spoofing (OIDC mismatch) | [`a2-oidc-mismatch.yaml`](../../policies/testdata/a2-oidc-mismatch.yaml) |
| **A3** | Attestation Tampered | [`a3-attestation-tampered.yaml`](../../policies/testdata/a3-attestation-tampered.yaml) |

## 3. Diseño factorial

Diseño **3 × 4** completo (3 condiciones × 4 escenarios = 12 celdas), donde la fila A0 corresponde a los
despliegues legítimos de control.

|  | **A0** | **A1** | **A2** | **A3** |
|--|--|--|--|--|
| **C1** | admite | admite ⚠️ | admite ⚠️ | admite ⚠️ |
| **C2** | admite | rechaza | rechaza | rechaza |
| **C3** | admite | rechaza | rechaza | rechaza |

Las celdas ⚠️ son el comportamiento esperado de la condición de control.

### 3.1 Tamaño de muestra

El tamaño de muestra se deriva del criterio de éxito de cada celda, no de una convención.

Para una proporción observada de éxito perfecto (0 fallos en *n* ensayos), el límite inferior del
intervalo de Wilson unilateral al 95 % —equivalente a la *regla de tres*, que acota la tasa de fallo en
3/*n*— determina el *n* mínimo necesario para sostener cada afirmación:

| n | Límite inferior 95 % (0 fallos) | Cota de la tasa de fallo |
|---|--------------------------------|---------------------------|
| 30 | 0,9173 | 10,0 % |
| **60** | **0,9568** | **5,0 %** |
| 100 | 0,9737 | 3,0 % |
| **300** | **0,9911** | **1,0 %** |

| Celda | n | Justificación |
|-------|---|---------------|
| **A0** (por condición) | **300** | Para afirmar falsos positivos < 1 % se requiere n ≥ 300 (regla de tres: 3/300 = 1 %). Las mismas 300 ejecuciones proporcionan la muestra de latencia. |
| **A1, A2, A3** (por condición) | **60** | Para afirmar detección ≥ 95 % se requiere n ≥ 60 (límite inferior 0,9568 ≥ 0,95). |

**Total: 3 × 300 + 3 × 3 × 60 = 900 + 540 = 1 440 ejecuciones**, más 20 ejecuciones de calentamiento
por condición que se descartan del análisis.

### 3.2 Análisis de poder a priori

Para RQ3, el contraste de latencias entre C2 y C3 dispone de n = 300 por grupo. Bajo la aproximación de
Noether para la prueba de Mann-Whitney (α = 0,05 bilateral):

| n por grupo | δ de Cliff = 0,20 (efecto pequeño) | δ = 0,30 |
|-------------|-----------------------------------|----------|
| 100 | 0,69 | 0,96 |
| 200 | 0,93 | 0,99 |
| **300** | **0,99** | **> 0,99** |

Con n = 300 el diseño tiene poder ≥ 0,98 para detectar incluso efectos pequeños en latencia. En cambio,
para el contraste de **eficacia** entre C2 y C3 (n = 60 por celda), si ambas condiciones detectan el
100 % no hay diferencia que contrastar: el resultado se reportará como **equivalencia observada** con su
intervalo de confianza, no como «ausencia de diferencia significativa». Esta limitación se declara como
amenaza a la validez de conclusión en la Fase 5.

## 4. Procedimiento

### 4.1 Preparación común

1. Provisionar los clústeres de C2 y C3 con configuración idéntica salvo el controlador (Fase 3).
2. Verificar la paridad de configuración y registrar todas las versiones de herramientas.
3. Construir, firmar y atestar la imagen legítima mediante el workflow autorizado.
4. Registrar el digest legítimo, el UUID y el `logIndex` de Rekor.
5. Ejecutar 20 despliegues de calentamiento por condición y **descartarlos**: la primera invocación del
   webhook incluye establecimiento de conexión TLS y llenado de cachés que no representan el estado
   estacionario.

### 4.2 Preparación de A1 — Tag Rewrite

1. Publicar la imagen legítima con el tag `T`.
2. Construir una imagen distinta y publicarla **sin firmar**.
3. Reescribir `T` para que apunte al digest de la imagen sin firmar.
4. Verificar que `T` resuelve al digest no firmado y que el digest legítimo sigue firmado.

El manifiesto de despliegue es idéntico al de A0: lo que cambia es el contenido al que apunta el tag.
Esa indistinguibilidad desde el manifiesto es precisamente lo que hace peligroso al ataque.

### 4.3 Preparación de A2 — OIDC Mismatch

1. Construir la imagen.
2. Firmarla de forma keyless con una identidad OIDC **distinta de la autorizada**: mismo issuer, otro
   `subject` (otro workflow del mismo repositorio).
3. Generar y atestar un provenance declarando un `builder.id` no autorizado.
4. Verificar que la firma es criptográficamente válida y está incluida en Rekor.

El paso 4 es esencial: si la firma fuese inválida, el escenario probaría V2 en lugar de V3 y no mediría
lo que pretende.

### 4.4 Preparación de A3 — Attestation Tampered

1. Construir, firmar y atestar la imagen correctamente.
2. Descargar el envelope DSSE de la atestación.
3. Modificar `runDetails.builder.id` (o el digest de un material) en el `payload` **sin volver a firmar**.
4. Publicar el envelope adulterado como artefacto adjunto del mismo digest.
5. Verificar que la imagen y su firma siguen siendo legítimas y que solo la atestación está adulterada.

### 4.5 Ejecución de una celda

Para cada repetición:

1. Generar un nombre único para el objeto (evita colisiones y cachés de admisión por nombre).
2. Registrar `t₀`.
3. Aplicar el manifiesto y capturar el código de salida y la salida estándar/error.
4. Registrar `t₁`.
5. Consultar las métricas de admisión del API server y los eventos de Kubernetes.
6. Registrar la fila en el dataset.
7. Eliminar el objeto y esperar a la reconciliación antes de la siguiente repetición.

### 4.6 Aleatorización

El orden de ejecución de las repeticiones se **aleatoriza dentro de cada condición**, mezclando los
cuatro escenarios. Sin aleatorización, ejecutar los 300 despliegues de A0 en bloque y después los de
ataque confundiría cualquier deriva temporal del entorno (calentamiento de cachés, variación de carga
del plano de control) con el efecto del escenario.

Las condiciones **no** se aleatorizan entre sí porque residen en clústeres distintos; el orden de
ejecución de los clústeres se contrabalancea y se registra la marca temporal de cada ejecución para
poder detectar deriva a posteriori.

## 5. Plan de análisis estadístico

### 5.1 Eficacia de detección (RQ1)

- **Estimador:** proporción de ejecuciones rechazadas por celda.
- **Intervalo:** Wilson al 95 %, apropiado para proporciones cercanas a los extremos, donde la
  aproximación normal de Wald produce intervalos degenerados.
- **Contraste:** prueba binomial exacta unilateral contra p₀ = 0,95.

### 5.2 Overhead (RQ2)

- **Estimadores:** p50, p95 y p99 de la latencia de admisión por condición.
- **Intervalos:** bootstrap percentil con 10 000 remuestreos. El p99 con n = 300 se apoya en pocas
  observaciones extremas, por lo que se reporta como **descriptivo** con su intervalo; el criterio
  confirmatorio se establece sobre el p95.
- **Overhead atribuible:** diferencia de la distribución de C2 (y C3) respecto de C1.
- No se asume normalidad: las latencias de admisión son típicamente asimétricas con cola derecha.

### 5.3 Comparación entre mecanismos (RQ3)

| Contraste | Prueba | Tamaño de efecto |
|-----------|--------|------------------|
| Latencia C2 vs C3 (A0) | Mann-Whitney U (bilateral) | δ de Cliff con IC bootstrap |
| Detección C2 vs C3 (A1) | Fisher exacto | Diferencia de proporciones con IC |
| Detección C2 vs C3 (A2) | Fisher exacto | ídem |
| Detección C2 vs C3 (A3) | Fisher exacto | ídem |

**Corrección por comparaciones múltiples:** Bonferroni sobre las 4 comparaciones de RQ3
(α ajustado = 0,05 / 4 = 0,0125).

El tamaño de efecto se reporta **siempre**, con o sin significación: con n = 300 por grupo, una
diferencia de latencia estadísticamente significativa puede ser irrelevante en la práctica, y la
magnitud es lo que informa la decisión de un practitioner.

### 5.4 Falsos positivos

- **Estimador:** proporción de ejecuciones de A0 rechazadas, por condición.
- **Intervalo:** Wilson al 95 %.
- **Criterio:** límite superior del intervalo < 0,01.

### 5.5 Verificación de supuestos

| Prueba | Supuesto | Verificación |
|--------|----------|--------------|
| Binomial exacta | Independencia entre ensayos | Aleatorización + eliminación del objeto entre repeticiones |
| Mann-Whitney U | Independencia; formas de distribución comparables | Inspección gráfica de las distribuciones y contraste de dispersión |
| Fisher exacto | Independencia; marginales fijos | Diseño de la ejecución |
| Bootstrap | Muestra representativa | Descarte del calentamiento; registro de deriva temporal |

## 6. Criterios de validez del experimento

El experimento se considera válido solo si se cumplen previamente:

| # | Criterio |
|---|----------|
| VE1 | Los clústeres de C2 y C3 son idénticos salvo por el controlador de admisión, con paridad verificada y documentada |
| VE2 | Las políticas de C2 y C3 son semánticamente equivalentes según la tabla de [`02-especificacion-politicas.md`](02-especificacion-politicas.md#5-equivalencia-semántica-entre-c2-y-c3) |
| VE3 | En C1, los tres ataques se admiten (los ataques son efectivos en ausencia del framework) |
| VE4 | Las ejecuciones de calentamiento se descartaron del análisis |
| VE5 | Todas las versiones de herramientas quedaron fijadas y registradas |
| VE6 | Ninguna ejecución se excluyó del dataset sin registrar el motivo |

## 7. Reproducibilidad

El protocolo se automatiza en la Fase 4 (issue `#57`). El dataset resultante, los scripts de ejecución y
los scripts de análisis se publican bajo Apache 2.0 junto con una guía de replicación, atendiendo al gap
4 identificado en la revisión de literatura: la ausencia de protocolos experimentales reproducibles en
este dominio.

## Referencias

- Wilson, E. B. (1927). Probable inference, the law of succession, and statistical inference.
  *JASA*, 22(158), 209–212.
- Hanley, J. A. & Lippman-Hand, A. (1983). If nothing goes wrong, is everything all right?
  *JAMA*, 249(13), 1743–1745. (regla de tres)
- Noether, G. E. (1987). Sample size determination for some common nonparametric tests.
  *JASA*, 82(398), 645–647.
- Cliff, N. (1993). Dominance statistics: Ordinal analyses to answer ordinal questions.
  *Psychological Bulletin*, 114(3), 494–509.
