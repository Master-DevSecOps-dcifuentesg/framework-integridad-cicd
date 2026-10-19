#!/usr/bin/env bash
# Ejecuta el análisis en un contenedor con la imagen y las bibliotecas fijadas (reproducibilidad, RNF5).
# Uso: ./experiments/analisis/ejecutar.sh <corrida>
set -euo pipefail
cd "$(dirname "$0")/../.."
C="${1:?corrida}"
IMG=python:3.13-slim@sha256:70729b46c69b4f1e97c4822c1af3df53a1476cf5ddc6c087c0c10bc3a5678c2f
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD/experiments:/exp" -w /exp "$IMG" sh -c \
  "pip install -q --disable-pip-version-check --user -r analisis/requirements.txt 2>/dev/null && \
   python3 analisis/analizar.py datos/$C resultados/$C"
