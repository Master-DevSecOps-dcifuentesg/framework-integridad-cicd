# Resultados — corridas corrida-1

Repeticiones: 2000 (calentamiento 80, excluidas 0, analizadas 1920).

## RQ1 — detección

| Grupo | Escenario | n | Detectados | Tasa | IC95 % Wilson | Cota inf. 95 % | p (H1: p>0,95) |
|---|---|---:|---:|---:|---|---:|---:|
| C2 | A1 | 60 | 60 | 1.000 | [0.940, 1.000] | 0.9569 | 0.04607 |
| C2 | A2 | 60 | 60 | 1.000 | [0.940, 1.000] | 0.9569 | 0.04607 |
| C2 | A3 | 60 | 60 | 1.000 | [0.940, 1.000] | 0.9569 | 0.04607 |
| C3 | A1 | 60 | 60 | 1.000 | [0.940, 1.000] | 0.9569 | 0.04607 |
| C3 | A2 | 60 | 60 | 1.000 | [0.940, 1.000] | 0.9569 | 0.04607 |
| C3 | A3 | 60 | 60 | 1.000 | [0.940, 1.000] | 0.9569 | 0.04607 |

## Falsos positivos (A0)

| Grupo | n | FP | Tasa | Cota sup. 95 % | p (H1: p<0,01) |
|---|---:|---:|---:|---:|---:|
| C2 | 300 | 0 | 0.0000 | 0.0089 | 0.04904 |
| C3 | 300 | 0 | 0.0000 | 0.0089 | 0.04904 |

## VE3 — condición sin verificación

| Grupo | Escenario | n | Admitidos |
|---|---|---:|---:|
| C1@c2 | A0 | 300 | 300 |
| C1@c2 | A1 | 60 | 60 |
| C1@c2 | A2 | 60 | 60 |
| C1@c2 | A3 | 60 | 60 |
| C1@c3 | A0 | 300 | 300 |
| C1@c3 | A1 | 60 | 60 |
| C1@c3 | A2 | 60 | 60 |
| C1@c3 | A3 | 60 | 60 |

Invocaciones del verificador en C1: 0 (debe ser 0).

## RQ2 — latencia de admisión (A0, ms)

| Grupo | n | Media | p50 [IC95] | p95 [IC95] | p99 [IC95] |
|---|---:|---:|---|---|---|
| C1@c2 | 300 | 15.4 | 12.5 [12.1, 12.9] | 31.7 [24.4, 40.0] | 44.6 [40.1, 47.7] |
| C1@c3 | 300 | 20.4 | 12.3 [11.7, 13.7] | 54.1 [46.9, 57.7] | 102.0 [62.9, 112.9] |
| C2 | 300 | 1195.8 | 1187.6 [1181.0, 1195.7] | 1285.2 [1271.1, 1307.4] | 1359.2 [1311.7, 1385.8] |
| C3 | 300 | 333.7 | 317.0 [312.2, 320.3] | 415.4 [402.0, 451.6] | 570.1 [453.3, 721.7] |

Sobrecosto frente a la línea base del mismo clúster (ms):

| Condición | Δp50 [IC95] | Δp95 [IC95] | Δp99 [IC95] |
|---|---|---|---|
| C2 | 1175.2 [1168.4, 1183.4] | 1253.5 [1235.9, 1280.6] | 1314.6 [1265.3, 1342.9] |
| C3 | 304.7 [299.8, 308.2] | 361.4 [348.1, 397.7] | 468.2 [347.8, 655.5] |

Histograma del API server (verificación cruzada): C2: 0.0 de 300 admisiones en la cubeta ≤ 0,5 s; C3: 0.9966666666666667 de 300 admisiones en la cubeta ≤ 0,5 s

## RQ3 — comparación (α Bonferroni = 0.0125)

- **latencia A0, C2 vs C3** (Mann-Whitney U): p = 1.055e-99, significativo: True, δ de Cliff = 1.000 [1.000, 1.000]
- **detección A1, C2 vs C3** (Fisher exacta): p = 1, significativo: False, tabla [[60, 0], [60, 0]]
- **detección A2, C2 vs C3** (Fisher exacta): p = 1, significativo: False, tabla [[60, 0], [60, 0]]
- **detección A3, C2 vs C3** (Fisher exacta): p = 1, significativo: False, tabla [[60, 0], [60, 0]]

Control de validez — línea base C1, clúster C2 vs clúster C3: p = 0.2253, δ de Cliff = 0.057 [-0.043, 0.154]
