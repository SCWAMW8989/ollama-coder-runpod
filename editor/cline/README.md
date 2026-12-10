# Cline setup

Cline keeps its provider settings in the extension, not in a file, so set them in the Cline settings panel (⚙):

| Setting | Value |
|---|---|
| API Provider | **OpenAI Compatible** |
| Base URL | `https://<ENDPOINT_ID>.api.runpod.ai/v1` |
| API Key | your Runpod API key (sent as `Authorization: Bearer …`) |
| Model ID | the profile's `CHAT_MODEL`, exactly, e.g. `qwen3.6:27b` or `qwen2.5-coder:32b` |
| Context Window | the profile's `OLLAMA_CONTEXT_LENGTH` (32768 for the Qwen profiles) |

Why OpenAI Compatible: Ollama serves an OpenAI-compatible API under `/v1`, and this provider sends the API key as a Bearer token, which is what the Runpod load balancer expects.

Notes

- Use a Qwen profile for Cline. `starcoder2:7b` has no tool-calling capability on ollama.com, and Cline's autonomous mode depends on it.
- Runpod load balancing endpoints cap processing at 5.5 minutes per request. A single very long generation that runs past that is cut off.
- The first request after the endpoint has scaled to zero waits for a cold start (model load from the network volume). Click Verify again or retry if it times out.
