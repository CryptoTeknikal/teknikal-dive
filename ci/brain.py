#!/usr/bin/env python3
from http.server import BaseHTTPRequestHandler, HTTPServer


class Brain(BaseHTTPRequestHandler):
    def do_GET(self):
        signed_in = "aw_session=ci-token" in self.headers.get("Cookie", "")
        self.send_response(200 if signed_in and self.path == "/api/brain" else 401)
        self.end_headers()
        if signed_in:
            self.wfile.write("## Who\nBudi, likes tea\n".encode())


HTTPServer(("127.0.0.1", 8124), Brain).serve_forever()
