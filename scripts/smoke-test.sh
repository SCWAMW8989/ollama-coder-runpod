#!/usr/bin/env bash
# Usage:
#   Runpod: RUNPOD_API_KEY=... scripts/smoke-test.sh <profile> https://<ENDPOINT_ID>.api.runpod.ai
#   Local:  scripts/smoke-test.sh <profile> http://localhost:11434 http://localhost:8081
set -euo pipefail
cd "$(dirname "$0")/.."

profile="${1:?profile}"; base="${2:?base url}"; health_base="${3:-$base}"
env_file="profiles/${profile}.env"
get() { grep -E "^$1=" "$env_file" | tail -n1 | cut -d= -f2-; }
chat="$(get CHAT_MODEL)"; auto="$(get AUTOCOMPLETE_MODEL)"

auth=()
[[ -n "${RUNPOD_API_KEY:-}" ]] && auth=(-H "Authorization: Bearer ${RUNPOD_API_KEY}")

echo "== /ping (retries while the worker cold-starts)"
ok=0
for i in $(seq 1 30); do
  code="$(curl -s -o /dev/null -w '%{http_code}' ${auth[@]+"${auth[@]}"} --max-time 10 "${health_base}/ping" || true)"
  echo "  attempt $i: HTTP $code"
  [[ "$code" == "200" ]] && { ok=1; break; }
  sleep 10
done
[[ "$ok" == "1" ]] || { echo "worker never became healthy"; exit 1; }

echo "== /api/tags"
curl -fsS ${auth[@]+"${auth[@]}"} "${base}/api/tags"; echo

echo "== chat: ${chat} via /v1/chat/completions"
curl -fsS ${auth[@]+"${auth[@]}"} -H 'Content-Type: application/json' "${base}/v1/chat/completions" -d "{
  \"model\": \"${chat}\",
  \"messages\": [{\"role\": \"user\", \"content\": \"Write a Python function that reverses a string. Code only.\"}],
  \"max_tokens\": 200
}"; echo

echo "== FIM autocomplete: ${auto} via /api/generate (prompt + suffix)"
curl -fsS ${auth[@]+"${auth[@]}"} -H 'Content-Type: application/json' "${base}/api/generate" -d "{
  \"model\": \"${auto}\",
  \"prompt\": \"def add(a, b):\\n    \",
  \"suffix\": \"\\n\\nprint(add(1, 2))\\n\",
  \"stream\": false,
  \"options\": {\"num_predict\": 32, \"temperature\": 0}
}"; echo

echo "== done"
