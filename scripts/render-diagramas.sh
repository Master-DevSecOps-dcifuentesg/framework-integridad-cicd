#!/usr/bin/env bash
# Exporta las fuentes Mermaid de docs/diagramas a PNG.
#
# Uso:  ./scripts/render-diagramas.sh
# Requiere Node.js; descarga @mermaid-js/mermaid-cli y Chromium bajo demanda.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../docs/diagramas" && pwd)"
CONFIG="$DIR/.mermaid-config.json"

cd "$DIR"
for src in *.mmd; do
  out="${src%.mmd}.png"
  echo "==> $src -> $out"
  npx -y @mermaid-js/mermaid-cli@11 \
    --input "$src" \
    --output "$out" \
    --configFile "$CONFIG" \
    --backgroundColor white \
    --scale 3
done
echo "Listo. $(ls -1 *.png | wc -l) diagramas exportados en $DIR"
