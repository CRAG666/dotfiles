#!/usr/bin/env -S python3 -I
"""Save a proxy login in a Zen profile: zen_proxy_login.py <profile-dir> <host:port>, user and password lines on stdin."""

import ctypes
import json
import os
import sys
import time
import uuid
from base64 import b64encode
from pathlib import Path


class SECItem(ctypes.Structure):
    _fields_ = [
        ("type", ctypes.c_uint),
        ("data", ctypes.c_void_p),
        ("len", ctypes.c_uint),
    ]


class Nss:
    def __init__(self, profile: Path) -> None:
        self.lib = ctypes.CDLL("libnss3.so")
        self.lib.PR_ErrorToName.restype = ctypes.c_char_p
        self.lib.PK11_GetInternalKeySlot.restype = ctypes.c_void_p
        self.lib.PK11_NeedUserInit.argtypes = [ctypes.c_void_p]
        self.lib.PK11_InitPin.argtypes = [
            ctypes.c_void_p,
            ctypes.c_char_p,
            ctypes.c_char_p,
        ]
        self.lib.PK11SDR_Encrypt.argtypes = [ctypes.POINTER(SECItem)] * 3 + [
            ctypes.c_void_p
        ]
        self.check(self.lib.NSS_InitReadWrite(f"sql:{profile}".encode()))
        slot = self.lib.PK11_GetInternalKeySlot()
        # A profile Zen has never opened has no key database password yet
        if self.lib.PK11_NeedUserInit(slot):
            self.check(self.lib.PK11_InitPin(slot, None, None))

    def check(self, status: int) -> None:
        if status != 0:
            raise RuntimeError(
                f"NSS: {self.lib.PR_ErrorToName(self.lib.PORT_GetError()).decode()}"
            )

    def encrypt(self, text: str) -> str:
        plain = ctypes.create_string_buffer(text.encode())
        cipher = SECItem()
        item = SECItem(0, ctypes.addressof(plain), len(plain) - 1)
        self.check(self.lib.PK11SDR_Encrypt(SECItem(), item, cipher, None))
        return b64encode(ctypes.string_at(cipher.data, cipher.len)).decode()


def main() -> None:
    profile = Path(sys.argv[1])
    origin = f"moz-proxy://{sys.argv[2]}"
    user, password = sys.stdin.read().splitlines()
    nss = Nss(profile)
    now = int(time.time() * 1000)
    path = profile / "logins.json"
    store = (
        json.loads(path.read_text())
        if path.exists()
        else {"nextId": 1, "logins": [], "version": 3}
    )
    store["logins"] = [
        login for login in store["logins"] if login.get("hostname") != origin
    ]
    store["logins"].append(
        {
            "id": store["nextId"],
            "hostname": origin,
            # The proxy sends realm=""..."", which Zen reads as empty and replaces with the origin
            "httpRealm": origin,
            "formSubmitURL": None,
            "usernameField": "",
            "passwordField": "",
            "encryptedUsername": nss.encrypt(user),
            "encryptedPassword": nss.encrypt(password),
            "guid": f"{{{uuid.uuid4()}}}",
            "encType": 1,
            "timeCreated": now,
            "timeLastUsed": now,
            "timePasswordChanged": now,
            "timesUsed": 1,
        }
    )
    store["nextId"] += 1
    partial = path.with_suffix(".json.partial")
    partial.touch(mode=0o600)
    partial.write_text(json.dumps(store))
    os.replace(partial, path)


main()
