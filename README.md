# ollama-coder-runpod

Ollama serving a coding chat model plus a small autocomplete model in one Runpod Serverless worker, with editor configs for **Continue** (chat + autocomplete) and **Cline** (autonomous multi-file tasks).

```
VS Code ──Continue (ollama API)──┐
        └─Cline (OpenAI /v1)─────┤ HTTPS + Authorization: Bearer <RUNPOD_API_KEY>
                                 ▼
          https://<ENDPOINT_ID>.api.runpod.ai/*   (Runpod load balancing endpoint)
                                 ▼
   worker:  ollama serve :11434  ── chat model + autocomplete model, both kept in VRAM
            healthcheck.py :8081 ── /ping  (204 while pulling/loading, 200 when ready)
            /runpod-volume/ollama/models  (network volume: models pulled once, reused)
```

Uses a **load balancing** endpoint rather than a queue-based one: requests go straight to the worker's HTTP server on any path, so Ollama's native `/api/*` and OpenAI-compatible `/v1/*` routes work unchanged for both extensions.

## Profiles

Pick one per endpoint. Set every line of the profile as endpoint environment variables.

| Profile | `CHAT_MODEL` | Size on ollama.com | Tools (Cline) | Suggested GPU |
|---|---|---|---|---|
| `starcoder2-7b` | `starcoder2:7b` | 4.0GB (Q4_0) | no | smallest pool (fits an 8 GB budget) |
| `qwen3.6-27b` | `qwen3.6:27b` | 17GB | yes | 24 GB (unverified fit at 32K ctx) or 48 GB |
| `qwen2.5-coder-32b` | `qwen2.5-coder:32b` | not checked | yes | 48 GB |

All profiles use `AUTOCOMPLETE_MODEL=qwen2.5-coder:1.5b-base` (Q4_K_M variant 986MB). It is a base model with FIM tokens, which is what Continue's autocomplete needs. Change it in the profile if you want another.

`starcoder2:7b` is a base/FIM model: fine for completion, weak at chat, and it has no tool calling, so Cline is not expected to work with that profile.

## 1. Build the image

GitHub Actions (`.github/workflows/build-image.yml`) builds on every push to `main` and pushes `ghcr.io/<owner>/<repo>:latest` and `:<sha>`. Make the package public, or add GHCR credentials to Runpod as a container registry auth.

Local alternative:

```bash
docker build -t <registry>/ollama-coder-runpod:latest .
docker push <registry>/ollama-coder-runpod:latest
```

Models are not baked into the image (a 17GB+ image would not build on a standard Actions runner and would slow every cold start). They are pulled into the network volume on the first start.

## 2. Create the Runpod endpoint

1. **Storage → Network volume**: create one big enough for the models (e.g. 50 GB) in a data center that has your GPU.
2. **Serverless → New Endpoint → Import from Docker Registry**, choose the **load balancing** endpoint type, image `ghcr.io/<owner>/<repo>:latest`.
3. **GPU**: per the profile table.
4. **Environment variables**: every line of `profiles/<profile>.env` (includes `PORT=11434` and `PORT_HEALTH=8081`).
5. **Expose HTTP Ports**: `11434` and `8081`.
6. **Advanced → Network Volumes**: attach the volume (mounted at `/runpod-volume`).
7. **Container disk**: 20 GB is plenty (models live on the volume).
8. **Workers**: min/active workers 0 scales to zero (cheapest, but cold starts). Set 1 active worker while you are coding if you want autocomplete to respond immediately.

First start pulls the models; watch the worker log for `[start] ready: ...` and the `ollama ps` output. **PROCESSOR should read 100% GPU**; if it shows a CPU/GPU split, use a larger GPU or lower `OLLAMA_CONTEXT_LENGTH`.

## 3. Smoke test

```bash
export RUNPOD_API_KEY=...
scripts/smoke-test.sh qwen3.6-27b https://<ENDPOINT_ID>.api.runpod.ai
```

Checks `/ping`, `/api/tags`, a chat completion on `/v1/chat/completions`, and a fill-in-the-middle completion on `/api/generate` with the autocomplete model.

Local GPU test: `docker build -t ollama-coder-runpod:local . && scripts/run-local.sh qwen3.6-27b`, then `scripts/smoke-test.sh qwen3.6-27b http://localhost:11434 http://localhost:8081`.

## 4. Editors

**Continue** (chat, edit, apply, autocomplete):

```bash
RUNPOD_API_KEY=... scripts/render-continue-config.sh qwen3.6-27b <ENDPOINT_ID>
# writes out/continue.config.yaml (gitignored, chmod 600) -> merge into ~/.continue/config.yaml
```

Uses `provider: ollama` with `apiBase` set to the endpoint and the Runpod key in `requestOptions.headers.Authorization`. Disable other completion providers (e.g. Copilot) so they don't compete with autocomplete.

**Cline**: see [`editor/cline/README.md`](editor/cline/README.md) (OpenAI Compatible provider, base URL `https://<ENDPOINT_ID>.api.runpod.ai/v1`).

## Limits to know

- **Autocomplete latency**: every keystroke-triggered request goes over the internet to Runpod. Expect it to be slower than a local model, and much slower (cold start) when the endpoint has scaled to zero.
- **Runpod load balancer limits**: 5.5 min processing per request, 2 min wait when no worker is available, 30 MB payloads, no automatic retries.
- **Context**: `OLLAMA_CONTEXT_LENGTH` is set explicitly in each profile; the Ollama docs disagree with each other on the default, so don't rely on it. Ollama's Cline guide recommends at least 32K.
- **Ollama version**: `OLLAMA_VERSION` defaults to `latest`. `qwen3.6` needs a recent Ollama; pin a tested tag with `--build-arg OLLAMA_VERSION=<tag>` once one works.
- **Concurrency**: `OLLAMA_NUM_PARALLEL=1`, so one request per model at a time; extra requests queue inside Ollama. Raising it multiplies KV-cache memory.

## Files

| Path | Purpose |
|---|---|
| `Dockerfile` | `ollama/ollama` base + python3/curl for the health server |
| `start.sh` | starts health server and Ollama, pulls missing models, loads both with `keep_alive=-1`, marks ready |
| `healthcheck.py` | `/ping` on `PORT_HEALTH`: 204 initializing, 200 healthy, 503 if Ollama stops answering |
| `profiles/*.env` | model + Ollama settings per deployment |
| `editor/continue/config.template.yaml` | Continue config template |
| `editor/cline/README.md` | Cline settings |
| `scripts/` | render Continue config, smoke test, run locally |
