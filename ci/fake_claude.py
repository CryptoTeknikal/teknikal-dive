#!/usr/bin/env python3
import base64
import json
import os
import subprocess
import sys
import time

OUT = os.environ.get("DIVE_OUT", "/tmp/dive-e2e")
IS_WINDOWS = sys.platform == "win32"


class Tool:
    def __init__(self, config):
        (server,) = json.loads(config)["mcpServers"].values()
        self.pipe = subprocess.Popen(
            [server["command"], *server["args"]], stdin=subprocess.PIPE, stdout=subprocess.PIPE, encoding="utf-8"
        )
        self.calls = 0
        self.ask("initialize", {"protocolVersion": "2025-06-18"})

    def ask(self, method, params):
        self.calls += 1
        message = {"jsonrpc": "2.0", "id": self.calls, "method": method, "params": params}
        self.pipe.stdin.write(json.dumps(message) + "\n")
        self.pipe.stdin.flush()
        return json.loads(self.pipe.stdout.readline())["result"]

    def act(self, name, steps, picture=False):
        start = time.time()
        content = self.ask("tools/call", {"name": "act", "arguments": {"steps": steps, "picture": picture}})["content"]
        with open(f"{OUT}/{name}.txt", "w") as file:
            file.write(f"{time.time() - start:.2f} s\n{content[0]['text']}\n")
        for block in content[1:]:
            with open(f"{OUT}/{name}.jpg", "wb") as file:
                file.write(base64.b64decode(block["data"]))
        return content[0]["text"]


def number(screen, *words):
    for line in screen.splitlines():
        if line.startswith("[") and all(word in line for word in words):
            return int(line[1 : line.index("]")])
    raise SystemExit(f"Nothing on the screen has {words}")


def wait_for_topic(tool):
    job = {"topic": "resep edit klip", "then": "isi formnya terus kirim"}
    with open(f"{OUT}/watch.txt", "w") as file:
        file.write(tool.ask("tools/call", {"name": "watch", "arguments": job})["content"][0]["text"])
    return "Siap, begitu resepnya jadi langsung dikerjain."


def scenario(tool, said):
    with open(f"{OUT}/said.txt", "w") as file:
        file.write(said)
    if said.startswith("kalau resepnya jadi"):
        return wait_for_topic(tool)
    if not IS_WINDOWS:
        with open(f"{OUT}/recall.txt", "w") as file:
            file.write(tool.ask("tools/call", {"name": "recall", "arguments": {"about": "teh"}})["content"][0]["text"])
    app, new = ("Notepad", "ctrl+n") if IS_WINDOWS else ("TextEdit", "cmd+n")
    write = [{"do": "open_app", "text": app}, {"do": "key", "text": new}, {"do": "wait", "text": "1"}]
    screen = tool.act(app.lower(), [*write, {"do": "type", "text": "halo dari Teknikal Dive\nbaris dua 日本"}])
    tool.act("click", [{"do": "click", "element": number(screen, "textarea")}, {"do": "type", "text": "!"}])
    if not IS_WINDOWS:
        tool.act("hotkey", [{"do": "hotkey", "text": "caps lock + j"}])
    page = tool.act("page", [{"do": "open_url", "text": "localhost:8123/page.html"}, {"do": "wait", "text": "4"}], True)
    again = [{"do": "open_url", "text": "localhost:8123/page.html"}] if IS_WINDOWS else []
    for turn in range(5):
        if "Nama" in page:
            break
        os.replace(f"{OUT}/page.txt", f"{OUT}/page-without-form-{turn}.txt")
        page = tool.act("page", [*again, {"do": "wait", "text": "2"}], True)
    form = tool.act("form", [{"do": "click", "element": number(page, "textfield", "Nama")}, {"do": "type", "text": "Budi"}])
    tool.act("sent", [{"do": "click", "element": number(form, "button", "Kirim")}])
    return f"Sudah, isinya masuk di {app}."


def main():
    if "auth" in sys.argv:
        return print(json.dumps({"loggedIn": True}))
    sys.stderr = open(f"{OUT}/errors.txt", "a", buffering=1)
    with open(f"{OUT}/prompt.txt", "w") as file:
        file.write(sys.argv[sys.argv.index("--system-prompt") + 1])
    tool = Tool(sys.argv[sys.argv.index("--mcp-config") + 1])
    for line in sys.stdin:
        message = json.loads(line)
        if message["type"] != "user":
            continue
        try:
            answer = scenario(tool, message["message"]["content"])
        except BaseException as error:
            answer = f"Gagal: {error}"
        with open(f"{OUT}/done.txt", "w") as file:
            file.write(answer)
        print(json.dumps({"type": "result", "is_error": False, "result": answer}), flush=True)


main()
