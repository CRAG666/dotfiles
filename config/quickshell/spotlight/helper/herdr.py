"""Herdr through its desktop app (`herdr-app`: spaces, tabs, panes) and its
core (`hc`: the terminals' programs, screens and input)."""

import json
import subprocess
import sys

from paths import HOME

APP = str(HOME / ".local/bin/herdr-app")
CORE = str(HOME / ".local/bin/herdr-core")


def output(*argv: str) -> str:
    done = subprocess.run(argv, check=False, capture_output=True, text=True)
    if done.returncode:
        sys.exit(done.stderr.strip() or done.stdout.strip() or f"{argv[0]} failed")
    return done.stdout


# the window's spaces, tabs and panes, and each live terminal's program and
# folder by address; empty while the window is closed. Both lists are asked for
# at once, as the view polls them every 2 s
def herdr_snapshot() -> dict:
    # a missing core matters only while the window is open, as before
    try:
        core = subprocess.Popen(
            [CORE, "ls", "--json"],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
    except FileNotFoundError:
        core = None
    try:
        app = subprocess.run([APP, "ls"], check=False, capture_output=True, text=True)
    finally:
        listed, problem = core.communicate() if core else ("", f"{CORE} not found")
    if app.returncode:
        return {"spaces": [], "terminals": {}, "open": False}
    if core is None or core.returncode:
        sys.exit(problem.strip() or listed.strip() or f"{CORE} failed")
    return {
        "spaces": json.loads(app.stdout)["spaces"],
        "terminals": {
            terminal["address"]: terminal
            for terminal in json.loads(listed)["terminals"]
        },
        "open": True,
    }


def herdr_do(command: str, args: str = "{}") -> None:
    reply = json.loads(output(APP, "do", command, args))
    if "error" in reply:
        sys.exit(f"herdr: {reply['error']}")


def herdr_read(terminal: str) -> str:
    return "\n".join(output(CORE, "read", terminal).rstrip().splitlines()[-40:])


def herdr_send(terminal: str, text: str) -> None:
    output(CORE, "send", terminal, text)


def herdr_keys(terminal: str, keys: str) -> None:
    output(CORE, "keys", terminal, *keys.split())
