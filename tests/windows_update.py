"""Runs the exported Windows game, lets it install a pretend newer version of itself, and checks that
every file was replaced and the game started again. Needs Windows. Usage: windows_update.py RELEASE_DIR"""
import functools
import hashlib
import http.server
import json
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import zipfile
from pathlib import Path


def main():
    release = Path(sys.argv[1]).resolve()
    work = Path(tempfile.mkdtemp())
    game, site = work / "game", work / "site"
    site.mkdir()
    zipfile.ZipFile(release / "frame-darts-windows.zip").extractall(game)
    # One extra byte at the end makes both files new without breaking them.
    info = json.loads((release / "update.json").read_text())
    info["version"] = "99.0.0"
    for f in info["platforms"]["windows"]:
        data = (release / f["asset"]).read_bytes() + b"\0"
        (site / f["asset"]).write_bytes(data)
        f["size"], f["sha256"] = len(data), hashlib.sha256(data).hexdigest()
    (site / "update.json").write_text(json.dumps(info))
    served = []

    class Handler(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *args):
            served.append(args)

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Handler, directory=site))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    log = work / "log.txt"
    first = subprocess.Popen([str(game / "FrameDarts.exe"), "--headless", "--xr-mode", "off", "--log-file", str(log),
                              "--", f"--update-url=http://127.0.0.1:{server.server_port}/", "--update-now"])
    try:
        code = first.wait(90)
    except subprocess.TimeoutExpired:
        first.kill()
        code = "still running"
    # The new version starts and, after five seconds, clears away the old files. The first start of a
    # new program is slow on test machines, which have no graphics card.
    begun = time.monotonic()
    while list(game.glob("*.old")) and time.monotonic() - begun < 300:
        time.sleep(1)
    print(f"waited {time.monotonic() - begun:.0f} s for the new version")
    print("first run ended with", code)
    for path in sorted(work.glob("log*")):
        print(path.name, path.read_text(errors="replace"), sep="\n")
    print(subprocess.run(["powershell", "-c", "Get-CimInstance Win32_Process -Filter \"Name='FrameDarts.exe'\" | "
                          "Select-Object -Expand CommandLine"], capture_output=True, text=True).stdout)
    print("files:", sorted(p.name for p in game.iterdir()))
    ok = code == 0
    for f in info["platforms"]["windows"]:
        same = hashlib.sha256((game / f["name"]).read_bytes()).hexdigest() == f["sha256"]
        print(f["name"], "replaced" if same else "NOT replaced")
        ok = ok and same
    running = "FrameDarts.exe" in subprocess.run(["tasklist"], capture_output=True, text=True).stdout
    print("restarted" if running else "NOT restarted")
    leftovers = list(game.glob("*.old"))
    print("old files cleared" if not leftovers else f"left behind: {leftovers}")
    subprocess.run(["taskkill", "/F", "/IM", "FrameDarts.exe"], capture_output=True)
    shutil.rmtree(work, ignore_errors=True)
    sys.exit(0 if ok and running and not leftovers else 1)


if __name__ == "__main__":
    main()
