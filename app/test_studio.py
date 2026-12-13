import copy
import unittest
from server import layout_id, update_capsules, update_layout


class CapsuleLayoutTests(unittest.TestCase):
    def setUp(self):
        self.base = [
            {"type": "group", "items": [{"type": "dock", "apps": ["one"]}]},
            {"type": "dock", "align": "left"},
            {"type": "timeButton", "align": "right"},
        ]

    def layout(self, now_playing, app_activity):
        items = copy.deepcopy(self.base)
        update_capsules(items, {"nowPlaying": now_playing, "appActivity": app_activity})
        return [item["type"] for item in items]

    def test_both_capsules_surround_main_dock(self):
        self.assertEqual(
            self.layout(True, True),
            ["group", "nowPlayingActivity", "dock", "appActivity", "timeButton"],
        )

    def test_media_only(self):
        self.assertEqual(
            self.layout(True, False),
            ["group", "nowPlayingActivity", "dock", "timeButton"],
        )

    def test_app_only(self):
        self.assertEqual(
            self.layout(False, True),
            ["group", "dock", "appActivity", "timeButton"],
        )

    def test_disabled(self):
        self.assertEqual(self.layout(False, False), ["group", "dock", "timeButton"])

    def test_replacing_capsules_does_not_duplicate_them(self):
        items = copy.deepcopy(self.base)
        enabled = {"nowPlaying": True, "appActivity": True}
        update_capsules(items, enabled)
        update_capsules(items, enabled)
        self.assertEqual([item["type"] for item in items].count("nowPlayingActivity"), 1)
        self.assertEqual([item["type"] for item in items].count("appActivity"), 1)

    def test_existing_capsule_region_survives_saving(self):
        items = copy.deepcopy(self.base)
        update_capsules(items, {"nowPlaying": True, "appActivity": True})
        primary = next(item for item in items if item["type"] == "nowPlayingActivity")
        primary["align"] = "right"
        primary["width"] = 86
        update_capsules(items, {"nowPlaying": True, "appActivity": True})
        primary = next(item for item in items if item["type"] == "nowPlayingActivity")
        self.assertEqual(primary["align"], "right")
        self.assertEqual(primary["width"], 86)
        self.assertEqual(primary["studioID"], "capsule-primary")

    def test_layout_reorders_every_root_item_and_applies_limits(self):
        items = copy.deepcopy(self.base)
        update_capsules(items, {"nowPlaying": True, "appActivity": True})
        layout = [{"id": layout_id(item, index), "type": item["type"],
                   "align": item.get("align", "center"), "width": item.get("width")}
                  for index, item in enumerate(items)]
        primary = next(entry for entry in layout if entry["type"] == "nowPlayingActivity")
        primary["align"] = "right"
        primary["width"] = 96
        layout.remove(primary)
        layout.append(primary)
        dock = next(entry for entry in layout if entry["type"] == "dock")
        dock["width"] = 320
        update_layout(items, layout)
        self.assertEqual(items[-1]["type"], "nowPlayingActivity")
        self.assertEqual(items[-1]["align"], "right")
        self.assertEqual(items[-1]["width"], 96)
        self.assertEqual(next(item for item in items if item["type"] == "dock")["width"], 320)

    def test_auto_width_removes_only_the_width_field(self):
        items = copy.deepcopy(self.base)
        items[1]["width"] = 200
        items[1]["customSetting"] = "preserved"
        entry = {"id": layout_id(items[1], 1), "align": "center", "width": None}
        update_layout(items, [entry])
        item = next(item for item in items if item.get("customSetting") == "preserved")
        self.assertNotIn("width", item)
        self.assertEqual(item["customSetting"], "preserved")
        self.assertEqual(item["align"], "center")


if __name__ == "__main__":
    unittest.main()
