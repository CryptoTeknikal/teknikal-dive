#!/usr/bin/env python3
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

TURNS = "/tmp/dive-e2e/turns.jsonl"
SITE = "http://localhost:8124"


class Brain(BaseHTTPRequestHandler):
    def signed_in(self):
        return "aw_session=ci-token" in self.headers.get("Cookie", "")

    def answer(self, status, text=""):
        self.send_response(status)
        self.end_headers()
        self.wfile.write(text.encode())

    def do_GET(self):
        if self.signed_in() and self.path == "/api/brain":
            return self.answer(200, "## Who\nBudi, likes tea\n")
        self.answer(401)

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if not self.signed_in() or self.headers.get("Origin") != SITE:
            return self.answer(403)
        if self.path == "/api/brain/recall":
            return self.answer(200, f"[Notes] minum, 2026-12-27\nBudi likes jasmine, asked about {body['question']}")
        with open(TURNS, "a") as file:
            file.writelines(json.dumps(turn, sort_keys=True) + "\n" for turn in body["turns"])
        self.answer(200, "{}")


ThreadingHTTPServer(("127.0.0.1", 8124), Brain).serve_forever()
