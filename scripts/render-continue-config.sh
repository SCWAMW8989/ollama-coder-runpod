#!/usr/bin/env bash
# Usage: RUNPOD_API_KEY=... scripts/render-continue-config.sh <profile> <ENDPOINT_ID>
# Writes out/continue.config.yaml (gitignored). Copy or merge it into ~/.continue/config.yaml yourself.
set -euo pipefail
cd "$(dirname "$0")/.."

profile="${1:?profile name, e.g. qwen3.6-27b}"
endpoint="${2:?Runpod endpoint ID}"
env_file="profiles/${profile}.env"
[[ -f "$env_file" ]] || { echo "no such profile: $env_file" >&2; exit 1; }

get() { grep -E "^$1=" "$env_file" | tail -n1 | cut -d= -f2-; }
chat="$(get CHAT_MODEL)"
auto="$(get AUTOCOMPLETE_MODEL)"
ctx="$(get OLLAMA_CONTEXT_LENGTH)"
tools="$(get CHAT_SUPPORTS_TOOLS)"
key="${RUNPOD_API_KEY:-__RUNPOD_API_KEY__}"

caps=""
[[ "$tools" == "1" ]] && caps=$'    capabilities:\n      - tool_use'

mkdir -p out
out="out/continue.config.yaml"
while IFS= read -r line; do
  if [[ "$line" == "__CAPABILITIES__" ]]; then
    [[ -n "$caps" ]] && printf '%s\n' "$caps"
    continue
  fi
  line="${line//__ENDPOINT_ID__/"$endpoint"}"
  line="${line//__RUNPOD_API_KEY__/"$key"}"
  line="${line//__CHAT_MODEL__/"$chat"}"
  line="${line//__AUTOCOMPLETE_MODEL__/"$auto"}"
  line="${line//__CONTEXT__/"$ctx"}"
  printf '%s\n' "$line"
done < editor/continue/config.template.yaml > "$out"

chmod 600 "$out"
echo "wrote $out"
[[ "$key" == "__RUNPOD_API_KEY__" ]] && echo "RUNPOD_API_KEY not set: replace __RUNPOD_API_KEY__ in $out" >&2 || true
