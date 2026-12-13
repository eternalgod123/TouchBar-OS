#!/usr/bin/env python3
"""Build the portable activity-capsule preset from the owner's saved layout."""
import base64
import copy
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "reference/current-items.json"
ICONS = ROOT / "reference/current-icons"
OUTPUT = ROOT / "packaging/activity-prototype.json"

items = json.loads(SOURCE.read_text())
dock_positions = [i for i, item in enumerate(items) if item.get("type") == "dock"]
assert len(dock_positions) == 1, "Expected one main Dock"
dock_index = dock_positions[0]
left = copy.deepcopy(items[:dock_index])
dock = copy.deepcopy(items[dock_index])
right = copy.deepcopy(items[dock_index + 1:])
dock["align"] = "center"

for item in left + [dock] + right:
    image = item.get("image")
    if not image or "filePath" not in image:
        continue
    name = Path(image["filePath"]).name
    data = (ICONS / name).read_bytes()
    assert data.startswith(b"\x89PNG\r\n\x1a\n"), f"Invalid PNG: {name}"
    item["image"] = {"base64": base64.b64encode(data).decode("ascii")}

left.append({"type": "nowPlayingActivity", "align": "left", "studioID": "capsule-primary"})
right.insert(0, {"type": "appActivity", "align": "right", "studioID": "capsule-secondary"})
prototype = left + [dock] + right

assert prototype[dock_index]["type"] == "nowPlayingActivity"
assert prototype[dock_index + 1]["type"] == "dock"
assert prototype[dock_index + 2]["type"] == "appActivity"
assert sum(item["type"] == "nowPlayingActivity" for item in prototype) == 1
assert sum(item["type"] == "appActivity" for item in prototype) == 1
assert all("filePath" not in item.get("image", {}) for item in prototype)
OUTPUT.write_text(json.dumps(prototype, ensure_ascii=False, indent=2) + "\n")
print(f"Portable preset: {len(prototype)} root items; two dynamic slots / centered Dock aligned")
