#!/usr/bin/env python3
"""Local HTTP server for Godot 4 Web build with WASM MIME & COOP/COEP headers."""
import functools
import http.server
import os
import sys

WEB_DIR = "/storage/emulated/0/Works/belt_game/build/web"
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8765


class GodotWebHandler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".pck": "application/octet-stream",
        ".js": "application/javascript",
    }

    def end_headers(self) -> None:
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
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
