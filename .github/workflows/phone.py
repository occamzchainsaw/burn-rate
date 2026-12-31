"""Tries the app on an emulated phone: the update from inside the app, the tile, the pop-up and the sync.

Usage: phone.py <folder with old.apk and BurnRate.apk> <version of BurnRate.apk>
"""
import json, os, re, secrets, subprocess, sys, time, urllib.request
import xml.etree.ElementTree as ET

FILES, VERSION = sys.argv[1:]
PACKAGE = "io.github.occamzchainsaw.burnrate"
TILE = f"{PACKAGE}/.QuickAddTile"
KEY = secrets.token_hex(32)
SERVER = "http://127.0.0.1:8080"
# The lines of the phone's log that say something about a failure
LOGGED = r"burnrate|burn-rate|INSTALL_|PackageInstaller|InstallInstalling|START u0|AndroidRuntime: [^>US]|WM-|flutter"


def run(*command):
    return subprocess.run(command, check=True, capture_output=True).stdout


def shell(*command):
    return run("adb", "shell", *command).decode()


def picture(name):
    with open(f"pictures/{name}.png", "wb") as f:
        f.write(run("adb", "exec-out", "screencap", "-p"))


def screen():
    """What is on the screen: (text, app, x, y, whether it is a text field) for each element."""
    try:
        shell("uiautomator", "dump", "/sdcard/ui.xml")
        nodes = ET.fromstring(run("adb", "exec-out", "cat", "/sdcard/ui.xml")).iter("node")
    except (subprocess.CalledProcessError, ET.ParseError):
        return []  # Something is still moving.
    found = []
    for node in nodes:
        x1, y1, x2, y2 = map(int, re.findall(r"-?\d+", node.get("bounds")))
        text = node.get("text") or node.get("content-desc") or ""
        is_field = node.get("class").endswith("EditText")
        found.append((text.replace("\xa0", " "), node.get("package"), (x1 + x2) // 2, (y1 + y2) // 2, is_field))
    return found


def fail(message):
    picture("failed")
    print(message, "On the screen:", *map(repr, screen()), sep="\n")
    print("From the phone's log:")
    log = run("adb", "logcat", "-d").decode(errors="replace").splitlines()
    print(*[line for line in log if re.search(LOGGED, line)][-60:], sep="\n", flush=True)
    sys.exit(message)


def wait_for(pattern, seconds=30, app=PACKAGE):
    """Where an element is that has a line like this. Flutter puts texts that belong together into one element."""
    end = time.time() + seconds
    while True:
        elements = screen()
        for text, package, x, y, _ in elements:
            if re.search(pattern, text, re.MULTILINE) and package.endswith(app):
                return x, y
        if time.time() > end:
            fail(f"Not on the screen: {pattern}")
        time.sleep(1)


def tap(pattern, **how):
    x, y = wait_for(pattern, **how)
    shell("input", "tap", str(x), str(y))
    time.sleep(1)


def wait_until(what, seconds, check):
    end = time.time() + seconds
    while not check():
        if time.time() > end:
            fail(f"Did not happen within {seconds} s: {what}")
        time.sleep(1)
    print("ok:", what, flush=True)


def api(method, path, body=None):
    request = urllib.request.Request(
        f"{SERVER}/api/v1/{path}",
        method=method,
        data=None if body is None else json.dumps(body).encode(),
        headers={"authorization": f"Bearer {KEY}", "content-type": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=10) as response:
        return json.load(response)


def amounts():
    return sorted(t["amount"] for t in api("GET", "transactions"))


def server_is_up():
    try:
        return urllib.request.urlopen(f"{SERVER}/health", timeout=2).status == 200
    except OSError:
        return False


def top():
    return "".join(re.findall(r"topResumedActivity=.*", shell("dumpsys", "activity", "activities")))


def open_app():
    shell("am", "start", "-n", f"{PACKAGE}/.MainActivity")


def add_from_tile(keys, name=None):
    """Adds a transaction with the tile while the app itself is closed."""
    shell("input", "keyevent", "HOME")
    wait_until("the app is closed", 60, lambda: not shell(f"am kill {PACKAGE}; pidof {PACKAGE} || true").strip())
    if name:
        shell("cmd", "statusbar", "expand-settings")
        time.sleep(3)
        picture("tile")
    shell("cmd", "statusbar", "click-tile", TILE)
    wait_until("the tile opens the pop-up", 60, lambda: "QuickAddActivity" in top())
    for key in keys:
        tap(f"^{key}$", seconds=60)
    tap("^Groceries$")
    if name:
        picture(name)
    tap("^Save$")
    if name:
        picture("saved")
    wait_until("the pop-up closes and the app stays closed", 15, lambda: PACKAGE not in top())


os.makedirs("pictures", exist_ok=True)
run("docker", "run", "-d", "--name", "server", "-p", "127.0.0.1:8080:8080", "-e", f"BURN_RATE_API_KEY={KEY}", "burn-rate")
wait_until("the server runs", 30, server_is_up)
api("POST", "categories", {"name": "Groceries", "type": "expense"})

# What GitHub would answer for the newest release
with open(f"{FILES}/latest.json", "w") as f:
    apk = {"name": "BurnRate.apk", "browser_download_url": "http://127.0.0.1:8000/BurnRate.apk"}
    json.dump({"tag_name": f"v{VERSION}", "html_url": "http://127.0.0.1:8000", "assets": [apk]}, f)
feed = subprocess.Popen([sys.executable, "-m", "http.server", "8000", "--bind", "127.0.0.1", "--directory", FILES])

try:
    for port in ("8000", "8080"):
        run("adb", "reverse", f"tcp:{port}", f"tcp:{port}")
    run("adb", "logcat", "-c")
    # Otherwise a tap can miss a window that is still moving.
    for animation in ("window_animation_scale", "transition_animation_scale", "animator_duration_scale"):
        shell("settings", "put", "global", animation, "0")

    print("## First start, and an update from inside the app", flush=True)
    run("adb", "install", f"{FILES}/old.apk")
    # Android asks for this once. The switch for it is on a settings page.
    shell("appops", "set", PACKAGE, "REQUEST_INSTALL_PACKAGES", "allow")
    open_app()
    wait_for("Test and save", seconds=90)
    picture("start")
    x, y = next((x, y) for *_, x, y, is_field in screen() if is_field)
    shell("input", "tap", str(x), str(y))
    time.sleep(2)
    shell("input", "text", SERVER)
    shell("input", "keyevent", "TAB")
    shell("input", "text", KEY)
    picture("connect")
    shell("input", "keyevent", "ENTER")
    wait_for("No transactions this month")
    wait_for(f"Version {re.escape(VERSION)} is available")
    picture("update")
    tap("^Update$")
    tap("^Update$", seconds=120, app="packageinstaller")
    time.sleep(5)
    print("After the tap on Update:", *map(repr, screen()), sep="\n", flush=True)
    installed = lambda: f"versionName={VERSION}\n" in shell("dumpsys", "package", PACKAGE).replace("\r", "")
    try:
        wait_until(f"version {VERSION} is installed", 60, installed)
    except SystemExit:
        print(re.findall(r"(?:versionCode|versionName|signatures|installer\w*|initiating\w*)=.*", shell("dumpsys", "package", PACKAGE)))
        direct = subprocess.run(["adb", "install", "-r", f"{FILES}/BurnRate.apk"], capture_output=True, text=True)
        print("The same file with adb:", direct.stdout, direct.stderr, flush=True)
        raise

    print("## The tile, with the app closed", flush=True)
    shell("cmd", "statusbar", "add-tile", TILE)
    add_from_tile("23,5", name="popup")
    wait_until("the background sync sent it to the server", 120, lambda: amounts() == [2350])

    print("## Without the server", flush=True)
    run("docker", "stop", "server")
    add_from_tile("7")
    open_app()
    wait_for("Server not reachable. 1 entry waits", seconds=90)
    picture("offline")
    run("docker", "start", "server")
    wait_until("the open app syncs by itself", 120, lambda: server_is_up() and amounts() == [700, 2350])
    wait_for(r"^30,50 zł$")
    picture("month")
    shell("cmd", "uimode", "night", "yes")
    time.sleep(5)
    picture("dark")
    shell("cmd", "uimode", "night", "no")
    shell("input", "keyevent", "HOME")
    shell("input", "swipe", "540", "2000", "540", "600", "200")
    time.sleep(3)
    picture("icon")
finally:
    feed.terminate()
    with open("pictures/log.txt", "wb") as f:
        f.write(run("adb", "logcat", "-d"))
    subprocess.run(["docker", "logs", "server"])
