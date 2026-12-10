"""What the system toggles and the files view show at each opening, read from
/sys, /proc and ~/Downloads in the resident helper, where Spotlight started
rfkill, pgrep, brightnessctl and find | sort | head every time."""

import os
import struct

from paths import HOME

DOWNLOADS = str(HOME / "Downloads")
# browsers' partial downloads
PARTIAL = (".part", ".crdownload")


def read(path: str) -> str:
    with open(path, encoding="utf-8") as file:
        return file.read().strip()


# type → whether a radio of it is on, neither soft nor hard blocked, as
# `rfkill -J -o TYPE,SOFT,HARD` lists them
def radios() -> dict[str, bool]:
    state: dict[str, bool] = {}
    try:
        devices = list(os.scandir("/sys/class/rfkill"))
    except FileNotFoundError:
        return state
    for device in devices:
        try:
            kind = read(f"{device.path}/type")
            on = (
                read(f"{device.path}/soft") == "0"
                and read(f"{device.path}/hard") == "0"
            )
        except OSError:
            continue  # gone since listed
        state[kind] = state.get(kind, False) or on
    return state


# "on", "auto" or "off", from the running wlsunset's arguments (as
# `pgrep -ax wlsunset` lists them): -T 5501 makes day as warm as night
def night_light() -> str:
    found = "off"
    for process in os.scandir("/proc"):
        if not process.name.isdigit():
            continue
        try:
            if read(f"{process.path}/comm") != "wlsunset":
                continue
            with open(f"{process.path}/cmdline", "rb") as file:
                arguments = file.read().rstrip(b"\0").replace(b"\0", b" ")
        except OSError:
            continue  # ended since listed
        if b"-T 5501" in arguments:
            return "on"
        found = "auto"
    return found


def single(value: float) -> float:
    return struct.unpack("f", struct.pack("f", value))[0]


# the first screen's level as `brightnessctl -m -c backlight` words it
# ("40%"): its first device, the percentage in single precision, rounded
# half away from zero
def backlight() -> list[str]:
    try:
        device = next(os.scandir("/sys/class/backlight"))
        level = int(read(f"{device.path}/brightness"))
        top = int(read(f"{device.path}/max_brightness"))
    except OSError, StopIteration, ValueError:
        return []
    percent = single(single(level / top) * 100) if top else 0.0
    return [f"{int(percent + 0.5)}%"]


def system_state() -> dict:
    return {"rfkill": radios(), "nightLight": night_light(), "backlight": backlight()}


# the newest regular file in ~/Downloads that is neither hidden nor a partial
# download: modified in ms (as find's %T@ × 1000) and path, or None
def latest_download() -> dict | None:
    newest = None
    try:
        entries = os.scandir(DOWNLOADS)
    except OSError:
        return None
    with entries:
        for entry in entries:
            if entry.name.startswith(".") or entry.name.endswith(PARTIAL):
                continue
            try:
                if not entry.is_file(follow_symlinks=False):
                    continue
                found = (entry.stat(follow_symlinks=False).st_mtime_ns, entry.path)
            except OSError:
                continue
            if newest is None or found > newest:
                newest = found
    if newest is None:
        return None
    return {"modified": newest[0] / 10**9 * 1000, "path": newest[1]}
