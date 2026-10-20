#!/usr/bin/env bash
# Figuras y estadísticas complementarias del capítulo 4, en el mismo contenedor fijado que ejecutar.sh.
# Uso: ./experiments/analisis/capitulo4.sh [corrida confirmatoria] [corrida réplica]
set -euo pipefail
cd "$(dirname "$0")/../.."
C1="${1:-corrida-1}"; C2="${2:-corrida-2}"
IMG=python:3.13-slim@sha256:70729b46c69b4f1e97c4822c1af3df53a1476cf5ddc6c087c0c10bc3a5678c2f
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e MPLCONFIGDIR=/tmp -v "$PWD/experiments:/exp" -w /exp "$IMG" sh -c \
  "pip install -q --disable-pip-version-check --user -r analisis/requirements.txt 2>/dev/null && \
   python3 analisis/capitulo4.py datos/$C1 datos/$C2 resultados/capitulo-4"
