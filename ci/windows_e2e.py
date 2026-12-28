import ctypes
import json
import os
import shutil
import subprocess
import sys
import threading
import time
from collections import namedtuple
from ctypes import wintypes
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from comtypes import COMError
from PIL import ImageGrab
from uiautomation.uiautomation import _AutomationClient

user = ctypes.windll.user32
user.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
CI = Path(__file__).parent.resolve()
APP = Path(os.environ["LOCALAPPDATA"]) / "Programs/Teknikal Dive/TeknikalDive.exe"
OUT = Path(os.environ["RUNNER_TEMP"]) / "dive-e2e"
SETTINGS = Path(os.environ["APPDATA"]) / "Teknikal Dive/settings.json"
CLEAN = {"PATH": r"C:\Windows\System32;C:\Windows;" + str(Path(sys.executable).parent), "PYTHONUTF8": "1"}
NAME, KIND, AREA, DESCENDANTS = 30005, 30003, 30001, 4
EDIT, CHECKBOX = 50004, 50002
reader = _AutomationClient.instance().IUIAutomation
Control = namedtuple("Control", "name kind left top right bottom")
checks = []


def check(name, passed, seen=""):
    checks.append(passed)
    print(f"{'PASS' if passed else 'FAIL'}: {name} {seen}".strip(), flush=True)


def until(ready, seconds=20):
    end = time.time() + seconds
    while time.time() < end:
        if found := ready():
            return found
        time.sleep(0.2)
    return None


def picture(name):
    ImageGrab.grab(all_screens=True).save(OUT / f"{name}.png")


def bar():
    window = user.FindWindowW("TeknikalDive", "Teknikal Dive Bar")
    area = wintypes.RECT()
    user.GetWindowRect(window, ctypes.byref(area))
    return window, area


def control(found):
    area = found.CachedBoundingRectangle
    return Control(found.CachedName or "", found.CachedControlType, area.left, area.top, area.right, area.bottom)


def controls(window):
    wanted = reader.CreateCacheRequest()
    for each in (NAME, KIND, AREA):
        wanted.AddProperty(each)
    try:
        found = reader.ElementFromHandle(window).FindAllBuildCache(DESCENDANTS, reader.CreateTrueCondition(), wanted)
        return [control(found.GetElement(index)) for index in range(found.Length)]
    except COMError:
        return []


def names(window):
    return [each.name for each in controls(window) if each.name]


def bar_text():
    return " | ".join(names(bar()[0]))


def says(words, seconds=15):
    return until(lambda: words in bar_text(), seconds) is not None


def cursor():
    point = wintypes.POINT()
    user.GetCursorPos(ctypes.byref(point))
    return point.x, point.y


def mouse(flags):
    user.mouse_event(flags, 0, 0, 0, 0)
    time.sleep(0.05)


def click(x, y):
    user.SetCursorPos(x, y)
    time.sleep(0.1)
    mouse(2)
    mouse(4)
    time.sleep(0.4)


def press(control):
    click((control.left + control.right) // 2, (control.top + control.bottom) // 2)


def press_in_bar(name):
    found = until(lambda: [each for each in controls(bar()[0]) if each.name.startswith(name)], 5)
    if found:
        press(found[0])
    else:
        check(f"the bar has {name}", False, bar_text())


def drag(start, moved):
    _, before = bar()
    x, y = before.left + start[0], before.top + start[1]
    user.SetCursorPos(x, y)
    time.sleep(0.1)
    mouse(2)
    for step in range(1, 11):
        user.SetCursorPos(x + moved[0] * step // 10, y + moved[1] * step // 10)
        user.mouse_event(1, 0, 0, 0, 0)
        time.sleep(0.03)
    mouse(4)
    time.sleep(0.4)
    _, after = bar()
    return after.left - before.left, after.top - before.top


def keys(*codes):
    for code in codes:
        user.keybd_event(code, 0, 0, 0)
    time.sleep(0.05)
    for code in reversed(codes):
        user.keybd_event(code, 0, 2, 0)
    time.sleep(0.15)


def settings(**changes):
    SETTINGS.parent.mkdir(parents=True, exist_ok=True)
    kept = json.loads(SETTINGS.read_text("utf-8")) if SETTINGS.exists() else {}
    SETTINGS.write_text(json.dumps(kept | changes), "utf-8")


def setting(name):
    return json.loads(SETTINGS.read_text("utf-8")).get(name)


def clear_desktop():
    for name in ("wsl", "OneDrive", "SearchHost", "StartMenuExperienceHost"):
        subprocess.run(["taskkill", "/f", "/im", f"{name}.exe"], capture_output=True)
    time.sleep(1)


def start(*arguments, **more):
    clear_desktop()
    for file in OUT.glob("*.txt"):
        file.unlink()
    return launch(*arguments, **more)


def launch(*arguments, **more):
    environment = os.environ | CLEAN | {"DIVE_OUT": str(OUT)} | more
    return subprocess.Popen([str(APP), *arguments], env=environment)


def quit_app():
    subprocess.run(["taskkill", "/f", "/t", "/im", "TeknikalDive.exe"], capture_output=True)
    subprocess.run(["taskkill", "/f", "/im", "notepad.exe"], capture_output=True)
    time.sleep(1.5)


def read(name):
    file = OUT / f"{name}.txt"
    return file.read_text("utf-8") if file.exists() else ""


def serve():
    class Quiet(SimpleHTTPRequestHandler):
        def __init__(self, *arguments):
            super().__init__(*arguments, directory=str(CI))

        def log_message(self, *_):
            pass

    server = ThreadingHTTPServer(("127.0.0.1", 8123), Quiet)
    threading.Thread(target=server.serve_forever, daemon=True).start()


def settings_window():
    window = until(lambda: user.FindWindowW("TeknikalDive", "Teknikal Dive"))
    until(lambda: user.IsWindowVisible(window), 40)
    return window


def first_run():
    start()
    window = settings_window()
    is_missing = until(lambda: "Not found on this PC" in names(window))
    picture("settings")
    check("the first run opens Settings and says Claude is missing", is_missing is not None, names(window)[:12])
    quit_app()


def asks_and_stops():
    claude = OUT / "claude.exe"
    shutil.copy(sys.argv[1], claude)
    shutil.copy(CI / "fake_claude.py", OUT / "claude")
    settings(claude=str(claude))
    before = cursor()
    start("--say", "bikin catatan, terus isi formnya")
    check("the form is filled in", until(lambda: read("form"), 45) is not None, read("done"))
    check("it asks before it presses Kirim", says("Allow"))
    time.sleep(0.6)
    picture("asking")
    check("nothing was sent yet", not read("sent"))
    check("the user's cursor is back where it was", cursor() == before, f"{before} {cursor()}")
    began = time.time()
    keys(0x1B)
    keys(0x1B)
    check("Esc twice stops it", until(lambda: read("done"), 10) is not None, f"{time.time() - began:.2f} s")
    check("Notepad has the text", "halo dari Teknikal Dive" in read("notepad") and "baris dua 日本" in read("notepad"))
    check("the form has the name", "Budi" in read("form"))
    check("Claude heard it was stopped", "The user stopped this" in read("sent"))
    check("the prompt is for Windows", "shortcuts use ctrl" in read("prompt"))
    print(read("notepad")[:900], read("page")[:1500], read("form")[:200], sep="\n")
    for name in OUT.glob("*.jpg"):
        name.rename(OUT / f"seen-{name.name}")


def bar_works():
    _, area = bar()
    keys(0x11, 0x12, 0x44)
    check("the hotkey is heard, and says a key is missing", says("Add a Groq (free) key in Settings first"))
    picture("hotkey")
    height = area.bottom - area.top
    for spot, moved in [((8, height - 12), (-60, -90)), ((36, height - 28), (40, -30)), ((230, height - 28), (30, 20))]:
        got = drag(spot, moved)
        check(f"dragging from {spot} moves the bar", got == moved, got)
    check("no button was pressed by dragging", setting("asksFirst") is True)
    kept = setting("barPlace")
    check("the place is kept", bool(kept), kept)
    _, area = bar()
    click(area.left + 230, area.bottom - 28)
    keys(0x11, 0xBB)
    check("Ctrl + makes the text bigger", until(lambda: setting("textSize") == 15, 4) is not None, setting("textSize"))
    time.sleep(0.5)
    picture("bigger")
    keys(0x11, 0xBD)
    check("Ctrl - makes it smaller", until(lambda: setting("textSize") == 13, 4) is not None, setting("textSize"))


def allow_sends():
    quit_app()
    start("--say", "isi formnya terus kirim")
    until(lambda: read("form"), 45)
    says("Allow")
    press_in_bar("Allow")
    check("Allow sends it", until(lambda: "TERKIRIM" in read("sent"), 20) is not None, read("done"))
    check("the answer is shown", says("Sudah, isinya masuk di Notepad."))
    picture("done")


def moving_holds():
    quit_app()
    settings(asksFirst=False)
    start("--say", "isi formnya terus kirim")
    until(lambda: read("prompt"), 20)
    until(lambda: says("Type", 1), 40)
    for step in range(30):
        user.mouse_event(1, 8, 4, 0, 0)
        time.sleep(0.01)
    check("moving the mouse holds it", says("You have the PC", 6))
    picture("holding")
    press_in_bar("Continue")
    check("play goes on, and without asking it sends", until(lambda: "TERKIRIM" in read("sent"), 45) is not None, read("done"))


def is_running():
    listed = subprocess.run(["tasklist", "/fi", "imagename eq TeknikalDive.exe"], capture_output=True, text=True, errors="replace")
    return "TeknikalDive.exe" in listed.stdout


def comes_back():
    quit_app()
    for turn in range(1, 5):
        subprocess.run(["taskkill", "/f", "/t", "/im", "TeknikalDive.exe"], capture_output=True)
        until(lambda: not is_running(), 10)
        launch()
        time.sleep(2)
        launch()
        check(f"restart {turn}: opening it twice shows the bar", says("Tap the mic", 25), bar_text())


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    serve()
    quit_app()
    first_run()
    asks_and_stops()
    bar_works()
    allow_sends()
    moving_holds()
    comes_back()
    quit_app()
    print(f"{sum(checks)} of {len(checks)} passed")
    sys.exit(0 if all(checks) else 1)


if __name__ == "__main__":
    main()
