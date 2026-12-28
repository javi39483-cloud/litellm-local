"""Shim local para Kilo Gateway (keyless).

LiteLLM (proveedor openai/) exige api_key y enviaria 'Authorization: Bearer ...',
pero el gateway anonimo de Kilo rechaza cualquier Bearer (401). Este shim escucha
en 127.0.0.1:4001, reenvia a https://api.kilo.ai/api/gateway SIN la cabecera
Authorization y copia la respuesta (incluido streaming SSE) tal cual.
Solo escucha en loopback; no registra claves ni prompts.
"""
import urllib.request
import urllib.error
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

UPSTREAM = "https://api.kilo.ai/api/gateway"
PORT = 4001


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def _forward(self, method):
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else None
        url = UPSTREAM + self.path
        req = urllib.request.Request(url, data=body, method=method)
        for h in ("Content-Type", "Accept", "Accept-Encoding"):
            v = self.headers.get(h)
            if v:
                req.add_header(h, v)
        # CLAVE: nunca reenviar Authorization (el gateway keyless lo rechaza)
        try:
            with urllib.request.urlopen(req, timeout=300) as resp:
                self.send_response(resp.status)
                for k, v in resp.headers.items():
                    if k.lower() not in ("transfer-encoding", "content-length", "connection"):
                        self.send_header(k, v)
                self.send_header("Transfer-Encoding", "chunked")
                self.end_headers()
                while True:
                    chunk = resp.read(8192)
                    if not chunk:
                        break
                    self.wfile.write(b"%X\r\n%s\r\n" % (len(chunk), chunk))
                    self.wfile.flush()
                self.wfile.write(b"0\r\n\r\n")
        except urllib.error.HTTPError as e:
            data = e.read()
            self.send_response(e.code)
            self.send_header("Content-Type", e.headers.get("Content-Type", "application/json"))
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            if data:
                self.wfile.write(data)
        except Exception as e:  # noqa: BLE001 - devolver 502 legible al cliente
            data = ('{"error":"kilo-shim: %s"}' % str(e)[:200]).encode()
            self.send_response(502)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

    def do_GET(self):
        self._forward("GET")

    def do_POST(self):
        self._forward("POST")

    def log_message(self, fmt, *args):  # silencioso: logs fuera, cero prompts
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
