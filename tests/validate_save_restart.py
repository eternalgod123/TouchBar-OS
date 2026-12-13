#!/usr/bin/env python3
import hashlib
import json
import os
from pathlib import Path
import subprocess
import time
import urllib.request

BASE = os.environ.get("STUDIO_TEST_BASE", "http://127.0.0.1:7187")
ROOT = Path(__file__).resolve().parent.parent
EDITOR = ROOT / "dist/TouchBar OS.app/Contents/MacOS/TouchBar OS"
ENGINE = ROOT / "dist/TouchBar OS.app/Contents/Resources/MTMR Enhanced.app/Contents/MacOS/MTMR"
INTEGRATED_ITEMS = Path.home() / "Library/Application Support/MTMR Studio Activities/items.json"
STABLE_ITEMS = Path.home() / "Library/Application Support/MTMR/items.json"


def request(path, payload=None):
    data = None if payload is None else json.dumps(payload).encode()
    req = urllib.request.Request(
        BASE + path, data=data, headers={"Content-Type": "application/json"}
    )
    with urllib.request.urlopen(req, timeout=15) as response:
        return response.status, json.loads(response.read())


def process_ids(path):
    lines = subprocess.check_output(["ps", "-axo", "pid=,command="], text=True).splitlines()
    expected = str(path)
    return [int(parts[0]) for line in lines
            if len(parts := line.strip().split(None, 1)) == 2 and parts[1] == expected]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.exists() else None


status, before = request("/api/state")
assert status == 200
assert before["capsules"] == {"nowPlaying": True, "appActivity": True}
assert {entry["id"] for entry in before["layout"]} >= {"capsule-primary", "capsule-secondary"}
editor_before = process_ids(EDITOR)
engine_before = process_ids(ENGINE)
assert len(editor_before) == 1 and engine_before
stable_before = digest(STABLE_ITEMS)
feedback = before["feedback"]
payload = {
    "persistent": before["persistent"],
    "layout": before["layout"],
    **feedback,
    "nowPlaying": before["capsules"]["nowPlaying"],
    "appActivity": before["capsules"]["appActivity"],
}
status, saved = request("/api/save", payload)
assert status == 200 and saved["ok"] and saved["restarted"], saved
assert saved["state"] == before

engine_after = []
for _ in range(60):
    engine_after = process_ids(ENGINE)
    if len(engine_after) == 1 and not set(engine_after).intersection(engine_before):
        break
    time.sleep(0.25)
assert len(engine_after) == 1 and not set(engine_after).intersection(engine_before), (engine_before, engine_after)
assert process_ids(EDITOR) == editor_before, "Studio editor must survive the engine restart"
status, after = request("/api/state")
assert status == 200 and after == before
assert digest(STABLE_ITEMS) == stable_before, "The stable MTMR preset must remain untouched"
items = json.loads(INTEGRATED_ITEMS.read_text())
assert len(items) == len(before["layout"])
for item, entry in zip(items, before["layout"]):
    assert item.get("align", "center") == entry["align"]
    if entry["width"] is None:
        assert "width" not in item
    else:
        assert item["width"] == entry["width"]

for _ in range(40):
    status, capsules = request("/api/capsules/state")
    receipt = capsules.get("touchBar", {})
    if (receipt.get("connected") and receipt.get("sessionID") == capsules["sessionID"]
            and int(receipt.get("revision", -1)) == int(capsules["revision"])):
        break
    time.sleep(0.25)
else:
    raise AssertionError("Restarted MTMR did not acknowledge the live capsule snapshot")

print(json.dumps({
    "editorPidUnchanged": editor_before[0],
    "enginePidsBefore": engine_before,
    "enginePidAfter": engine_after[0],
    "restarted": saved["restarted"],
    "layoutPreserved": after["layout"] == before["layout"],
    "persistentAppsPreserved": after["persistent"] == before["persistent"],
    "stablePresetUntouched": digest(STABLE_ITEMS) == stable_before,
    "touchBarRevision": capsules["revision"],
}, ensure_ascii=False, indent=2))
