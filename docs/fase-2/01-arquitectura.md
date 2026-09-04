# Arquitectura del framework de integridad verificable

> **Entregable F2 · OE2** — Fase 2, bullet «Diseño de arquitectura del framework (3 capas: CI/CD,
> admission control, auditabilidad)».
> Issues relacionadas: `#19` (arquitectura), `#25` (diagrama de arquitectura).

## 1. Requisitos

### 1.1 Requisitos funcionales

Los requisitos funcionales se derivan directamente de las tres clases de amenaza identificadas en el
planteamiento del problema.

| ID | Requisito | Amenaza que mitiga |
|----|-----------|--------------------|
| **RF1** | Todo artefacto desplegable debe referenciarse por su digest SHA-256 inmutable, no por un tag mutable. | A1 |
| **RF2** | Toda imagen admitida debe portar una firma criptográfica verificable contra una autoridad de confianza declarada. | A1, A2 |
| **RF3** | La identidad del firmante debe validarse contra una lista explícita de identidades OIDC autorizadas (issuer + subject). | A2 |
| **RF4** | Toda imagen admitida debe portar una atestación de procedencia conforme a SLSA provenance v1.0, firmada en un envelope DSSE. | A3 |
| **RF5** | El contenido del predicado de procedencia debe validarse contra condiciones declarativas (builder autorizado, tipo de build esperado). | A3 |
| **RF6** | La verificación debe aplicarse en el punto de admisión del clúster, antes de que el objeto se persista en `etcd`. | A1, A2, A3 |
| **RF7** | Toda firma y atestación debe quedar registrada en un log de transparencia inmutable y auditable. | A1, A2, A3 |

### 1.2 Requisitos no funcionales

| ID | Requisito | Umbral |
|----|-----------|--------|
| **RNF1** | El overhead de latencia introducido en la admisión debe ser acotado. | p95 < 500 ms |
| **RNF2** | La verificación no debe rechazar despliegues legítimos. | falsos positivos < 1 % |
| **RNF3** | El esquema de firma no debe requerir gestión de claves privadas persistentes. | firma keyless |
| **RNF4** | La configuración del framework debe ser declarativa y versionable. | políticas como código |
| **RNF5** | El experimento debe ser reproducible por terceros de forma independiente. | artefactos abiertos |

## 2. Visión general

El framework se estructura en tres capas con responsabilidades disjuntas. La separación no es arbitraria:
cada capa cubre una etapa distinta del ciclo de vida del artefacto y, crucialmente, **ninguna capa por sí
sola mitiga las tres amenazas**. Ese es precisamente el argumento del trabajo: la eficacia proviene de la
integración, no de los componentes aislados.

![Arquitectura del framework en 3 capas](../diagramas/arquitectura-3-capas.png)

***Figura 2.1:*** Arquitectura del framework de integridad verificable
([fuente Mermaid](../diagramas/arquitectura-3-capas.mmd))

| Capa | Responsabilidad | Momento | Componentes |
|------|-----------------|---------|-------------|
| **1 · CI/CD** | Generar evidencia verificable | *build time* | GitHub Actions, buildx, cosign, generador de provenance |
| **2 · Admission control** | Aplicar la política de verificación | *deploy time* | Kyverno / Sigstore Policy-Controller sobre EKS |
| **3 · Auditabilidad** | Preservar evidencia consultable | *transversal* | Fulcio, Rekor, CT-Log, eventos de Kubernetes |

## 3. Capa 1 — CI/CD: generación de evidencia

Responsable de producir, junto con el artefacto, la evidencia criptográfica que permitirá verificarlo más
adelante. La propiedad clave es que la evidencia la genera el *build service*, no el desarrollador: es el
requisito que distingue SLSA L3 de los niveles inferiores y lo que hace que un compromiso del entorno de
desarrollo no baste para falsificar la procedencia.

### 3.1 Flujo

1. **Build.** El workflow construye la imagen OCI con `docker buildx` y la publica en el registro,
   obteniendo el digest SHA-256 (`subject`).
2. **Generación de provenance.** El build service emite un documento SLSA provenance v1.0 que describe
   *cómo* se construyó el artefacto.
3. **Firma keyless.** `cosign sign` obtiene un token OIDC de GitHub Actions, genera un par de claves
   efímero, solicita a Fulcio un certificado X.509 de corta duración vinculado a esa identidad, firma el
   digest, registra la firma en Rekor y **descarta la clave privada**.
4. **Atestación.** `cosign attest` envuelve el provenance en un envelope DSSE, lo firma con el mismo flujo
   keyless y lo publica como artefacto OCI adjunto.

![Flujo de firma keyless](../diagramas/flujo-firma-keyless.png)

***Figura 2.2:*** Flujo de firma keyless con Sigstore
([fuente Mermaid](../diagramas/flujo-firma-keyless.mmd))

### 3.2 Estructura del provenance SLSA v1.0

Los campos que la capa 2 validará son:

```jsonc
{
  "_type": "https://in-toto.io/Statement/v1",
  "predicateType": "https://slsa.dev/provenance/v1",
  "subject": [{ "name": "<imagen>", "digest": { "sha256": "<digest del artefacto>" } }],
  "predicate": {
    "buildDefinition": {
      "buildType": "<identificador del tipo de build>",
      "externalParameters": { /* parámetros de entrada del build */ },
      "resolvedDependencies": [ /* materiales: código fuente y dependencias con su digest */ ]
    },
    "runDetails": {
      "builder": { "id": "<identificador del build service>" },
      "metadata": { "invocationId": "...", "startedOn": "...", "finishedOn": "..." }
    }
  }
}
```

### 3.3 Artefactos publicados

Por cada imagen se publican tres objetos en el registro OCI, direccionados por el digest de la imagen:

| Artefacto | Contenido |
|-----------|-----------|
| `<digest>` | La imagen de contenedor |
| `<digest>.sig` | Firma cosign del digest |
| `<digest>.att` | Envelope DSSE con el predicado SLSA provenance v1.0 |

## 4. Capa 2 — Admission control: enforcement

Responsable de aplicar la política de verificación en el momento del despliegue. Se implementa como
*validating/mutating admission webhook*, que intercepta las peticiones al API server antes de que el
objeto se persista en `etcd`.

### 4.1 Secuencia de verificación

![Flujo de verificación en admission control](../diagramas/flujo-verificacion-admission.png)

***Figura 2.3:*** Flujo de verificación en el control de admisión
([fuente Mermaid](../diagramas/flujo-verificacion-admission.mmd))

La secuencia consta de cinco comprobaciones encadenadas; el fallo de cualquiera produce el rechazo:

| # | Comprobación | Requisito | Amenaza |
|---|--------------|-----------|---------|
| V1 | Resolver la referencia por tag a su digest SHA-256 y sustituirla en el manifiesto admitido | RF1 | A1 |
| V2 | Localizar y verificar la firma del digest contra el trust root de Fulcio | RF2 | A1, A2 |
| V3 | Validar issuer y subject del certificado contra la lista de identidades autorizadas | RF3 | A2 |
| V4 | Localizar la atestación, verificar la firma del envelope DSSE y que el `subject` corresponda al digest | RF4 | A3 |
| V5 | Evaluar las condiciones declarativas sobre el predicado (`builder.id`, `buildType`) | RF5 | A3 |

> **Nota sobre V1.** La resolución tag → digest es lo que neutraliza A1: aunque el adversario reescriba el
> tag, la referencia efectivamente admitida es el digest, y ese digest no tiene firma válida. Por eso la
> mutación del manifiesto (`mutateDigest`) no es un detalle de conveniencia sino un control de seguridad.

### 4.2 Condiciones experimentales

Las dos implementaciones comparadas se despliegan en clústeres **paralelos e idénticos salvo por el
controlador de admisión**. Esta paridad es un requisito de validez interna de RQ3: si los clústeres
difirieran en versión de Kubernetes, tipo de nodo o configuración de red, no sería posible atribuir las
diferencias observadas al mecanismo de enforcement.

| Condición | Mecanismo | Recurso |
|-----------|-----------|---------|
| **C1** | Ninguno (control) | — |
| **C2** | Kyverno | `ClusterPolicy` con regla `verifyImages` |
| **C3** | Sigstore Policy-Controller | `ClusterImagePolicy` |

La equivalencia semántica entre las políticas de C2 y C3 se documenta en
[`02-especificacion-politicas.md`](02-especificacion-politicas.md#5-equivalencia-semántica-entre-c2-y-c3).

## 5. Capa 3 — Auditabilidad

Responsable de preservar evidencia consultable a posteriori. Su valor es doble: es un control de seguridad
(detección de *backdating*) y es la fuente de datos del experimento.

| Componente | Función | Rol en el experimento |
|------------|---------|-----------------------|
| **Fulcio** | CA efímera; emite certificados de corta duración vinculados a identidad OIDC | Trust root de las verificaciones V2 y V3 |
| **Rekor** | Log de transparencia inmutable basado en árboles Merkle | UUID y `logIndex` como evidencia de trazabilidad artefacto → firma |
| **CT-Log** | Log de transparencia de certificados emitidos por Fulcio | Auditoría de las identidades que firmaron |
| **Eventos de Kubernetes** | Registro del resultado de admisión y del mensaje de rechazo | Variable dependiente «resultado de admisión»; insumo del análisis cualitativo de F5 |
| **Métricas del API server** | `apiserver_admission_webhook_admission_duration_seconds` | Variable dependiente «latencia de admisión» (RQ2) |

### 5.1 Instancia auto-gestionada

Los tres componentes de Sigstore se despliegan mediante
[`sigstore/scaffolding`](https://github.com/sigstore/scaffolding) en el entorno de laboratorio, en lugar de
usar la instancia pública. La decisión responde a dos motivos:

1. **Ético y de higiene del ecosistema.** El experimento genera firmas deliberadamente inválidas o con
   identidades no autorizadas; registrarlas en el Rekor público contaminaría un log de transparencia
   compartido y permanente (consideración ética declarada en la propuesta).
2. **Metodológico.** El aislamiento elimina la variabilidad de latencia de red y disponibilidad de un
   servicio público de terceros, que sería una variable de confusión no controlable para RQ2.

El coste es una amenaza a la validez externa —los resultados de latencia no incluyen el comportamiento de
la instancia pública— que se documenta explícitamente en la Fase 5.

## 6. Decisiones de diseño

| # | Decisión | Alternativas descartadas | Justificación |
|---|----------|--------------------------|---------------|
| D1 | Firma **keyless** con Sigstore | GPG/PGP con claves persistentes | Elimina la gestión de claves (rotación, revocación, custodia), que es una barrera documentada de adopción. La identidad queda ligada al workflow, no a un secreto que pueda filtrarse. |
| D2 | Instancia de Sigstore **auto-gestionada** | Instancia pública | Ver §5.1: higiene del log público y control de variables de confusión. |
| D3 | Comparar **Kyverno** vs **Policy-Controller** | Incluir OPA/Gatekeeper | Policy-Controller es el controlador de referencia del ecosistema Sigstore, con integración nativa cosign/Fulcio/Rekor; Kyverno es el motor de políticas de propósito general con mayor adopción. El soporte nativo de Gatekeeper para verificación keyless es significativamente menos maduro, lo que impediría una comparación de configuraciones semánticamente equivalentes. |
| D4 | Enforcement en **admission control** y no solo en el pipeline | Verificación únicamente en CI | Un control ubicado solo en el pipeline es evadible desplegando por fuera de él. El punto de admisión es el único cuello de botella obligatorio hacia el clúster. |
| D5 | Referencia por **digest** obligatoria (mutación del manifiesto) | Verificar el tag tal cual | Los tags son mutables por definición; sin resolución a digest, A1 es indetectable. |
| D6 | Provenance generado por el **build service** | Provenance generado por un paso del propio workflow controlable por el desarrollador | Requisito de SLSA L3: el provenance debe ser no manipulable por quien define el build. |
| D7 | Clústeres **paralelos** para C2 y C3 | Un único clúster con ambos controladores | Dos webhooks de verificación activos sobre la misma petición interferirían en la medición de latencia y en la atribución del rechazo. |

## 7. Cobertura de amenazas

Ninguna capa cubre las tres amenazas por sí sola; la tabla muestra la intersección que justifica la
integración.

| Amenaza | Capa 1 (evidencia) | Capa 2 (enforcement) | Capa 3 (auditoría) |
|---------|--------------------|----------------------|--------------------|
| **A1** Tag rewrite | Firma ligada al digest, no al tag | V1 + V2: resolución a digest y verificación de firma | Rekor evidencia qué digest se firmó y cuándo |
| **A2** Identity spoofing | Certificado de Fulcio ligado a identidad OIDC | V3: validación de issuer y subject | CT-Log evidencia qué identidades obtuvieron certificado |
| **A3** Build process compromise | Provenance SLSA firmado en envelope DSSE | V4 + V5: verificación del envelope y condiciones sobre el predicado | Rekor evidencia la atestación original, detectando *backdating* |

## 8. Alineación normativa

| Marco | Control | Cómo lo aborda el framework |
|-------|---------|------------------------------|
| NIST SSDF (SP 800-218) | **PO.3** — toolchains de desarrollo seguras con verificación de integridad y procedencia | Capas 1 y 2: generación y verificación obligatoria de provenance |
| NIST SSDF (SP 800-218) | **PS.2** — proteger el código contra adulteración mediante controles criptográficos | Firma keyless + envelope DSSE + verificación en admisión |
| OWASP CI/CD Top 10 | **CICD-SEC-4** — Poisoned Pipeline Execution | RF4/RF5: el provenance documenta builder y materiales; V5 los valida |
| OWASP CI/CD Top 10 | **CICD-SEC-6** — Insufficient Credential Hygiene | D1: sin claves privadas persistentes que custodiar o rotar |
| OWASP CI/CD Top 10 | **CICD-SEC-10** — Ungoverned Consumption of 3rd Party Services | RF1/RF6: solo se admiten artefactos con procedencia verificada |

## 9. Parámetros del entorno

Los valores concretos se materializan en la Fase 3; aquí se declaran como parámetros del diseño.

| Parámetro | Valor de referencia |
|-----------|---------------------|
| Registro OCI | `ghcr.io/master-devsecops-dcifuentesg/app-referencia` |
| Fulcio (auto-gestionado) | `https://fulcio.<dominio-lab>` |
| Rekor (auto-gestionado) | `https://rekor.<dominio-lab>` |
| CT-Log (auto-gestionado) | `https://ctlog.<dominio-lab>` |
| Issuer OIDC | `https://token.actions.githubusercontent.com` |
| Kubernetes | Amazon EKS v1.30+ |
| Nodo | 1 × `t3.small` por clúster |
| Kyverno | v1.13+ |
| Policy-Controller | última versión estable |

## Referencias

- SLSA v1.0 y SLSA Provenance v1.0 — <https://slsa.dev/spec/v1.0/>
- in-toto Attestation Framework — <https://github.com/in-toto/attestation>
- DSSE — <https://github.com/secure-systems-lab/dsse>
- Sigstore — <https://docs.sigstore.dev/>
- Kyverno `verifyImages` — <https://kyverno.io/docs/writing-policies/verify-images/>
- Sigstore Policy-Controller — <https://github.com/sigstore/policy-controller>
- `sigstore/scaffolding` — <https://github.com/sigstore/scaffolding>
- NIST SSDF SP 800-218 — <https://csrc.nist.gov/publications/detail/sp/800-218/final>
- OWASP Top 10 CI/CD Security Risks — <https://owasp.org/www-project-top-10-ci-cd-security-risks/>
