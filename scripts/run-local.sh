#!/usr/bin/env bash
# Run the worker image on a local NVIDIA GPU with a profile. Usage: scripts/run-local.sh <profile> [image]
set -euo pipefail
cd "$(dirname "$0")/.."
profile="${1:?profile}"; image="${2:-ollama-coder-runpod:local}"
docker run --rm -it --gpus all \
  --env-file "profiles/${profile}.env" \
  -p 11434:11434 -p 8081:8081 \
  -v ollama-coder-models:/root/.ollama \
  "$image"
