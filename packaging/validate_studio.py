#!/usr/bin/env python3
import hashlib
import json
import os
import subprocess
import urllib.request

BASE = "http://127.0.0.1:7187"
ITEMS = os.path.expanduser("~/Library/Application Support/MTMR/items.json")


def request(path, payload=None):
    data = None if payload is None else json.dumps(payload).encode()
    req = urllib.request.Request(BASE + path, data=data, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=10) as response:
        return response.status, response.read()


status, raw = request("/api/state")
state = json.loads(raw)
assert status == 200
assert state["capsules"] == {"nowPlaying": True, "appActivity": True}

status, raw = request("/api/apps")
apps = json.loads(raw)
assert status == 200 and len(apps) >= 50
icon_app = next(app for app in apps if app["hasIcon"])
status, icon = request("/icon/" + icon_app["bundleId"] + ".png")
assert status == 200 and icon.startswith(b"\x89PNG")

status, page = request("/")
assert status == 200
for text in ("震动强度", "点击音效", "活动胶囊", "保存并应用"):
    assert text in page.decode()

before_pid = subprocess.check_output(["pgrep", "-x", "MTMR"], text=True).strip()
before_items = hashlib.sha256(open(ITEMS, "rb").read()).hexdigest()
feedback = state["feedback"]
payload = {
    "persistent": state["persistent"],
    "haptic": feedback["haptic"],
    "hapticStrength": feedback["hapticStrength"],
    "sound": feedback["sound"],
    "soundName": feedback["soundName"],
    "soundVolume": feedback["soundVolume"],
    "nowPlaying": state["capsules"]["nowPlaying"],
    "appActivity": state["capsules"]["appActivity"],
}
status, raw = request("/api/save", payload)
saved = json.loads(raw)
assert status == 200 and saved["ok"] and not saved["restarted"]
after_pid = subprocess.check_output(["pgrep", "-x", "MTMR"], text=True).strip()
after_items = hashlib.sha256(open(ITEMS, "rb").read()).hexdigest()
assert before_pid == after_pid
assert before_items == after_items
assert saved["state"]["feedback"] == feedback
assert saved["state"]["persistent"] == state["persistent"]

status, raw = request("/api/preview-sound", {"soundName": "Tink", "soundVolume": 0})
assert status == 200 and json.loads(raw)["ok"]

print(json.dumps({
    "apps": len(apps),
    "icon": icon_app["name"],
    "saveWithoutRestart": True,
    "enginePid": after_pid,
    "feedback": feedback,
    "capsules": state["capsules"],
}, ensure_ascii=False, indent=2))
