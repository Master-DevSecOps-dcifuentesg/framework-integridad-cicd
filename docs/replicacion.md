# Guía de replicación

Tres niveles de replicación, de menor a mayor costo. Los dos primeros no requieren cuenta de nube.
Las referencias `I<n>` y `H<n>` remiten a las bitácoras de [Fase 3](fase-3/bitacora.md) y
[Fase 4](fase-4/bitacora.md).

## 1. Reanálisis de los datos publicados (minutos, solo Docker)

Reproduce todas las cifras, tablas y figuras del capítulo 4 del documento a partir del conjunto de datos.
El análisis corre en un contenedor `python:3.13-slim` fijado por resumen, con bibliotecas fijadas
(`experiments/analisis/requirements.txt`).

```bash
./experiments/analisis/ejecutar.sh corrida-1     # análisis confirmatorio → experiments/resultados/corrida-1/
./experiments/analisis/ejecutar.sh corrida-2     # réplica con el orden de clústeres invertido
./experiments/analisis/capitulo4.sh              # figuras 4-1 a 4-4 y estadísticas complementarias
```

| Archivo | Contenido |
|---|---|
| `experiments/datos/<corrida>/<clúster>.jsonl` | Un registro de metadatos (versiones, semilla, plan) y uno por repetición |
| `experiments/resultados/<corrida>/informe.md` | Tablas de RQ1, RQ2 y RQ3 |
| `experiments/resultados/<corrida>/resumen.json` | Los mismos resultados, legibles por máquina |
| `experiments/resultados/capitulo-4/` | Figuras del capítulo 4 y `capitulo4.json` |

Campos de cada repetición: `run_id`, `cluster`, `timestamp`, `condicion`, `namespace`, `escenario`,
`variante`, `repeticion`, `orden`, `warmup`, `imagen_solicitada`, `http_status`, `latencia_ms`, `webhooks`
(cubeta del histograma del API server por webhook invocado), `admitido`, `motivo_rechazo`,
`imagen_admitida`, `excluida`, `motivo_exclusion`.

## 2. Laboratorio local (horas, una estación de trabajo)

Reproduce la implementación y la validación funcional (capítulo 3) sobre tres clústeres kind. Requiere
Docker, kind 0.33, kubectl, Helm 3, cosign 3.1.3 y ~3,3 GiB de memoria libre; elevar los límites de
*inotify* del sistema antes de crear el tercer clúster (I18). Versiones exactas: bitácora de Fase 3.

Orden de los pasos (cada script documenta su uso en la cabecera):

1. **Registro y clústeres.** `scripts/lab-registro-tls.sh` (CA del laboratorio y certificado de zot);
   clústeres desde `lab/kind/*.yaml`; `scripts/lab-nodo-confianza.sh <nodo>` en cada nodo.
2. **Instancia de Sigstore, con llaves persistentes (D8).** Antes del chart: `lab-trillian-credenciales.sh`,
   `lab-rekor-llave.sh`, `lab-namespaces-helm.sh` (I14, I15, I19). Después, chart `sigstore/scaffold`
   0.6.115 con `lab/sigstore/values.yaml`, `lab-exponer-sigstore.sh` (tras cada `helm upgrade`, I6),
   `lab-tuf-secretos.sh` y `kubectl apply -f lab/sigstore/tuf.yaml`.
3. **Pipeline emulado.** Identidades de `lab/pipeline/identidades.yaml`;
   `scripts/lab-firmar.sh <constructor|intruso> <imagen@sha256:…>`.
4. **Controladores y políticas.** `lab-kyverno.sh` y `lab-politica-kyverno.sh` (C2);
   `lab-policy-controller.sh` y `lab-politica-pc.sh` (C3, incluye la etiqueta de inclusión).
5. **Escenario A3.** `scripts/lab-adulterar-atestacion.py` modifica la carga útil del sobre DSSE sin volver
   a firmarla (variantes de constructor y de material).

## 3. Experimento completo en AWS (un día; costo de nube)

Reproduce el experimento del capítulo 4. Requiere una cuenta de AWS, un dominio propio para los endpoints
TLS de Sigstore y un repositorio de GitHub con Actions. Costos y ciclo de vida: [`infra/README.md`](../infra/README.md).

1. `infra/base`: `terraform apply` (VPC, ECR, zona DNS, EC2 de Sigstore). Delegar el dominio a la zona.
2. Sigstore en la EC2: `scripts/aws-sigstore-tunel.sh` (en otra terminal), `aws-sigstore-kubeconfig.sh`,
   instalación con `infra/sigstore/` (mismos pasos de persistencia que el laboratorio) y
   `aws-sigstore-caddy.sh --iniciar` cuando el DNS ya resuelva (I24).
3. Publicación: `scripts/aws-llave-publicacion.sh` (la llave va directo a los secretos de GitHub). Con
   federación OIDC disponible, preferirla y activar `crear_oidc_github` en `infra/base`.
4. Pipeline: workflows `construir.yml`, `firma-procedencia.yml` (identidad autorizada) y
   `escenario-a2-intruso.yml` (A2).
5. Sesión: `infra/sesion`: `terraform apply`; `scripts/aws-controladores.sh`; `scripts/aws-politicas.sh`;
   `scripts/aws-escenarios.sh` (`sustituta`, `a3`, `etiquetar`, `matriz` para la validación funcional).
6. Experimento: `scripts/aws-experimento.sh <corrida> <semilla> piloto` y luego sin `piloto`. Las corridas
   del documento usaron las semillas 4 (`corrida-1`, c2 primero) y 5 (`corrida-2`, c3 primero).
7. Análisis: nivel 1 de esta guía.
8. Cierre: `terraform destroy` en `infra/sesion`, detener la EC2 y borrar la llave de publicación
   (`scripts/aws-llave-publicacion.sh --borrar`).

Puntos que, según las bitácoras, más fácilmente invalidan una replicación: un registro sin API de
*referrers* o sin TLS (falsos positivos silenciosos, H10); llaves efímeras en Sigstore (H11); olvidar
reiniciar los controladores tras cambiar la confianza (H9); la caché de verificación de Kyverno activa
(subestima la latencia, H5); y el proveedor de credenciales de ECR sin directorio escribible en Kyverno (H21).
