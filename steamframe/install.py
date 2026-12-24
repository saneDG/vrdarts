#!/usr/bin/env python3
"""Puts Frame Darts in this Steam Frame's library. Double-click it and choose Execute.

It copies the game to ~/devkit-game and asks the running Steam client to add a shortcut, using the
same local interface as Valve's SteamOS Devkit tools. To remove it: python3 install.py --uninstall
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from urllib.parse import quote_plus

GAME = "Frame_Darts"
TITLE = "Frame Darts"
RUNTIME = "SteamLinuxRuntime_4-arm64"
PROGRAMS = ("frame-darts.arm64", "launch.sh")
FILES = PROGRAMS + ("frame-darts.pck", "vrpreferences.json")

STEAM = Path.home() / ".steam"
GAMES = Path.home() / "devkit-game"


def show(text, error=False):
    print(text)
    if shutil.which("kdialog") and os.environ.get("DISPLAY", os.environ.get("WAYLAND_DISPLAY")):
        subprocess.run(["kdialog", "--title", TITLE, "--error" if error else "--msgbox", text], check=False)


def steam_is_running():
    try:
        os.kill(int((STEAM / "steam.pid").read_text()), 0)
    except (OSError, ValueError):
        return False
    return (STEAM / "steam.pipe").exists() and (STEAM / "steam.token").exists()


def ask_steam(request, seconds=20):
    """Steam answers by writing a file: `reply`, or `reply.error`."""
    with tempfile.TemporaryDirectory(prefix="frame-darts-") as folder:
        reply = Path(folder, "reply")
        failure, lock = Path(f"{reply}.error"), Path(f"{reply}.lock")
        token = (STEAM / "steam.token").read_text().strip()
        message = f"devkit-1 steam://devkit-1/{token}/{request}&response={quote_plus(str(reply))}\n"
        # Without a reader a pipe would block for ever, so open it without waiting.
        pipe = os.open(STEAM / "steam.pipe", os.O_WRONLY | os.O_NONBLOCK)
        try:
            os.write(pipe, message.encode())
        finally:
            os.close(pipe)
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            time.sleep(0.25)
            if failure.exists():
                raise RuntimeError(failure.read_text().strip() or "Steam reported an error.")
            if reply.exists() and not lock.exists():
                return
    raise RuntimeError("Steam did not answer. Turn on Developer Mode in Steam's Settings > System, then try again.")


def install(source):
    missing = [name for name in FILES if not (source / name).is_file()]
    if missing:
        raise RuntimeError(f"Missing next to install.py: {', '.join(missing)}. Extract the whole archive first.")
    GAMES.mkdir(exist_ok=True)
    fresh = GAMES / f".{GAME}.new"
    shutil.rmtree(fresh, ignore_errors=True)
    fresh.mkdir()
    for name in FILES:
        shutil.copyfile(source / name, fresh / name)
        (fresh / name).chmod(0o755 if name in PROGRAMS else 0o644)
    shutil.rmtree(GAMES / GAME, ignore_errors=True)
    fresh.rename(GAMES / GAME)
    (GAMES / f"{GAME}-argv.json").write_text(json.dumps(["./launch.sh"]))
    (GAMES / f"{GAME}-settings.json").write_text(json.dumps({"compat_tool": RUNTIME, "steam_play": "0"}))
    ask_steam(f"create-shortcut?gameid={GAME}&directory={quote_plus(str(GAMES))}")


def uninstall():
    ask_steam(f"delete-shortcut?gameid={GAME}")
    shutil.rmtree(GAMES / GAME, ignore_errors=True)
    for kind in ("argv", "settings"):
        (GAMES / f"{GAME}-{kind}.json").unlink(missing_ok=True)


def main():
    try:
        if not steam_is_running():
            raise RuntimeError("Steam isn't running. Start Steam, then run this again.")
        if "--uninstall" in sys.argv[1:]:
            uninstall()
            show(f"{TITLE} was removed.")
        else:
            install(Path(__file__).resolve().parent)
            show(f"{TITLE} is installed.\n\nFind it in your Steam library under Non-Steam.")
    except (OSError, RuntimeError) as problem:
        show(f"That didn't work: {problem}", error=True)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
