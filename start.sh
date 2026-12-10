#!/usr/bin/env bash
# Worker entrypoint: start health server + ollama, pull models if missing, load both into VRAM, then mark ready.
set -euo pipefail

: "${CHAT_MODEL:?CHAT_MODEL must be set (copy the values from one of profiles/*.env)}"
: "${AUTOCOMPLETE_MODEL:?AUTOCOMPLETE_MODEL must be set}"
PORT="${PORT:-11434}"
PORT_HEALTH="${PORT_HEALTH:-8081}"
READY_FILE="/tmp/worker-ready"
LOCAL="http://127.0.0.1:${PORT}"

log() { echo "[start] $*"; }
ocli() { OLLAMA_HOST="127.0.0.1:${PORT}" ollama "$@"; }

if [[ "$PORT" == "$PORT_HEALTH" ]]; then
  log "PORT and PORT_HEALTH must differ (ollama owns PORT)"; exit 1
fi

rm -f "$READY_FILE"

# Persist models on the Runpod network volume when one is attached.
if [[ -z "${OLLAMA_MODELS:-}" && -d /runpod-volume && -w /runpod-volume ]]; then
  export OLLAMA_MODELS=/runpod-volume/ollama/models
fi
[[ -n "${OLLAMA_MODELS:-}" ]] && mkdir -p "$OLLAMA_MODELS" && log "OLLAMA_MODELS=$OLLAMA_MODELS"

export OLLAMA_HOST="0.0.0.0:${PORT}"

# /ping returns 204 (initializing) until READY_FILE exists, then 200 while ollama answers.
python3 /opt/worker/healthcheck.py &
HEALTH_PID=$!

ollama serve &
OLLAMA_PID=$!
trap 'kill "$OLLAMA_PID" "$HEALTH_PID" 2>/dev/null || true' EXIT TERM INT

for _ in $(seq 1 120); do
  curl -fsS "${LOCAL}/api/version" >/dev/null 2>&1 && break
  kill -0 "$OLLAMA_PID" 2>/dev/null || { log "ollama serve exited"; exit 1; }
  sleep 1
done
curl -fsS "${LOCAL}/api/version" >/dev/null || { log "ollama did not come up in 120s"; exit 1; }
log "ollama $(curl -fsS "${LOCAL}/api/version")"

for m in "$CHAT_MODEL" "$AUTOCOMPLETE_MODEL"; do
  if ocli show "$m" >/dev/null 2>&1; then
    log "present: $m"
  else
    log "pulling: $m"
    ocli pull "$m"
  fi
done

# Empty-prompt generate loads the model; keep_alive -1 keeps it resident.
for m in "$CHAT_MODEL" "$AUTOCOMPLETE_MODEL"; do
  log "loading: $m"
  curl -fsS "${LOCAL}/api/generate" -d "{\"model\":\"${m}\",\"keep_alive\":-1}" >/dev/null
done
ocli ps || true

touch "$READY_FILE"
log "ready: chat=${CHAT_MODEL} autocomplete=${AUTOCOMPLETE_MODEL} port=${PORT} health=${PORT_HEALTH}"

wait "$OLLAMA_PID"
