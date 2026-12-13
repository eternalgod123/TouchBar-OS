#!/usr/bin/env python3
import json
import os
import subprocess
import time
import urllib.request

BASE = os.environ.get("STUDIO_TEST_BASE", "http://127.0.0.1:7187")


def request(path):
    with urllib.request.urlopen(BASE + path, timeout=5) as response:
        return response.status, response.read()


status, raw = request("/api/state")
state = json.loads(raw)
assert status == 200
assert isinstance(state["persistent"], list)
assert set(state["capsules"]) == {"nowPlaying", "appActivity"}
assert all(isinstance(value, bool) for value in state["capsules"].values())
assert isinstance(state.get("layout"), list) and state["layout"]
assert {entry["id"] for entry in state["layout"]} >= {"capsule-primary", "capsule-secondary"}

status, raw = request("/api/apps")
apps = json.loads(raw)
assert status == 200 and len(apps) >= 20

status, raw = request("/api/capsules/state")
capsules = json.loads(raw)
assert status == 200
assert capsules["plugin"]["id"] == "local.touchisland.dynamic-capsules"
assert capsules["plugin"]["entryPoint"] == "CapsulePluginController"
assert capsules["running"] and capsules["sourcesRunning"]
assert len(capsules["slots"]) == 2
assert capsules["recentEvents"]
assert capsules["state"]["microphone"]["activeMode"] in (
    "standard", "wideSpectrum", "voiceIsolation", "unknown"
)
for slot in capsules["slots"]:
    assert slot["slot"] in ("primary", "secondary")
    assert slot["kind"] in (
        "empty", "media", "activity", "critical_hardware", "secondary_hardware"
    )

for _ in range(24):
    touchbar = capsules.get("touchBar", {})
    if (touchbar.get("connected") and touchbar.get("sessionID") == capsules["sessionID"]
            and int(touchbar.get("revision", -1)) == int(capsules["revision"])):
        break
    time.sleep(0.25)
    status, raw = request("/api/capsules/state")
    capsules = json.loads(raw)
else:
    raise AssertionError("The real MTMR engine did not acknowledge the plugin revision")
assert len(touchbar.get("slots", [])) == 2

status, raw = request("/api/capsules/events?after=0")
events = json.loads(raw)
assert status == 200 and events["events"]
for event in events["events"]:
    assert event["id"] and event["event"] and event["detail"]
    assert len(event["before"]) == 2 and len(event["after"]) == 2

status, page = request("/")
text = page.decode()
assert status == 200
for label in (
    "实时双胶囊", "来源 · 状态 · 权重 · 分配结果", "实时 JSON 状态流",
    "主 TOUCH BAR", "动态双胶囊", "保存、应用并重启 MTMR", "震动强度", "点击音效"
):
    assert label in text

root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
editor_pattern = root + "/dist/TouchBar OS.app/Contents/MacOS/TouchBar OS"
engine_pattern = root + "/dist/TouchBar OS.app/Contents/Resources/MTMR Enhanced.app/Contents/MacOS/MTMR"
editor_pid = subprocess.check_output(["pgrep", "-f", editor_pattern], text=True).split()
engine_pid = subprocess.check_output(["pgrep", "-f", engine_pattern], text=True).split()
assert editor_pid and engine_pid

print(json.dumps({
    "editorPid": editor_pid[0],
    "enginePid": engine_pid[0],
    "apps": len(apps),
    "plugin": capsules["plugin"]["id"],
    "revision": capsules["revision"],
    "sourcesRunning": capsules["sourcesRunning"],
    "slots": [{"slot": s["slot"], "kind": s["kind"], "priority": s["priority"]}
              for s in capsules["slots"]],
    "eventsRead": len(events["events"]),
    "originalDockControls": True,
}, ensure_ascii=False, indent=2))
