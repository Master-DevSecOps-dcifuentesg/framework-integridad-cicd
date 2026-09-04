# Especificación de las políticas de verificación

> **Entregable F2 · OE2** — Fase 2, bullet «Especificación de políticas de verificación: identidades OIDC
> autorizadas, predicados SLSA requeridos».
> Issues relacionadas: `#20` (identidades OIDC), `#21` (predicados SLSA), `#28` y `#29` (manifiestos).

Este documento especifica **qué** debe verificarse. Los manifiestos que lo implementan están en
[`policies/kyverno/`](../../policies/kyverno/) y [`policies/policy-controller/`](../../policies/policy-controller/).

## 1. Identidades OIDC autorizadas

La firma keyless vincula el artefacto a la identidad del *firmante*, no a un secreto. La política debe
por tanto declarar explícitamente qué identidades son aceptables. Una firma criptográficamente válida
emitida a una identidad no declarada **debe rechazarse**: ese es el control de la amenaza A2.

| Campo | Valor autorizado |
|-------|------------------|
| `issuer` | `https://token.actions.githubusercontent.com` |
| `subject` | `https://github.com/Master-DevSecOps-dcifuentesg/framework-integridad-cicd/.github/workflows/build-sign.yml@refs/heads/main` |

### 1.1 Criterios de la especificación

| # | Criterio | Justificación |
|---|----------|---------------|
| ID1 | El `issuer` se declara de forma exacta, sin comodines | Aceptar cualquier issuer permitiría a un adversario usar un IdP bajo su control |
| ID2 | El `subject` identifica el **workflow concreto**, no solo el repositorio | Un `subject` a nivel de repositorio admitiría firmas de cualquier workflow del mismo, incluido uno introducido por un pull request malicioso |
| ID3 | El `subject` fija la **referencia** (`@refs/heads/main`) | Sin fijar la rama, una firma emitida desde una rama arbitraria sería válida |
| ID4 | El trust root es el de la **instancia auto-gestionada** | Aceptar la CA pública permitiría firmas emitidas fuera del entorno experimental |
| ID5 | La verificación exige **prueba de inclusión en Rekor** | Sin ella no hay detección de *backdating*: un adversario con una clave comprometida podría antedatar firmas |

### 1.2 Identidad del escenario A2

El escenario A2-OIDCMismatch se construye firmando el artefacto con una identidad que **satisface la
criptografía pero viola ID1–ID3**: mismo issuer, distinto `subject` (otro workflow del mismo
repositorio). Esta elección hace el ataque más exigente que usar otro issuer, porque prueba que la
política discrimina a nivel de workflow y no solo de proveedor de identidad.

## 2. Predicado SLSA requerido

| Campo | Requisito |
|-------|-----------|
| `_type` | `https://in-toto.io/Statement/v1` |
| `predicateType` | `https://slsa.dev/provenance/v1` |
| `subject[].digest.sha256` | Debe coincidir con el digest de la imagen que se admite |
| `predicate.runDetails.builder.id` | Debe ser el build service autorizado (mismo valor que el `subject` OIDC) |
| `predicate.buildDefinition.buildType` | `https://actions.github.io/buildtypes/workflow/v1` |
| `predicate.buildDefinition.resolvedDependencies` | Debe contener al menos un material |

### 2.1 Criterios de la especificación

| # | Criterio | Justificación |
|---|----------|---------------|
| PR1 | El envelope DSSE debe tener firma válida de una identidad autorizada | Sin esto, adjuntar un predicado arbitrario bastaría para pasar la política |
| PR2 | El `subject` del statement debe corresponder al digest admitido | Impide reutilizar una atestación válida de **otro** artefacto |
| PR3 | `builder.id` debe coincidir con el builder autorizado | Requisito de SLSA L3: el provenance debe provenir de un build service no manipulable por el desarrollador |
| PR4 | `buildType` debe ser el declarado | Un `buildType` arbitrario indicaría un proceso de construcción distinto del auditado |
| PR5 | `resolvedDependencies` no puede estar vacío | Un provenance sin materiales no permite auditar «con qué se construyó»; sería trazabilidad nominal |

### 2.2 Adulteración del escenario A3

El escenario A3 modifica `runDetails.builder.id` (o el digest de un material) **en el payload del
envelope DSSE, sin volver a firmar**. El resultado es un envelope cuyo `payload` ya no corresponde a la
firma almacenada en `signatures[]`. La detección ocurre en PR1, antes incluso de evaluar PR3.

Una variante más exigente —que se documenta como caso adicional para la Fase 4— consiste en firmar el
predicado adulterado con una identidad válida pero no autorizada; en ese caso la detección recae en ID2.

## 3. Las cinco verificaciones

La política se descompone en cinco comprobaciones encadenadas. El fallo de cualquiera produce el rechazo.

| # | Verificación | Requisitos | Amenaza |
|---|--------------|------------|---------|
| **V1** | Resolver la referencia por tag a su digest SHA-256 y sustituirla en el objeto admitido | RF1 | A1 |
| **V2** | Verificar la firma cosign del digest contra el trust root, con prueba de inclusión en Rekor | RF2, ID4, ID5 | A1, A2 |
| **V3** | Validar `issuer` y `subject` del certificado contra las identidades autorizadas | RF3, ID1–ID3 | A2 |
| **V4** | Verificar la firma del envelope DSSE de la atestación y que su `subject` sea el digest admitido | RF4, PR1, PR2 | A3 |
| **V5** | Evaluar las condiciones sobre el contenido del predicado | RF5, PR3–PR5 | A3 |

## 4. Comportamiento ante fallos

| Situación | Comportamiento exigido | Motivo |
|-----------|------------------------|--------|
| Imagen sin firma ni atestación | Rechazar | Sin evidencia no hay verificación posible |
| Webhook no disponible | Rechazar (`failurePolicy: Fail`) | Con `Ignore`, una caída del controlador sería un bypass silencioso del control |
| Registro OCI inaccesible | Rechazar | No se puede afirmar integridad de lo que no se pudo verificar |
| Rekor inaccesible | Rechazar | Se pierde la garantía de ID5 |
| Imagen fuera del alcance de `imageReferences` / `glob` | Admitir | El alcance del experimento es el registro propio; imágenes de sistema quedan fuera |

> El último caso es una **delimitación deliberada del experimento**, no una recomendación de producción.
> En un despliegue real, las imágenes de terceros deberían quedar cubiertas por una política propia. Se
> documenta como amenaza a la validez externa en la Fase 5.

## 5. Equivalencia semántica entre C2 y C3

La comparación de RQ3 solo es válida si ambas políticas comprueban lo mismo. Si difirieran, cualquier
diferencia observada sería atribuible a la política y no al mecanismo de enforcement. Esta tabla es el
instrumento de verificación de esa equivalencia.

| Verificación | Kyverno (C2) | Policy-Controller (C3) |
|--------------|--------------|------------------------|
| Alcance | `verifyImages[].imageReferences` | `spec.images[].glob` |
| **V1** tag → digest | `mutateDigest: true`, `verifyDigest: true` | Resolución a digest en la mutación de admisión |
| Evidencia obligatoria | `required: true` | Implícito: sin `authority` satisfecha se rechaza |
| **V2** firma keyless | `attestors[].entries[].keyless` + `roots` | `authorities[].keyless.url` + `trustRootRef` |
| **V2** inclusión en Rekor | `keyless.rekor.url` + `pubkey` | `authorities[].rekor` + `trustRootRef` |
| **V2** CT-Log | `keyless.ctlog.url` + `pubkey` | `authorities[].ctlog` + `trustRootRef` |
| **V3** identidad OIDC | `keyless.issuer` + `keyless.subject` | `keyless.identities[].issuer` + `.subject` |
| **V4** atestación firmada | `attestations[].attestors` | `authorities[].attestations` (firma verificada por la propia authority) |
| **V4** tipo de predicado | `attestations[].type` | `attestations[].predicateType` |
| **V5** condiciones del predicado | `attestations[].conditions` (JMESPath) | `attestations[].policy` (CUE) |
| Modo de aplicación | `validationFailureAction: Enforce` | `mode: enforce` |
| Fallo del webhook | `failurePolicy: Fail` | Configuración del webhook del controlador |
| Selección de namespace | `match.any[].resources.namespaces` | Etiqueta `policy.sigstore.dev/include=true` |

### 5.1 Diferencias no eliminables

Dos diferencias son inherentes a los productos y no pueden neutralizarse por configuración. Se declaran
aquí y se retoman como amenazas a la validez de constructo en la Fase 5:

1. **Lenguaje de condiciones.** Kyverno evalúa JMESPath sobre el predicado; Policy-Controller evalúa
   CUE (o Rego). Las condiciones son semánticamente equivalentes, pero el coste de evaluación no es
   idéntico y forma parte del overhead medido.
2. **Mecanismo de selección de alcance.** Kyverno selecciona por `match` dentro de la política;
   Policy-Controller por etiqueta de namespace. La segunda tiene un modo de fallo silencioso —olvidar la
   etiqueta desactiva el control sin error visible— que es en sí mismo un hallazgo de viabilidad
   operativa para la Fase 5.

## 6. Verificación de la especificación

Los criterios de aceptación de las políticas están en
[`policies/testdata/README.md`](../../policies/testdata/README.md#criterios-de-aceptación) y se validan
funcionalmente en la Fase 3 (issue `#48` — pruebas básicas de funcionamiento).

## Referencias

- [SLSA Provenance v1.0](https://slsa.dev/spec/v1.0/provenance)
- [in-toto Attestation Framework](https://github.com/in-toto/attestation)
- [DSSE](https://github.com/secure-systems-lab/dsse)
- [Kyverno — Verify Images](https://kyverno.io/docs/writing-policies/verify-images/)
- [Sigstore Policy-Controller](https://docs.sigstore.dev/policy-controller/overview/)
