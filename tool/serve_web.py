#!/usr/bin/env python3
"""Sirve build/web en local: python3 tool/serve_web.py [puerto]

Las rutas de la app no llevan `#` (A-012), así que cualquier ruta que no sea un fichero devuelve
index.html, como tiene que hacer el hosting de producción.
"""
import functools
import http.server
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent / "build" / "web"


class SpaHandler(http.server.SimpleHTTPRequestHandler):
    def send_head(self):
        if not pathlib.Path(self.translate_path(self.path)).is_file():
            self.path = "/index.html"
        return super().send_head()

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 5000
    handler = functools.partial(SpaHandler, directory=str(ROOT))
    http.server.ThreadingHTTPServer(("127.0.0.1", port), handler).serve_forever()
