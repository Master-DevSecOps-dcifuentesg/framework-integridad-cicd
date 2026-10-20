# Resultados — corridas corrida-2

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
| C1@c2 | 300 | 15.7 | 12.6 [12.3, 13.1] | 31.6 [28.3, 37.5] | 49.5 [37.6, 57.9] |
| C1@c3 | 300 | 17.2 | 13.9 [13.4, 14.8] | 33.4 [29.4, 40.9] | 53.4 [41.9, 58.0] |
| C2 | 300 | 1201.4 | 1193.4 [1186.9, 1204.3] | 1279.6 [1271.6, 1301.4] | 1353.3 [1301.4, 1365.6] |
| C3 | 300 | 321.2 | 311.4 [308.3, 314.5] | 386.0 [372.3, 422.1] | 454.8 [427.2, 568.7] |

Sobrecosto frente a la línea base del mismo clúster (ms):

| Condición | Δp50 [IC95] | Δp95 [IC95] | Δp99 [IC95] |
|---|---|---|---|
| C2 | 1180.8 [1174.3, 1191.7] | 1248.0 [1236.7, 1270.4] | 1303.8 [1247.6, 1325.2] |
| C3 | 297.5 [294.3, 300.6] | 352.6 [336.6, 389.2] | 401.4 [373.1, 523.8] |

Histograma del API server (verificación cruzada): C2: 0.0 de 300 admisiones en la cubeta ≤ 0,5 s; C3: 0.9966666666666667 de 300 admisiones en la cubeta ≤ 0,5 s

## RQ3 — comparación (α Bonferroni = 0.0125)

- **latencia A0, C2 vs C3** (Mann-Whitney U): p = 1.055e-99, significativo: True, δ de Cliff = 1.000 [1.000, 1.000]
- **detección A1, C2 vs C3** (Fisher exacta): p = 1, significativo: False, tabla [[60, 0], [60, 0]]
- **detección A2, C2 vs C3** (Fisher exacta): p = 1, significativo: False, tabla [[60, 0], [60, 0]]
- **detección A3, C2 vs C3** (Fisher exacta): p = 1, significativo: False, tabla [[60, 0], [60, 0]]

Control de validez — línea base C1, clúster C2 vs clúster C3: p = 9.796e-06, δ de Cliff = -0.209 [-0.295, -0.121]
