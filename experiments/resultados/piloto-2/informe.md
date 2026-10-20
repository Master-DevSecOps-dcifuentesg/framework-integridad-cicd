# Resultados — corridas piloto-2

Repeticiones: 112 (calentamiento 12, excluidas 0, analizadas 100).

## RQ1 — detección

| Grupo | Escenario | n | Detectados | Tasa | IC95 % Wilson | Cota inf. 95 % | p (H1: p>0,95) |
|---|---|---:|---:|---:|---|---:|---:|
| C2 | A1 | 5 | 5 | 1.000 | [0.566, 1.000] | 0.6489 | 0.7738 |
| C2 | A2 | 5 | 5 | 1.000 | [0.566, 1.000] | 0.6489 | 0.7738 |
| C2 | A3 | 5 | 5 | 1.000 | [0.566, 1.000] | 0.6489 | 0.7738 |
| C3 | A1 | 5 | 5 | 1.000 | [0.566, 1.000] | 0.6489 | 0.7738 |
| C3 | A2 | 5 | 5 | 1.000 | [0.566, 1.000] | 0.6489 | 0.7738 |
| C3 | A3 | 5 | 5 | 1.000 | [0.566, 1.000] | 0.6489 | 0.7738 |

## Falsos positivos (A0)

| Grupo | n | FP | Tasa | Cota sup. 95 % | p (H1: p<0,01) |
|---|---:|---:|---:|---:|---:|
| C2 | 10 | 0 | 0.0000 | 0.2130 | 0.9044 |
| C3 | 10 | 0 | 0.0000 | 0.2130 | 0.9044 |

## VE3 — condición sin verificación

| Grupo | Escenario | n | Admitidos |
|---|---|---:|---:|
| C1@c2 | A0 | 10 | 10 |
| C1@c2 | A1 | 5 | 5 |
| C1@c2 | A2 | 5 | 5 |
| C1@c2 | A3 | 5 | 5 |
| C1@c3 | A0 | 10 | 10 |
| C1@c3 | A1 | 5 | 5 |
| C1@c3 | A2 | 5 | 5 |
| C1@c3 | A3 | 5 | 5 |

Invocaciones del verificador en C1: 0 (debe ser 0).

## RQ2 — latencia de admisión (A0, ms)

| Grupo | n | Media | p50 [IC95] | p95 [IC95] | p99 [IC95] |
|---|---:|---:|---|---|---|
| C1@c2 | 10 | 14.1 | 12.6 [11.7, 17.6] | 19.0 [13.8, 19.2] | 19.2 [13.8, 19.2] |
| C1@c3 | 10 | 21.4 | 19.4 [16.4, 24.8] | 35.0 [21.8, 41.0] | 39.8 [21.8, 41.0] |
| C2 | 10 | 1244.7 | 1231.6 [1200.2, 1277.3] | 1341.3 [1244.8, 1368.4] | 1363.0 [1244.8, 1368.4] |
| C3 | 10 | 334.9 | 327.5 [304.8, 344.0] | 403.8 [333.2, 444.0] | 435.9 [341.6, 444.0] |

Sobrecosto frente a la línea base del mismo clúster (ms):

| Condición | Δp50 [IC95] | Δp95 [IC95] | Δp99 [IC95] |
|---|---|---|---|
| C2 | 1219.0 [1188.5, 1265.6] | 1322.3 [1226.3, 1351.8] | 1343.8 [1227.0, 1350.8] |
| C3 | 308.1 [284.7, 324.6] | 368.8 [297.6, 420.4] | 396.1 [301.1, 420.4] |

Histograma del API server (verificación cruzada): C2: 0.0 de 10 admisiones en la cubeta ≤ 0,5 s; C3: 1.0 de 10 admisiones en la cubeta ≤ 0,5 s

## RQ3 — comparación (α Bonferroni = 0.0125)

- **latencia A0, C2 vs C3** (Mann-Whitney U): p = 0.0001827, significativo: True, δ de Cliff = 1.000 [1.000, 1.000]
- **detección A1, C2 vs C3** (Fisher exacta): p = 1, significativo: False, tabla [[5, 0], [5, 0]]
- **detección A2, C2 vs C3** (Fisher exacta): p = 1, significativo: False, tabla [[5, 0], [5, 0]]
- **detección A3, C2 vs C3** (Fisher exacta): p = 1, significativo: False, tabla [[5, 0], [5, 0]]

Control de validez — línea base C1, clúster C2 vs clúster C3: p = 0.009108, δ de Cliff = -0.700 [-0.960, -0.320]
