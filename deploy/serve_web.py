"""Serve the TripMate demo web build on 127.0.0.1 only.

Usage:  python deploy/serve_web.py [port]   (default 8080)

- Binds to loopback, so nothing on your network can reach it directly;
  the Cloudflare Tunnel is the only public entry point.
- Serves only files inside build/web_demo. No directory listings.
- Unknown paths fall back to index.html (the app uses #/ routes anyway).
"""
import http.server
import os
import socketserver
import sys
from pathlib import Path

ROOT = (Path(__file__).resolve().parent.parent / "build" / "web_demo").resolve()
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8080


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".js": "text/javascript",
        ".mjs": "text/javascript",
        ".json": "application/json",
        ".webmanifest": "application/manifest+json",
    }

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(ROOT), **kwargs)

    def list_directory(self, path):  # never list folders
        self.send_error(404)
        return None

    def send_head(self):
        target = Path(self.translate_path(self.path)).resolve()
        if ROOT not in target.parents and target != ROOT:
            self.send_error(404)
            return None
        if target.is_dir():
            if not (target / "index.html").is_file():
                self.path = "/index.html"
        elif not target.is_file():
            self.path = "/index.html"
        return super().send_head()

    def end_headers(self):
        p = self.path.split("?", 1)[0]
        if p in ("/", "/index.html", "/flutter_service_worker.js",
                 "/flutter_bootstrap.js", "/version.json", "/manifest.json"):
            self.send_header("Cache-Control", "no-cache")
        else:
            self.send_header("Cache-Control", "public, max-age=3600")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("X-Robots-Tag", "noindex, nofollow")
        super().end_headers()


class Server(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = False


if __name__ == "__main__":
    if not (ROOT / "index.html").is_file():
        sys.exit(f"Build not found at {ROOT}. Run the web build first.")
    os.chdir(ROOT)
    with Server(("127.0.0.1", PORT), Handler) as httpd:
        print(f"TripMate demo preview: http://127.0.0.1:{PORT}/  (Ctrl+C to stop)",
              flush=True)
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            pass
