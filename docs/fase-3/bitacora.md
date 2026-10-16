# Bitácora de implementación — Fase 3 (OE3)

Registro cronológico de decisiones, incidencias y hallazgos durante la implementación.
Es el insumo de las secciones 3.6 (validación funcional) y 3.7 (complejidad operativa) del documento,
y de la sección 5.2 (amenazas a la validez).

Cada entrada indica el **tipo**: `decisión`, `incidencia` (error encontrado y su resolución),
`hallazgo` (comportamiento relevante para la evaluación) o `desviación` (diferencia respecto de la
especificación de la Fase 2).

---

## 2026-09-23 — Laboratorio local

### Versiones fijadas

| Componente | Versión | Verificación de integridad |
|---|---|---|
| kind | v0.33.0 | SHA-256 oficial |
| Imagen de nodo kind | `kindest/node:v1.36.4` | fijada por digest |
| kubectl | v1.37.1 | SHA-256 oficial |
| Helm | v3.22.0 (charts de Sigstore y Kyverno); v4.3.0 instalado pero no usado | SHA-256 oficial |
| cosign | v3.1.3 (CLI y contenedor, este fijado por digest) | SHA-256 oficial |
| Terraform | 1.16.4 | SHA-256 oficial |
| aws-cli | 2.37.1 | sin verificación (AWS publica firma GPG, no SHA-256) |
| Chart `sigstore/scaffold` | 0.6.115 (Fulcio 1.8.8, Rekor, CT-Log, Trillian, TUF) | — |
| Chart `kyverno/kyverno` | 3.9.1 (Kyverno v1.19.1) | — |
| Chart `sigstore/policy-controller` | 0.10.8 (Policy-Controller v0.13.1, fijado por digest en el chart) | — |
| Imagen del servidor TUF | `ghcr.io/sigstore/scaffolding/server`, fijada por digest | — |
| Registro OCI local | zot v2.1.21 (fijado por digest), sobre TLS con CA del laboratorio | — |
| Imagen base de la aplicación | `busybox:1.37-musl` | fijada por digest |

### Decisiones

- **`decisión`** Desarrollo y validación primero en kind y después en EKS (aprobado con el autor).
  Cero costo de iteración; EKS se provisiona solo para la validación final de F3 y los experimentos de F4.
- **`decisión`** Endpoints públicos con TLS para la etapa EKS, en lugar de un runner autoalojado,
  para preservar el argumento de SLSA L3 (constructor aislado de GitHub).
- **`decisión`** Chart `sigstore/scaffold` de `sigstore/helm-charts` en lugar de los scripts de
  `sigstore/scaffolding`: no requiere Knative y consume ~1,3 GiB de memoria en total.
- **`decisión`** Registro OCI local `kind-registry:5000` en la red Docker de kind, con el mismo nombre
  desde todos los clústeres. Inicialmente `registry:3` por HTTP; reemplazado por **zot sobre TLS** con una
  CA del laboratorio (ver I9 e I10): implementa la API de *referrers* de OCI 1.1 y se sirve por HTTPS,
  como ECR en la etapa EKS, de modo que el laboratorio no depende del modo de registro inseguro.
- **`decisión`** Condición C2 con **`ImageValidatingPolicy`** en lugar de `ClusterPolicy` (aprobado con el
  autor, ver H7): API vigente y material de confianza declarado en la política, simétrico con C3.
- **`decisión`** Pipeline emulado: en kind no hay tokens OIDC de GitHub Actions, así que la identidad
  del constructor se emula con service accounts del clúster de Sigstore (`pipeline/constructor`
  autorizada, `pipeline/intruso` para A2). Conserva la estructura del escenario A2 del diseño:
  mismo emisor, distinto sujeto.
- **`decisión`** TUF alimentado directamente con el material de confianza ya verificado
  (`scripts/lab-tuf-secretos.sh`) en lugar del Job de copia del chart, que espera a la TSA deshabilitada.

### Incidencias

| # | Síntoma | Causa | Resolución |
|---|---|---|---|
| I1 | — | El CI oficial de `sigstore/helm-charts` fija Helm v3 "por incompatibilidad con v4" | Se usa Helm v3.22.0 para todos los charts |
| I2 | — | El chart `scaffold` está excluido de las pruebas de instalación de su propio CI (solo *lint*) | Se valida manualmente cada componente tras la instalación |
| I3 | Riesgo de OOM de MySQL 5.7 en nodos kind recientes | Documentado en el CI de `sigstore/helm-charts` | Se adopta su configuración con MySQL 8.4 |
| I4 | Fulcio rechazaría los tokens del clúster | kind emite tokens con emisor `https://kubernetes.default.svc.cluster.local`; el valor por defecto del chart es `https://kubernetes.default.svc` y su comodín `kubernetes.*.svc` no lo cubre | Se declara el emisor real en `lab/sigstore/values.yaml` |
| I5 | `Fulcio returned 400: There was an error processing the identity token` | El API server anuncia las JWKS en `https://<IP del nodo>:6443`; Fulcio exige que estén en el mismo host que el emisor | `--service-account-jwks-uri` en la configuración de kind (`lab/kind/sigstore.yaml`) |
| I6 | Cada `helm upgrade` del chart `scaffold` restablece los Services a ClusterIP | Comportamiento del chart | `scripts/lab-exponer-sigstore.sh`, a reejecutar tras cada upgrade |
| I7 | Kyverno en CrashLoopBackOff: `Failed to base64 decode TUF root` | `tufRootRaw` exige la raíz en base64; su ayuda dice "the raw body of alternate TUF root.json" | Se codifica en base64 |
| I8 | Kyverno rechaza la política: `Either Rekor URL or roots are required` | El validador de `ClusterPolicy` exige esos campos aun en modo `SigstoreBundle`, donde el motor los ignora | Se abandona `ClusterPolicy` por `ImageValidatingPolicy` |
| I9 | A0 rechazado (falso positivo): `no signatures found` | `registry:3` no implementa la API de *referrers* de OCI 1.1 (404). cosign usa en silencio el esquema de etiquetas de respaldo (`sha256-<digest>`); la detección de *bundles* de Kyverno no los encuentra | Registro reemplazado por zot, que implementa la API |
| I10 | A0 sigue rechazado con zot por HTTP | La detección de *bundles* de Kyverno (`GetBundles`) descarta su error en silencio y cae al formato heredado; con el registro servido por HTTP la detección falla | Registro servido por TLS con CA del laboratorio; se elimina el modo inseguro de Kyverno y del pipeline |
| I11 | `helm upgrade` falla: secreto de release mayor de 1 MiB | `global.caCertificates.data` con el almacén completo de CA del sistema se replica en los valores renderizados | Se inyecta solo la CA del laboratorio |
| I12 | `failed to initialize TUF client (mirror=https://tuf-repo-cdn.sigstore.dev)` aun con `trustedRoot` inline | Con autoridades keyless, el verificador de `ImageValidatingPolicy` inicializa siempre un cliente TUF (H8) | Se declara `tuf.mirror` y `tuf.root` de la instancia autogestionada en la política |
| I13 | Con `tuf.mirror` propio, Kyverno sigue pidiendo `13.root.json` a la CDN pública | El cliente TUF retiene estado de proceso: la primera verificación, hecha con la configuración anterior, lo ancló a la raíz pública embebida | Reinicio del controlador (H9) |
| I14 | Tras reiniciar la máquina, Trillian en CrashLoopBackOff: `Access denied for user 'mysql'` | El chart de Trillian conserva la contraseña entre *upgrades* con un `lookup` en el namespace del release (`default`), pero `scaffold` crea el secreto en `trillian-system`: cada `helm upgrade` generó una contraseña nueva, que los pods solo leyeron al reiniciarse | Contraseñas de MySQL restablecidas con un pod temporal (`--skip-grant-tables`) sin perder datos; credenciales fijadas en un secreto no gestionado por Helm (`scripts/lab-trillian-credenciales.sh`) |
| I15 | Tras el reinicio, todas las firmas dejan de verificar | Rekor firmaba con `--rekor_server.signer=memory` (llave nueva en cada arranque) y el TUF del chart corre en modo `init-and-serve` sobre un directorio temporal (raíz nueva en cada arranque) | Llave de Rekor persistente en un secreto (`scripts/lab-rekor-llave.sh`); TUF propio sobre PVC en modo `init-no-overwrite` + `serve` (`lab/sigstore/tuf.yaml`). Persistencia verificada reiniciando ambos a la fuerza. Imágenes vueltas a firmar |
| I16 | Python 3.14 rechaza la CA del laboratorio: `CA cert does not include key usage extension` | La CA se generó sin `keyUsage`; Go y curl la aceptaban, pero los verificadores X.509 estrictos no | CA regenerada con `basicConstraints`, `keyUsage` y SKI/AKI; redistribuida a registro, nodos, Kyverno, Policy-Controller y pipeline |
| I17 | C3 rechaza A0: `failed to verify log inclusion: not enough verified log entries from transparency log: 0 < 1` | **Defecto de Policy-Controller** (v0.13.1 y v0.15.1, también en la rama principal): al reconciliar un `TrustRoot` —con `sigstoreKeys`, TUF remoto o *mirror* local— guarda el `LogId` de Rekor y CT-Log como `[]byte(hex)`, los 64 bytes ASCII del hash en hexadecimal, en lugar de los 32 bytes crudos. Con `signatureFormat: bundle` y `trustRootRef`, la verificación construye el material con `NewTrustedRootFromProtobuf` sobre esos `LogId`, que nunca coinciden con el de los *bundles*. Verificado comparando el `logId` del *bundle* (`J/BWVnQ2…`) con el del ConfigMap `config-sigstore-keys` (`27f05656…` en ASCII) | Autoridad keyless **sin** `trustRootRef` y TUF global del webhook (`--tuf-mirror`, `--tuf-root`) apuntando al repositorio de la instancia: en esa ruta lee `trusted_root.json` directamente. Candidato a reporte al proyecto |
| I18 | `kind create cluster` falla en `kubeadm init` al crear el tercer clúster: `too many open files` | Límite de *inotify* del host (`max_user_instances=128`); problema conocido de kind con varios clústeres | `fs.inotify.max_user_instances=512`, `max_user_watches=524288` (persistido en `/etc/sysctl.d/99-kind.conf`) |
| I19 | Instalación nueva del chart `scaffold` falla: `Namespace "rekor-system" exists and cannot be imported into the current release` | Los scripts de secretos persistentes (I14, I15) crean los namespaces antes de instalar el chart, y Helm no adopta recursos sin sus metadatos | `scripts/lab-namespaces-helm.sh` marca los namespaces como adoptables; ocurrió por primera vez en la instalación en AWS, la primera desde cero |
| I20 | `iam:CreateOpenIDConnectProvider` denegado | La cuenta pertenece a una organización de AWS cuya política de control de servicios (SCP) lo prohíbe con denegación explícita; afecta al OIDC entre GitHub y AWS y a IRSA en EKS | Publicación en ECR con la llave de un usuario IAM de alcance mínimo, guardada como secreto de GitHub (`scripts/aws-llave-publicacion.sh`); IRSA deshabilitado |
| I21 | `RunInstances`: `The specified instance type is not eligible for Free Tier` | La cuenta está en el plan gratuito de AWS (USD 100 de crédito), que solo admite tipos elegibles | Sigstore en `c7i-flex.large` (4 GiB) en lugar de `t3.medium`; nodos EKS en `t3.small` (elegible) |
| I22 | Creación del grupo de seguridad rechazada | Error propio: la descripción contenía un apóstrofo, fuera del juego de caracteres admitido | Descripción en ASCII |
| I23 | Los registros creados en el panel del registrador no resolvían | El dominio estaba delegado en servidores de Route 53 sin zona alojada (SERVFAIL): **delegación colgante**, vulnerable a toma de control del dominio | Zona alojada en Route 53 de la cuenta, gestionada con Terraform, con registro CAA limitado a Let's Encrypt; NS actualizados en el registrador |
| I24 | Primer run del workflow: el job `firmar` falla en `cosign initialize` con `connection refused` en 443 | Caddy seguía detenido a la espera del DNS, y la delegación ya había propagado hacia los resolvers de GitHub antes que hacia los consultados localmente (caché negativa) | Caddy iniciado; certificados de Let's Encrypt emitidos para los cuatro nombres; job relanzado con éxito |
| I25 | Pod de prueba sin programar: `0/1 nodes are available: 1 Too many pods` | Un nodo `t3.small` admite 11 pods con la red de VPC (límite de interfaces); la matriz dejaba todos sus pods creados | El script de la matriz elimina cada pod tras registrar el resultado; el protocolo de F4 ya lo prevé |
| I26 | La herramienta de A3 falla al leer de ECR: `HTTP 400` | ECR redirige la descarga de blobs a una URL prefirmada de S3, que rechaza la petición si conserva la cabecera `Authorization` | La redirección se sigue sin credenciales |

### Hallazgos

- **`hallazgo` H1 — cosign v3 cambió el modelo de firma.** Ya no expone `--fulcio-url`, `--rekor-url`
  ni el formato heredado. Siempre produce *Sigstore bundles* adjuntos como *referrers* OCI, configurados
  con un `signing_config.json` y verificados con un `trusted_root.json`. La especificación de la Fase 2
  asumía los artefactos `.sig` y `.att` del formato anterior.
- **`hallazgo` H2 — el bundle no depende del nombre del registro.** Una imagen firmada como
  `kind-registry:5000/…` se verificó como `localhost:5001/…`: la evidencia se ata al digest.
- **`hallazgo` H3 — soporte de bundles en los controladores.** Kyverno lo soporta con
  `type: SigstoreBundle`; Policy-Controller con `signatureFormat: bundle`, solo para autoridades keyless.
- **`hallazgo` H4 — Kyverno exige TUF para Sigstore privado con bundles.** En modo `SigstoreBundle`,
  Kyverno ignora las raíces declaradas en la política y obtiene la confianza solo del TUF global del
  controlador (`--enableTuf`, `--tufMirror`, `--tufRootRaw`). Esto obliga a desplegar un repositorio TUF
  que la especificación no contemplaba. La ruta clásica (`type: Cosign`) sí respeta las raíces de la
  política, pero busca etiquetas `.sig` y no encuentra los bundles.
- **`hallazgo` H5 — caché de verificación de Kyverno activa por defecto** (TTL 1 h, 1 000 entradas).
  Sin control, las admisiones repetidas de la misma imagen no volverían a verificar y la latencia medida
  sería artificialmente baja. Se controla con `verifyImages[].useCache: false`. **Debe añadirse a las
  variables controladas del protocolo** y verificarse el comportamiento equivalente en Policy-Controller.
- **`hallazgo` H6 — `spec.validationFailureAction` está obsoleto en Kyverno v1.19**; se reemplaza por
  `verifyImages[].failureAction`. Resuelve el pendiente anotado en la Fase 2.
- **`hallazgo` H7 — `kyverno.io/v1 ClusterPolicy` está obsoleto en Kyverno v1.19.** Kyverno recomienda
  migrar a `ImageValidatingPolicy` (`policies.kyverno.io`), basada en CEL, que admite material de
  confianza por política (`trustedRoot`, `tuf`).
- **`hallazgo` H8 — `ImageValidatingPolicy` con autoridades keyless exige TUF.** Aunque la política declare
  `trustedRoot` (cuya documentación lo presenta como alternativa para proveedores sin TUF), el verificador
  inicializa siempre un cliente TUF; sin `tuf.mirror` usa el TUF público de Sigstore. Una instancia
  privada de Sigstore necesita, por tanto, publicar su propio repositorio TUF.
- **`hallazgo` H9 — el cliente TUF de Kyverno retiene estado de proceso.** Un cambio en la configuración
  TUF de una política puede no surtir efecto hasta reiniciar el controlador. Es un punto de fricción
  operativa y un riesgo para el experimento: el protocolo debe reiniciar los controladores tras
  cualquier cambio de política y antes del calentamiento.
- **`hallazgo` H10 — dependencia del registro.** La verificación de *bundles* de cosign v3 en Kyverno
  requiere un registro con la API de *referrers* de OCI 1.1 y acceso por TLS; ambos fallos (I9, I10)
  producen falsos positivos silenciosos con el mismo mensaje que una imagen sin firma. El registro pasa
  a ser una variable que condiciona la validez del experimento y debe declararse en el Capítulo 3.

### Verificación de la capa 1 (generación de evidencia)

Imagen `kind-registry:5000/app-referencia@sha256:e513c8a4…`, firmada por `pipeline/constructor`:

- Firma keyless válida contra la CA autogestionada, con inclusión en Rekor. ✅
- Atestación SLSA v1.0: `predicateType` `https://slsa.dev/provenance/v1`, `subject` igual al digest,
  `builder.id` del constructor autorizado, `buildType` declarado, 2 materiales. ✅
- La verificación con la identidad `pipeline/intruso` falla (`no matching CertificateIdentity`). ✅
- Rekor registra 2 entradas: firma y atestación. ✅

- **`hallazgo` H11 — los valores por defecto de `scaffold` son efímeros.** La llave de Rekor en memoria,
  el TUF que se regenera al arrancar y la contraseña de MySQL que cambia con cada *upgrade* hacen que
  la instancia sea válida solo mientras sus pods no se reinicien. Ningún mensaje lo advierte: el síntoma
  aparece días después, cuando toda la evidencia previa deja de verificar. Para un experimento que dura
  semanas, la persistencia de las llaves es un requisito, y su ausencia es una amenaza a la validez
  interna (los resultados dependerían de que no hubiera reinicios). Se documenta como barrera de
  adopción de Sigstore autogestionado para la Fase 5.

- **`hallazgo` H12 — el chart de Policy-Controller va atrasado respecto de la app.** El chart más
  reciente (0.10.8) empaqueta v0.13.1; la versión estable es v0.15.1. Se usa la combinación publicada
  por los mantenedores (la que obtiene cualquier usuario de Helm). I17 afecta a ambas versiones.
- **`hallazgo` H13 — en cosign v3 la firma también es un sobre DSSE.** El *bundle* de `cosign sign`
  contiene un enunciado in-toto con `predicateType` `https://sigstore.dev/cosign/sign/v1` y predicado
  vacío, en lugar de una `messageSignature`. Firma y atestación solo se distinguen por el tipo de
  predicado; las herramientas que las separan por la presencia de `dsseEnvelope` se equivocan.
- **`hallazgo` H14 — calidad del diagnóstico.** Policy-Controller distingue la causa del rechazo
  ("no valid bundles exist in registry" frente a "expected SAN value …constructor, got …intruso"),
  mientras que la política de Kyverno devuelve el mensaje de la validación CEL que falló, idéntico para
  "sin firma" y "identidad no autorizada". Insumo para el análisis cualitativo de la Fase 5.
- **`hallazgo` H15 — asimetría en la configuración de la confianza.** En C2 el TUF se declara en la
  política; en C3, por I17, se declara en el controlador (flags del webhook). El material de confianza
  es el mismo repositorio TUF en ambas condiciones, por lo que la equivalencia semántica (VE2) se
  mantiene, pero el lugar de configuración difiere y debe declararse en la tabla de equivalencia.

## 2026-10-07 — Recuperación tras reinicio y persistencia de la instancia

Ver I14, I15 y H11. El historial de Rekor (8 entradas) se conservó; las llaves de Fulcio y CT-Log no
cambiaron; la llave de Rekor y la raíz TUF son nuevas y ahora persistentes.

### Validación funcional de la condición C2 (Kyverno, `ImageValidatingPolicy`)

| Escenario | Imagen | Resultado esperado | Resultado obtenido |
|---|---|---|---|
| A0 legítimo | `app-referencia:v1`, firmada por `constructor` | Admitido, referencia mutada al digest | ✅ Admitido como `…:v1@sha256:e513c8a4…` |
| Sin firma | `app-referencia:sustituta` | Rechazado | ✅ Rechazado |
| A2 suplantación | `app-referencia:intruso`, firmada por `intruso` (firma válida, identidad no autorizada) | Rechazado | ✅ Rechazado |
| A1 reescritura de etiqueta | — | Rechazado | ✅ ver matriz completa abajo |
| A3 atestación adulterada | — | Rechazado | ✅ ver matriz completa abajo |

Observación: el mensaje de rechazo es idéntico para "sin firma" y para "identidad no autorizada", porque
ambos fallan la misma validación CEL (V2/V3). Para el análisis cualitativo de la Fase 5 conviene separar
V2 y V3 en validaciones distintas si se quiere distinguir la causa desde el mensaje.

### Matriz de validación funcional (laboratorio local)

| Escenario | Preparación | C1 sin verificación | C2 Kyverno | C3 Policy-Controller |
|---|---|---|---|---|
| A0 legítimo | `:v1`, firmada y atestada por `constructor` | Admitido | ✅ Admitido, mutado a `@sha256:e513…` | ✅ Admitido, mutado a `@sha256:e513…` |
| Sin firma | `:sustituta` | Admitido | ✅ Rechazado | ✅ Rechazado |
| A1 reescritura | `:a1` reescrita de la legítima a la sustituta sin firma | **Admitido y sirve la variante sustituta** | ✅ Rechazado | ✅ Rechazado |
| A2 suplantación | `:intruso`, firma válida de `pipeline/intruso` | Admitido | ✅ Rechazado | ✅ Rechazado |
| A3 adulteración (`builder.id`) | `:a3`, carga útil DSSE modificada sin volver a firmar (`scripts/lab-adulterar-atestacion.py`) | Admitido | ✅ Rechazado (falla V4) | ✅ Rechazado |
| A3 adulteración (resumen de material) | `:a3m`, `resolvedDependencies[0].digest` en ceros | — | ✅ Rechazado | ✅ Rechazado |

- **VE3 verificado:** en ausencia de verificación (namespace `control`, fuera del alcance de la política)
  los cuatro escenarios se admiten y se ejecutan; el pod de A1, que pidió la etiqueta que el operador
  cree legítima, sirve el contenido sustituto. Para la Fase 4, C1 debe ser un clúster propio.
- **Control de A1 y A3:** antes del ataque, la misma imagen con evidencia íntegra se admite en C2 y C3,
  lo que descarta que el rechazo se deba a otra causa.

### Recursos del laboratorio

| Clúster | Contenido | Memoria |
|---|---|---|
| `sigstore` | Fulcio, Rekor (llave persistente), CT-Log, Trillian (MySQL 8.4, credenciales fijas), TUF persistente | ~1,3 GiB |
| `c2-kyverno` | Kyverno v1.19.1 (solo controlador de admisión, caché de verificación desactivada) | — |
| `c3-policy-controller` | Policy-Controller v0.13.1, TUF global hacia la instancia | ~0,9 GiB |

## 2026-10-15 — Etapa AWS: infraestructura base e instancia pública de Sigstore

### Decisiones

- **`decisión`** Infraestructura en dos *stacks* de Terraform (`infra/`): `base`, permanente, con la VPC
  (solo subredes públicas, sin NAT), ECR, la EC2 de Sigstore con IP elástica y la zona DNS; y `sesion`,
  efímero, con los dos clústeres EKS. La EC2 de Sigstore se detiene entre sesiones en lugar de
  destruirse, para conservar sus llaves (H11). Presupuesto de USD 60/mes con alertas al 50/80/100 %.
- **`decisión`** Sigstore en una EC2 con k3s, fuera de los clústeres de C2 y C3, reutilizando los charts y
  scripts del laboratorio. Administración por SSM (sin SSH) y acceso a la API de k3s por túnel SSM.
  TLS con Caddy y certificados de Let's Encrypt.
- **`decisión`** Registro ECR: implementa la API de *referrers* de OCI 1.1 (verificado: HTTP 200).
- **`decisión`** Workflow de GitHub Actions con la procedencia y la firma en un workflow reutilizable
  separado del de construcción (`firma-procedencia.yml`): Fulcio emite el certificado a nombre de ese
  workflow, que el job de construcción no puede modificar. Es una **aproximación** a SLSA L3: a diferencia
  de `slsa-github-generator`, el generador reside en el mismo repositorio, de modo que quien controla el
  repositorio sí puede alterarlo.

### Hallazgos

- **`hallazgo` H16 — GHCR no implementa la API de *referrers* de OCI 1.1** (HTTP 404, verificado contra
  una imagen pública). El registro nativo de GitHub es incompatible con la verificación de *bundles* de
  cosign 3 en Kyverno (I9): el registro condiciona la elección de toda la cadena.
- **`hallazgo` H17 — los controles organizacionales pueden forzar credenciales de larga duración.** La
  SCP que prohíbe OIDC obligó a publicar con una llave estática, justo la práctica que el framework busca
  eliminar (OWASP CICD-SEC-6). La firma sigue siendo keyless, pero el acceso al registro no: un adversario
  con esa llave podría ejecutar A1. Barrera de adopción ajena a la tecnología, para la Fase 5.
- **`hallazgo` H18 — restricciones del plan gratuito.** Solo tipos de instancia elegibles y USD 100 de
  crédito; condiciona el dimensionamiento (I21) y obliga a crear y destruir los clústeres por sesión.

### Estado

| Componente | Estado |
|---|---|
| `infra/base` (VPC, ECR, EC2 de Sigstore, usuario de publicación, zona DNS) | Desplegado |
| Sigstore en k3s (Fulcio, Rekor con llave persistente, CT-Log, Trillian, TUF persistente) | Desplegado; Rekor publica la llave persistente (verificado) |
| Caddy (TLS) | Activo; certificados de Let's Encrypt para fulcio, rekor, ctlog y tuf |
| Workflows `construir.yml` y `firma-procedencia.yml` | Funcionando (run 38834582342) |
| `infra/sesion` (EKS ×2) | Aplicado, validado y destruido al cerrar la sesión (se recrea para la Fase 4) |

### Verificación del pipeline real (GitHub Actions → ECR → Sigstore en AWS)

Imagen `…/app-referencia@sha256:cc596535…`, verificada desde la estación de trabajo contra la raíz
obtenida por TUF desde `tuf.sigstore.comunidad360.site`:

- Firma keyless válida, emitida por la CA de la instancia e incluida en Rekor. ✅
- Atestación SLSA v1.0 con `subject` igual al digest, `builder.id` del workflow reutilizable e
  `invocationId` de la ejecución concreta. ✅
- **Aislamiento del firmante:** la verificación exigiendo la identidad del job de construcción
  (`construir.yml`) falla; el certificado pertenece a `firma-procedencia.yml`. ✅
- El repositorio TUF de *scaffolding* no publica un `signing_config` con las URLs públicas (no las conoce):
  se versiona en `infra/sigstore/publico/signing_config.json` y se pasa explícitamente a cosign.

## 2026-10-16 — Etapa EKS: validación funcional completa

### Preparación de los escenarios con el pipeline real

| Escenario | Preparación | Imagen |
|---|---|---|
| A0 | Pipeline real (`construir` → `firma-procedencia`) | `legitima` → `sha256:cc596535…` |
| Sin firma | Publicada desde la estación de trabajo, sin firmar | `sustituta` → `sha256:c072ed1d…` |
| A1 | Etiqueta `a1` creada sobre la legítima y reescrita después hacia la sustituta con la API de ECR (`batch-get-image` + `put-image`) | `a1` |
| A2 | Workflow `escenario-a2-intruso.yml`: firma válida en Rekor con su propia identidad (verificado), rechazada con la autorizada | `intruso` → `sha256:fb004a76…` |
| A3 | Pipeline real (variantes `a3`, `a3m`); después, atestación adulterada (constructor y resumen de material) y eliminación de la original | `a3`, `a3m` |

### Matriz de validación en EKS

Dos rondas: **control** (A1 y A3 aún íntegros) y **ataque**.

| Escenario | C1 (control / ataque) | C2 Kyverno (control / ataque) | C3 Policy-Controller (control / ataque) |
|---|---|---|---|
| A0 | Admite / Admite | Admite, mutado / Admite, mutado | Admite, mutado / Admite, mutado |
| Sin firma | Admite / Admite | Rechaza / Rechaza | Rechaza / Rechaza |
| A1 | Admite / Admite | Admite, mutado / **Rechaza** | Admite, mutado / **Rechaza** |
| A2 | Admite / Admite | Rechaza / Rechaza | Rechaza / Rechaza |
| A3 (constructor) | Admite / Admite | Admite, mutado / **Rechaza** | Admite, mutado / **Rechaza** |
| A3 (material) | Admite / Admite | Admite, mutado / **Rechaza** | Admite, mutado / **Rechaza** |

- **VE1 verificado:** versión de Kubernetes (1.36) y de plataforma (eks.15), tipo y número de nodos,
  AMI (AL2023 1.36.4), subredes, acceso a la API y versiones de `vpc-cni`, `kube-proxy` y `coredns`
  idénticos; ambos nodos en la misma zona de disponibilidad.
- **VE3 verificado:** con `imagePullPolicy: Always`, el pod de A1 sin verificación sirve la variante sustituta.
- **Pipeline:** construcción 17–26 s y firma más atestación 16–20 s por imagen (tres ejecuciones).

### Hallazgos

- **`hallazgo` H19 — la caché de imágenes del nodo enmascara A1 en ausencia de verificación.** En la ronda de
  ataque, el pod de A1 en C1 ejecutó la imagen *legítima*: el nodo la tenía en caché bajo la etiqueta `a1`
  desde la ronda de control y, con `IfNotPresent`, no volvió a consultar el registro. El efecto de una
  reescritura de etiqueta depende así del estado de cada nodo: puede quedar oculto o, al revés, persistir
  una imagen comprometida tras corregir la etiqueta. En C2 y C3 no ocurre, porque la mutación al resumen
  hace que el nodo descargue exactamente lo verificado. Para la Fase 4, todos los escenarios usan
  `imagePullPolicy: Always`.
- **`hallazgo` H20 — límite de pods por nodo.** Un `t3.small` admite 11 pods con la red de VPC (I25). La
  Fase 4 debe eliminar cada objeto entre repeticiones (ya previsto) y no puede paralelizar escenarios en
  un mismo nodo.
