# Ollama coding worker for a Runpod Serverless *load balancing* endpoint.
# Ollama itself is the HTTP server (port $PORT); a tiny health server answers /ping on $PORT_HEALTH.
# Models are NOT baked in: they are pulled on first start into the network volume
# (/runpod-volume/ollama/models) and reused by later workers.

# Pin this to a specific release once you have tested one (e.g. --build-arg OLLAMA_VERSION=<tag>).
ARG OLLAMA_VERSION=latest
FROM ollama/ollama:${OLLAMA_VERSION}

RUN apt-get update \
 && apt-get install -y --no-install-recommends python3 curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*

# Ports must also be set as endpoint env vars and listed under "Expose HTTP Ports" in Runpod.
# Model choice comes from a profile (profiles/*.env) set as endpoint env vars; there is no default chat model.
ENV PORT=11434 \
    PORT_HEALTH=8081 \
    AUTOCOMPLETE_MODEL=qwen2.5-coder:1.5b-base \
    OLLAMA_KEEP_ALIVE=-1 \
    OLLAMA_MAX_LOADED_MODELS=2 \
    OLLAMA_NUM_PARALLEL=1

COPY start.sh healthcheck.py /opt/worker/
RUN chmod +x /opt/worker/start.sh

EXPOSE 11434 8081
ENTRYPOINT ["/opt/worker/start.sh"]
