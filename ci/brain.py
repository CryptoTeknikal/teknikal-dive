#!/usr/bin/env python3
import json
import os
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

TURNS = "/tmp/dive-e2e/turns.jsonl"
ASK = "/tmp/dive-e2e/ask.json"
TOPIC = "/tmp/dive-e2e/topic.txt"
REPORTS = "/tmp/dive-e2e/reports.jsonl"
SITE = "http://localhost:8124"
answers = []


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
        if self.signed_in() and self.path == "/api/brain/asks":
            return self.answer(200, json.dumps({"orders": self.orders()}))
        if self.signed_in() and self.path.startswith("/api/brain/topics/89/7"):
            return self.answer(200, json.dumps(self.topic("wait=1" in self.path)))
        self.answer(401)

    def topic(self, waits):
        for _ in range(100 if waits else 0):
            if os.path.exists(TOPIC):
                break
            time.sleep(0.2)
        found = {"id": "89/7", "title": "Resep edit klip podcast", "agent": "F - Assistant"}
        if not os.path.exists(TOPIC):
            return {**found, "state": "working", "finished": False, "last": ""}
        with open(TOPIC) as file:
            return {**found, "state": "done", "finished": True, "last": "2", "answer": file.read(), "files": []}

    def orders(self):
        if os.path.exists(ASK):
            with open(ASK) as file:
                asked = json.load(file)
            os.remove(ASK)
            return [asked]
        if not answers:
            time.sleep(1)
        return [answers.pop()] if answers else []

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if not self.signed_in() or self.headers.get("Origin") != SITE:
            return self.answer(403)
        if self.path == "/api/brain/recall":
            return self.answer(200, f"[Notes] minum, 2026-12-27\nBudi likes jasmine, asked about {body['question']}")
        if self.path == "/api/brain/topics":
            return self.answer(200, json.dumps({"topics": [self.topic(False)]}))
        if self.path.startswith("/api/brain/asks/"):
            with open(REPORTS, "a") as file:
                file.write(json.dumps(body, sort_keys=True) + "\n")
            if body["state"] == "asking":
                answers.append({"id": self.path.split("/")[-1], "do": "answer", "question": body["question"], "yes": True})
            return self.answer(200, "{}")
        with open(TURNS, "a") as file:
            file.writelines(json.dumps(turn, sort_keys=True) + "\n" for turn in body["turns"])
        self.answer(200, "{}")


ThreadingHTTPServer(("127.0.0.1", 8124), Brain).serve_forever()
