# Material público de confianza de la instancia de Sigstore en AWS

- `root.json`: raíz TUF de la instancia. Es el ancla de confianza inicial: a partir de ella, el cliente TUF
  obtiene y verifica `trusted_root.json` desde https://tuf.sigstore.comunidad360.site.
- `signing_config.json`: URLs públicas de Fulcio y Rekor que usa cosign para firmar.

Ambos son públicos por naturaleza (no contienen secretos). Cambian solo si la instancia se recrea.
