#!/usr/bin/env python3
"""Local HTTP server for Godot 4 Web build with WASM MIME, COOP/COEP headers,
and direct on-demand background asset streaming for /charactors/*."""
import functools
import http.server
import os
import posixpath
import sys
import urllib.parse

PROJECT_ROOT = "/storage/emulated/0/Works/belt_game"
WEB_DIR = os.path.join(PROJECT_ROOT, "build", "web")
CHARS_DIR = os.path.join(PROJECT_ROOT, "charactors")
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8765


class GodotWebHandler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".pck": "application/octet-stream",
        ".js": "application/javascript",
        ".png": "image/png",
    }

    def translate_path(self, path: str) -> str:
        clean = urllib.parse.unquote(path.split("?", 1)[0].split("#", 1)[0])
        norm = posixpath.normpath(clean).lstrip("/")
        if norm == "charactors" or norm.startswith("charactors/"):
            rel = norm[len("charactors"):].lstrip("/")
            candidate = os.path.normpath(os.path.join(CHARS_DIR, rel))
            if candidate == CHARS_DIR or candidate.startswith(CHARS_DIR + os.sep):
                return candidate
        return super().translate_path(path)

    def end_headers(self) -> None:
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        self.send_header("Access-Control-Allow-Origin", "*")
        clean = urllib.parse.unquote(self.path.split("?", 1)[0])
        if clean.startswith("/charactors/") and clean.endswith(".png"):
            self.send_header("Cache-Control", "public, max-age=3600")
        else:
            self.send_header("Cache-Control", "no-store, no-cache, must-revalidate, max-age=0")
            self.send_header("Pragma", "no-cache")
        super().end_headers()


class ReusableThreadingHTTPServer(http.server.ThreadingHTTPServer):
    allow_reuse_address = True
    daemon_threads = True


if __name__ == "__main__":
    os.chdir(WEB_DIR)
    handler = functools.partial(GodotWebHandler, directory=WEB_DIR)
    server = ReusableThreadingHTTPServer(("0.0.0.0", PORT), handler)
    print(f"Serving Seoul 25 Districts Belt-Scroll TD on 0.0.0.0:{PORT} (http://localhost:{PORT}/)", flush=True)
    server.serve_forever()
