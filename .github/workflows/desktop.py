"""Lets an old version of the app update itself on Linux or Windows, by keyboard and with a real server.

Usage: desktop.py <folder of the old version> <folder of the new version> <archive of the new version>
"""
import filecmp, functools, http.server, json, os, pathlib, secrets, shutil, subprocess, sys, threading, time, urllib.request

import psutil
from PIL import ImageGrab

OLD, NEW, ARCHIVE = (pathlib.Path(a).resolve() for a in sys.argv[1:])
APP = OLD / ("burn_rate_app.exe" if sys.platform == "win32" else "burn_rate_app")
KEY = secrets.token_hex(32)
WORK = pathlib.Path("desktop-test").resolve()


if sys.platform == "win32":
    import pyautogui

    press_key, click = pyautogui.press, pyautogui.click
    write = functools.partial(pyautogui.write, interval=0.03)
else:

    def xdotool(*arguments):
        subprocess.run(["xdotool", *map(str, arguments)], check=True)

    press_key = lambda key: xdotool("key", {"tab": "Tab", "enter": "Return"}[key])
    click = lambda x, y: xdotool("mousemove", x, y, "click", 1)
    write = lambda text: xdotool("type", "--delay", 30, text)


def picture(name):
    ImageGrab.grab().save(WORK / f"{name}.png")


def wait_until(what, seconds, check):
    end = time.time() + seconds
    while not check():
        if time.time() > end:
            picture("failed")
            sys.exit(f"Did not happen within {seconds} s: {what}")
        time.sleep(0.5)
    print("ok:", what, flush=True)


def press(*keys):
    for key in keys:
        press_key(key)
        time.sleep(0.3)


def server_is_up():
    try:
        return urllib.request.urlopen("http://127.0.0.1:8080/health", timeout=2).status == 200
    except OSError:
        return False


def running():
    """The ids of the processes that run the app from the folder of the old version."""
    found = set()
    for process in psutil.process_iter(["exe"]):
        if process.info["exe"] and pathlib.Path(process.info["exe"]) == APP:
            found.add(process.pid)
    return found


def is_updated():
    files = [f.relative_to(NEW) for f in NEW.rglob("*") if f.is_file()]
    return all((OLD / f).is_file() and filecmp.cmp(NEW / f, OLD / f, shallow=False) for f in files)


WORK.mkdir()
log = open(WORK / "server.log", "w+")
server = subprocess.Popen(
    [shutil.which("dart"), "run", "bin/server.dart"],
    cwd="burn-rate-api",
    env={**os.environ, "BURN_RATE_API_KEY": KEY, "BURN_RATE_DB": str(WORK / "test.db")},
    stdout=log,
    stderr=log,
)
# What GitHub would answer for the newest release
asset = {"name": ARCHIVE.name, "browser_download_url": f"http://127.0.0.1:8000/{ARCHIVE.name}"}
(WORK / "latest.json").write_text(json.dumps({"tag_name": "v99.0.0", "html_url": "http://127.0.0.1:8000", "assets": [asset]}))
shutil.copy(ARCHIVE, WORK)
files = functools.partial(http.server.SimpleHTTPRequestHandler, directory=WORK)
feed = http.server.ThreadingHTTPServer(("127.0.0.1", 8000), files)
threading.Thread(target=feed.serve_forever, daemon=True).start()

try:
    wait_until("the server runs", 180, server_is_up)
    (OLD / "notes.txt").write_text("not from the app")
    first = subprocess.Popen([APP]).pid
    time.sleep(10)
    width, height = ImageGrab.grab().size
    click(width // 2, height * 2 // 3)
    press("tab")
    write("http://127.0.0.1:8080")
    press("tab")
    write(KEY)
    picture("connect")
    press("enter")
    wait_until("the app syncs", 30, lambda: "/api/v1/snapshot" in (WORK / "server.log").read_text())
    time.sleep(3)
    picture("offer")
    # Past the filter and the settings. The arrows can't be used without transactions.
    press("tab", "tab", "tab", "enter")
    wait_until("the new version is in the old one's folder", 90, is_updated)
    wait_until("it runs from there, and the old one has ended", 30, lambda: running() and first not in running())
    wait_until("nothing is left of the update", 30, lambda: not (OLD / ".update").exists())
    time.sleep(8)
    picture("updated")
    assert running(), "The new version has ended"
    assert (OLD / "notes.txt").read_text() == "not from the app"
finally:
    for pid in running():
        psutil.Process(pid).kill()
    for process in [*psutil.Process(server.pid).children(recursive=True), server]:
        process.kill()
    print((WORK / "server.log").read_text())
