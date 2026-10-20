# Bitácora de experimentación — Fase 4 (OE4)

Registro de decisiones, incidencias y hallazgos durante la instrumentación y la ejecución del experimento.
Es el insumo del capítulo 4 (resultados) y de la sección 5.2 (amenazas a la validez). Mismas convenciones
de tipo que la bitácora de la Fase 3 (`decisión`, `incidencia`, `hallazgo`, `desviación`); la numeración
de incidencias y hallazgos continúa la de esa bitácora.

---

## 2026-10-19 — Instrumentación y piloto

### Decisiones

- **`decisión`** **Admisión en modo *dry-run*** (aprobado con el autor). Cada repetición es un
  `POST /api/v1/namespaces/<ns>/pods?dryRun=All`: el API server ejecuta la cadena completa de admisión
  (webhooks mutantes y validantes) sin persistir ni programar el pod. Aísla exactamente lo que miden RQ1 y
  RQ2 y elimina el ruido de planificación, la descarga de imágenes y el límite de 11 pods por nodo de
  `t3.small` (I25). Los webhooks de verificación declaran `sideEffects: NoneOnDryRun` (Kyverno) y
  `None` (Policy-Controller), condición para que el API server los invoque en *dry-run*.
- **`decisión`** **C1 como espacio de nombres sin política en cada clúster** (aprobado con el autor):
  `experimento` (con política, condición C2 o C3) y `control` (sin política, C1). La línea base se mide
  en el mismo clúster, nodo y momento que la condición con política, de modo que la sobrecarga
  (Cx − C1) no se confunde con diferencias entre clústeres. Se comprobó en el piloto que en `control`
  solo se invocan los webhooks propios de EKS (`iam-for-pods.amazonaws.com`, `mpod`/`vpod.vpc.k8s.aws`).
- **`desviación`** **Latencia por petición medida en el cliente** en lugar del histograma
  `apiserver_admission_webhook_admission_duration_seconds` previsto en la definición operacional de la
  Fase 2. El histograma agrega en cubetas fijas (0,005 / 0,025 / 0,1 / 0,5 / 1 / 2,5 s…) y no permite
  obtener percentiles por petición con la resolución necesaria alrededor del umbral de 500 ms. El
  cliente (`experiments/medicion/cliente.py`) corre como Job dentro del clúster, mide con
  `time.perf_counter_ns` sobre una conexión HTTPS persistente (excluye el establecimiento de TLS) y,
  por repetición, lee el histograma antes y después para registrar la cubeta en que cayó cada webhook
  invocado (verificación cruzada). La medida incluye toda la admisión, no solo el webhook del
  verificador; por eso la sobrecarga se calcula restando la línea base C1 del mismo clúster.
- **`decisión`** Aleatorización conjunta, por clúster, del orden de condiciones y escenarios
  (`random.Random(semilla)`); calentamiento de 20 A0 por condición, excluido del análisis; reinicio del
  controlador antes de cada clúster (estado de proceso del cliente TUF, H9); orden de los clústeres
  contrabalanceado según la paridad de la semilla.
- **`decisión`** Plan por clúster y corrida: A0 = 300 y A1 = A2 = A3 = 60 por condición (A3 alterna las
  variantes `a3`, constructor no autorizado, y `a3m`, material adulterado, 30 y 30), más 20 de
  calentamiento por condición: 1000 peticiones por clúster.
- **`decisión`** El análisis (`experiments/analisis/analizar.py`) corre en un contenedor
  `python:3.13-slim` fijado por digest con dependencias fijadas (`requirements.txt`); el host no tiene
  `ensurepip`.

### Incidencias

- **`incidencia` I27 — Rekor responde 502 tras arrancar la instancia.** Estado transitorio mientras
  Trillian y MySQL terminan de iniciar. Tras unos minutos `treeSize` = 8 y la clave pública coincide
  con la persistida. Ningún cambio necesario; antes de cada sesión se verifica `GET /api/v1/log`.

### Hallazgos

- **`hallazgo` H21 — El ayudante de credenciales de ECR de Kyverno no puede guardar su caché.** Con
  `credentials.providers: ["amazon"]`, el ayudante intenta escribir el token en `/.ecr`; el contenedor
  tiene sistema de archivos raíz de solo lectura y el chart no monta ese directorio, así que registra
  `Could not save cache` y solicita un token nuevo en cada operación contra el registro (7–10 por
  admisión). Se monta un `emptyDir` en `/.ecr` (`infra/politicas/c2-values.yaml`). Es un defecto de
  despliegue, no del diseño de verificación: la caché de resultados (`imageVerifyCacheEnabled`) sigue
  desactivada. Mediana A0 en C2 en el piloto: 1433 ms (piloto-1) → 1232 ms (piloto-2).
- **`hallazgo` H22 — Kyverno reinicializa el cliente TUF en cada verificación.** En Kyverno 1.19.1,
  `checkOptions` (`pkg/image/verifiers/ivpol/cosign/opts.go`) llama a `initTUFAndFetch` por cada
  verificación: `tuf.Initialize`, un cliente nuevo de sigstore-go (actualización en línea de
  root/timestamp/snapshot/targets), descarga de `trusted_root.json` e intento de los objetivos
  individuales, todo bajo un mutex global del proceso. Una admisión A0 verifica firma y atestación por
  separado, es decir, dos inicializaciones. Policy-Controller, en cambio, carga el material de
  confianza al arrancar (`--tuf-mirror`/`--tuf-root`). El histograma lo confirma: el webhook validante
  de Kyverno cae en la cubeta ≤ 2,5 s para A0 y ≤ 0,5 s para A1 (rechazo antes de la atestación); el de
  Policy-Controller en ≤ 0,5 s y ≤ 0,1 s. No es configurable desde `ImageValidatingPolicy`; se reporta
  como diferencia de diseño (RQ3) y no se corrige.
- **`hallazgo` H23 — Matriz del piloto según lo esperado.** En piloto-1 y piloto-2 (A0 = 10, ataques = 5
  por condición): C1 admite todo; C2 y C3 rechazan A1, A2 y A3 y admiten A0; 0 exclusiones; A0 mutado
  al resumen en 10/10. Medianas A0 (piloto-2): C1@c2 12,6 ms, C2 1231,6 ms, C1@c3 19,4 ms, C3 327,5 ms.
- **`hallazgo` H24 — Las líneas base C1 de ambos clústeres difieren.** En piloto-2, C1@c2 vs C1@c3:
  Mann-Whitney p = 0,009, δ de Cliff = −0,70. Ambos clústeres son idénticos en configuración; la
  diferencia es ruido de plano de control administrado. Justifica medir la sobrecarga contra el C1 del
  mismo clúster y no comparar latencias absolutas entre clústeres.

---

## 2026-10-20 — Corrida confirmatoria `corrida-1` (semilla 4; orden c2 → c3)

2000 peticiones (1000 por clúster), 80 de calentamiento, **0 exclusiones**. Datos en
`experiments/datos/corrida-1/`, análisis en `experiments/resultados/corrida-1/` (`informe.md`,
`resumen.json`, `latencia-ecdf.png`). Duración: ≈ 13 min el clúster C2 y ≈ 6 min el C3.

- **RQ1.** C2 y C3 rechazan 60/60 en A1, A2 y A3: tasa 1,000, IC95 % Wilson [0,940; 1,000], cota inferior
  unilateral 0,957 > 0,95, binomial exacta p = 0,046 < 0,05. Falsos positivos 0/300 en ambos (cota
  superior 95 % 0,0089 < 0,01). C1 admite 480/480 en cada clúster (VE3). A0 mutado al resumen 300/300.
- **RQ2 (A0, ms).** C2: p50 1187,6, **p95 1285,2** [1271,1; 1307,4], p99 1359,2. C3: p50 317,0,
  **p95 415,4** [402,0; 451,6], p99 570,1. Sobrecosto Δp95 frente al C1 del mismo clúster: C2 1253,5,
  C3 361,4. C3 cumple RNF1 (p95 < 500 ms); C2 no (H22). Histograma: 0/300 admisiones de C2 y 299/300 de C3
  con el webhook validante en la cubeta ≤ 0,5 s, coherente con la medida del cliente.
- **RQ3.** Latencia A0 C2 vs C3: Mann-Whitney p = 1,1·10⁻⁹⁹, δ de Cliff = 1,000 (separación total).
  Detección A1/A2/A3: Fisher p = 1 (sin diferencia). Línea base C1@c2 vs C1@c3: p = 0,23, δ = 0,06 (sin
  diferencia, a diferencia del piloto, H24).
- **Motivos de rechazo.** Kyverno devuelve el mensaje CEL de la política (A1 y A2 indistinguibles: «la
  imagen no está firmada por la identidad autorizada»; A3: «falta la atestación…»). Policy-Controller
  devuelve el error de verificación detallado por autoridad.

### Incidencias

- **`incidencia` I28 — Falso positivo del control «verificador invocado en C1».** El análisis contaba
  cualquier webhook con «kyverno» en el nombre y marcó 7 repeticiones de C1@c2; todas eran
  `monitor-webhooks.kyverno.svc`, que Kyverno dispara con su propio latido y que cayó entre dos lecturas
  del histograma (latencias de ≈ 11 ms, imagen sin mutar). El control se restringe a los webhooks de
  verificación (`ivpol.*`, `policy.sigstore.dev`): 0 invocaciones.

---

## 2026-10-20 — Réplica `corrida-2` (semilla 5; orden invertido c3 → c2)

Réplica con el orden de clústeres invertido para contrabalancear el orden (protocolo §4.6). Se reporta
aparte; el análisis confirmatorio es `corrida-1`. 2000 peticiones, 0 exclusiones, 0 invocaciones del
verificador en C1.

| Medida | corrida-1 (c2 → c3) | corrida-2 (c3 → c2) |
|---|---|---|
| Detección A1/A2/A3, C2 y C3 | 60/60 cada una | 60/60 cada una |
| Falsos positivos A0, C2 y C3 | 0/300 | 0/300 |
| C2 p50 / p95 / p99 (ms) | 1187,6 / 1285,2 / 1359,2 | 1193,4 / 1279,6 / 1353,3 |
| C3 p50 / p95 / p99 (ms) | 317,0 / 415,4 / 570,1 | 311,4 / 386,0 / 454,8 |
| Δp95 frente a C1 (C2 / C3) | 1253,5 / 361,4 | 1248,0 / 352,6 |
| C2 vs C3 (A0): δ de Cliff | 1,000 | 1,000 |
| C1@c2 vs C1@c3: p, δ | 0,23; 0,06 | 9,8·10⁻⁶; −0,21 |

- **`hallazgo` H25 — Sin efecto apreciable del orden.** Los IC95 % de p50 y p95 de cada condición se
  solapan entre corridas; las conclusiones de RQ1–RQ3 no cambian. La diferencia entre líneas base C1 de
  los clústeres reaparece en esta corrida (≈ 1 ms en la mediana, como en el piloto, H24): confirma que la
  sobrecarga debe calcularse contra el C1 del mismo clúster.
