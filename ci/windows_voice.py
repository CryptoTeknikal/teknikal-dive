import json
import math
import os
import ssl
import struct
import threading
import time
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import uiautomation

import windows_e2e as app

HERE = Path(os.environ["RUNNER_TEMP"]) / "dive-voice"
WORDS = "isi formnya terus kirim"
VOICE = "Suara Uji"
heard = []
spoken = []
voice_keys = []


class Services(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def answer(self, body, kind="application/json"):
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        voice_keys.append(self.headers["xi-api-key"])
        self.answer(json.dumps({"voices": [{"voice_id": "uji", "name": VOICE}]}).encode())

    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        if self.headers["Host"].startswith("api.groq.com"):
            heard.append(body[body.index(b"RIFF") :])
            words = WORDS if len(heard) == 1 else ""
            return self.answer(json.dumps({"text": words, "language": "indonesian"}).encode())
        spoken.append(json.loads(body)["text"])
        tone = [int(6000 * math.sin(each * 440 * 2 * math.pi / 24000)) for each in range(24000)]
        self.answer(struct.pack(f"<{len(tone)}h", *tone), "audio/pcm")


def serve():
    server = ThreadingHTTPServer(("127.0.0.1", 443), Services)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(HERE / "services.pem")
    server.socket = context.wrap_socket(server.socket, server_side=True)
    threading.Thread(target=server.serve_forever, daemon=True).start()


def microphone():
    with wave.open(str(HERE / "spoken.wav")) as file:
        rate, speech = file.getframerate(), file.readframes(file.getnframes())
    quiet = bytes(rate * 2 * 4)
    with wave.open(str(HERE / "microphone.wav"), "wb") as file:
        file.setparams((1, 2, rate, 0, "NONE", ""))
        file.writeframes(quiet + speech + quiet)
    return len(speech) / 2 / rate


def fields(window, kind=app.EDIT):
    return sorted((each for each in app.controls(window) if each.kind == kind), key=lambda each: each.top)


def write(field, text):
    app.press(field)
    uiautomation.SendKeys(text + "{Tab}", interval=0.02)
    time.sleep(0.5)


def keys_are_kept():
    app.start()
    window = app.settings_window()
    is_ready = app.until(lambda: len(fields(window)) == 2, 40)
    app.picture("voice-settings-empty")
    if not is_ready:
        seen = [each[:2] for each in app.controls(window)]
        return app.check("the key fields are there", False, seen)
    write(fields(window)[0], "groq-key")
    app.press(fields(window, app.CHECKBOX)[0])
    has_field = app.until(lambda: len(fields(window)) == 3, 10)
    app.check("reading aloud asks for its key", has_field is not None)
    write(fields(window)[2], "eleven-key")
    app.until(lambda: "eleven-key" in voice_keys)
    time.sleep(1)
    problems = [each for each in app.names(window) if each.startswith("No list of voices")]
    app.check("the voices are fetched with the key", voice_keys[-1:] == ["eleven-key"] and not problems, problems)
    app.picture("voice-settings")
    app.check("reading aloud is on", app.setting("readsAloud") is True)
    app.quit_app()


def level(samples):
    return math.sqrt(sum(each * each for each in samples) / max(len(samples), 1))


def it_hears(length):
    claude = app.OUT / "claude.exe"
    app.shutil.copy(app.sys.argv[1], claude)
    app.shutil.copy(app.CI / "fake_claude.py", app.OUT / "claude")
    app.settings(claude=str(claude))
    capture = f"--use-file-for-fake-audio-capture={HERE / 'microphone.wav'}%noloop"
    browser = f"--use-fake-device-for-media-stream --use-fake-ui-for-media-stream {capture}"
    app.start(DIVE_BROWSER_ARGUMENTS=browser)
    app.until(lambda: app.read("prompt"), 30)
    time.sleep(1)
    app.keys(0x11, 0x12, 0x44)
    app.check("the bar shows it is hearing", app.until(lambda: "Stop listening" in app.bar_text(), 10) is not None)
    app.until(lambda: heard, 30)
    app.picture("voice-hearing")
    app.check("the speech service got a recording", bool(heard), app.bar_text() if not heard else "")
    if not heard:
        return
    (HERE / "heard.wav").write_bytes(heard[0])
    with wave.open(str(HERE / "heard.wav")) as file:
        rate, count = file.getframerate(), file.getnframes()
        samples = struct.unpack(f"<{count}h", file.readframes(count))
    seen = f"{rate} Hz, {count / rate:.2f} s of {length:.2f} s spoken, level {level(samples):.0f}"
    app.check("it is the whole sentence", rate == 16000 and length * 0.8 < count / rate < length + 2.5, seen)
    app.check("it is loud enough to be speech", level(samples) > 300, seen)
    app.check("Claude got the words", app.until(lambda: WORDS in app.read("said"), 30) is not None, app.read("said"))


def it_speaks():
    app.until(lambda: spoken, 120)
    app.check("the question is read aloud", bool(spoken) and "Kirim" in spoken[0], spoken)
    app.check("and played", not app.says("Not read aloud", 3), app.bar_text())
    app.picture("voice-asking")
    app.keys(0x1B)
    app.keys(0x1B)


def main():
    app.OUT.mkdir(parents=True, exist_ok=True)
    app.serve()
    serve()
    app.quit_app()
    keys_are_kept()
    it_hears(microphone())
    it_speaks()
    app.quit_app()
    print(f"{sum(app.checks)} of {len(app.checks)} voice checks passed")
    raise SystemExit(0 if all(app.checks) else 1)


main()
