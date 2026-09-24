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

### Validación funcional de la condición C2 (Kyverno, `ImageValidatingPolicy`)

| Escenario | Imagen | Resultado esperado | Resultado obtenido |
|---|---|---|---|
| A0 legítimo | `app-referencia:v1`, firmada por `constructor` | Admitido, referencia mutada al digest | ✅ Admitido como `…:v1@sha256:e513c8a4…` |
| Sin firma | `app-referencia:sustituta` | Rechazado | ✅ Rechazado |
| A2 suplantación | `app-referencia:intruso`, firmada por `intruso` (firma válida, identidad no autorizada) | Rechazado | ✅ Rechazado |
| A1 reescritura de etiqueta | — | Rechazado | pendiente |
| A3 atestación adulterada | — | Rechazado | pendiente (requiere la herramienta de adulteración del sobre DSSE) |

Observación: el mensaje de rechazo es idéntico para "sin firma" y para "identidad no autorizada", porque
ambos fallan la misma validación CEL (V2/V3). Para el análisis cualitativo de la Fase 5 conviene separar
V2 y V3 en validaciones distintas si se quiere distinguir la causa desde el mensaje.

### Recursos del laboratorio

| Clúster | Contenido | Memoria |
|---|---|---|
| `sigstore` | Fulcio, Rekor, CT-Log, Trillian (MySQL 8.4), TUF | ~1,3 GiB |
| `c2-kyverno` | Kyverno v1.19.1 (solo controlador de admisión, caché de verificación desactivada) | — |
| `c3-policy-controller` | pendiente | — |
