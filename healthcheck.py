"""Health endpoint for Runpod load balancing workers.

Runpod polls GET /ping on PORT_HEALTH:
  204 -> initializing (models still pulling/loading)
  200 -> healthy (ready file exists and ollama answers)
  503 -> unhealthy (ready, but ollama stopped answering)
"""
import json
import os
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("PORT", "11434"))
PORT_HEALTH = int(os.environ.get("PORT_HEALTH", "8081"))
HEALTH_PATH = os.environ.get("HEALTH_CHECK_PATH", "/ping")
READY_FILE = "/tmp/worker-ready"


class Handler(BaseHTTPRequestHandler):
    def _send(self, code, body=None):
        self.send_response(code)
        if body is None:
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        data = json.dumps(body).encode()
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path.split("?", 1)[0] != HEALTH_PATH:
            self._send(404, {"error": "not found"})
            return
        if not os.path.exists(READY_FILE):
            self._send(204)
            return
        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{PORT}/api/version", timeout=3) as r:
                version = json.loads(r.read()).get("version")
            self._send(200, {"status": "healthy", "ollama": version})
        except Exception as e:  # ollama down or hung
            self._send(503, {"status": "unhealthy", "error": str(e)})

    def log_message(self, *args):  # keep worker logs quiet
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", PORT_HEALTH), Handler).serve_forever()
