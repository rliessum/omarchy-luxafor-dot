#!/usr/bin/python3
"""Packet-builder tests. No Bluetooth needed."""

import os
import re
import sys
import tempfile
import unittest
from importlib.machinery import SourceFileLoader
from pathlib import Path

HELPER = Path(__file__).resolve().parents[1] / "bin" / "luxafor-dot"
mod = SourceFileLoader("luxafor_dot", str(HELPER)).load_module()
sys.modules["luxafor_dot"] = mod


class ProtocolTests(unittest.TestCase):
    def test_parse_hex(self):
        self.assertEqual(mod.parse_color("#ff0000"), (255, 0, 0))
        self.assertEqual(mod.parse_color("00ff00"), (0, 255, 0))
        self.assertEqual(mod.parse_color("#0f0"), (0, 255, 0))

    def test_named_and_presets(self):
        self.assertEqual(mod.parse_color("red"), (239, 68, 68))
        self.assertEqual(mod.parse_color("busy"), (239, 68, 68))
        self.assertEqual(mod.parse_color("available"), (34, 197, 94))
        self.assertEqual(mod.parse_color("off"), (0, 0, 0))

    def test_invalid_color(self):
        with self.assertRaises(ValueError):
            mod.parse_color("not-a-color")

    def test_solid_packet(self):
        self.assertEqual(
            mod.packet_solid((255, 0, 0)),
            [0x01, 0xFF, 255, 0, 0, 0, 0, 0],
        )

    def test_ble_rgb_frames(self):
        red = mod.packets_for_rgb((255, 0, 0))
        self.assertEqual(red[0], [0xA1, 0xFF, 255, 0, 0])
        self.assertEqual(red[1], [0xA1, 0xFF, 255, 0, 0])
        green = mod.packets_for_rgb((0, 255, 0))
        self.assertEqual(green[0], [0xA1, 0xFF, 0, 255, 0])
        busy = mod.parse_color("busy")
        self.assertEqual(
            mod.packets_for_rgb(busy)[0],
            [0xA1, 0xFF, busy[0], busy[1], busy[2]],
        )
        self.assertEqual(mod.packets_for_rgb((0, 0, 0))[0], [0xA1, 0xFF, 0, 0, 0])

    def test_fade_and_strobe(self):
        self.assertEqual(
            mod.packet_fade((0, 255, 0), 20),
            [0x02, 0xFF, 0, 255, 0, 20, 0, 0],
        )
        self.assertEqual(
            mod.packet_strobe((0, 0, 255), 10, 3),
            [0x03, 0xFF, 0, 0, 255, 10, 0, 3],
        )

    def test_pattern_and_basic(self):
        self.assertEqual(mod.packet_pattern(3, 5), [0x06, 3, 5, 0, 0, 0, 0, 0])
        self.assertEqual(mod.packet_basic("R"), [0x00, ord("R"), 0, 0, 0, 0, 0, 0])

    def test_brightness_scale(self):
        self.assertEqual(mod.scale_rgb((200, 100, 0), 100), (200, 100, 0))
        self.assertEqual(mod.scale_rgb((200, 100, 0), 50), (100, 50, 0))
        self.assertEqual(mod.scale_rgb((10, 0, 0), 0), (0, 0, 0))

    def test_device_match(self):
        self.assertTrue(mod.looks_like_luxafor("LUX DOT AABBCC", []))
        self.assertTrue(mod.looks_like_luxafor("", [mod.SERVICE_UUID]))
        self.assertFalse(mod.looks_like_luxafor("WH-CH720N", []))

    def test_to_hex(self):
        self.assertEqual(mod.to_hex((239, 68, 68)), "#ef4444")


class GrammarTests(unittest.TestCase):
    def test_parse_address(self):
        self.assertEqual(mod.parse_address("aa-bb-cc-dd-ee-ff"), "AA:BB:CC:DD:EE:FF")
        with self.assertRaises(ValueError):
            mod.parse_address("--timeout")
        with self.assertRaises(ValueError):
            mod.parse_address("not-a-mac")

    def test_parse_color_rejects_options(self):
        with self.assertRaises(ValueError):
            mod.parse_color("-h")
        with self.assertRaises(ValueError):
            mod.parse_color("--repeat")
        with self.assertRaises(ValueError):
            mod.parse_color("not-a-color")

    def test_display_strips_markup(self):
        raw = 'LUX DOT <img src="http://127.0.0.1/x">\x1b[31m'
        cleaned = mod.display_text(raw, 64)
        self.assertNotIn("<", cleaned)
        self.assertNotIn(">", cleaned)
        self.assertNotIn("&", cleaned)
        self.assertNotIn("\x1b", cleaned)
        self.assertTrue(cleaned.startswith("LUX DOT"))


class StateSafetyTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.old = os.environ.get("XDG_STATE_HOME")
        os.environ["XDG_STATE_HOME"] = self.temp.name

    def tearDown(self):
        if self.old is None:
            os.environ.pop("XDG_STATE_HOME", None)
        else:
            os.environ["XDG_STATE_HOME"] = self.old
        self.temp.cleanup()

    def test_roundtrip_known_fields(self):
        mod.save_state({
            "address": "AA:BB:CC:DD:EE:FF",
            "name": "LUX DOT AABBCC",
            "hex": "#ef4444",
            "mode": "solid",
            "preset": "busy",
            "brightness": 80,
            "injected": "nope",
        })
        data = mod.load_state()
        self.assertEqual(data["hex"], "#ef4444")
        self.assertEqual(data["preset"], "busy")
        self.assertEqual(data["brightness"], 80)
        self.assertEqual(data["address"], "AA:BB:CC:DD:EE:FF")
        self.assertNotIn("injected", data)

    def test_load_rejects_symlink(self):
        directory = Path(self.temp.name) / "omarchy"
        directory.mkdir(parents=True)
        victim = Path(self.temp.name) / "victim.json"
        victim.write_text('{"hex":"#ffffff","name":"from-symlink"}', encoding="utf-8")
        (directory / "luxafor-dot.json").symlink_to(victim)
        with self.assertRaises(PermissionError):
            mod.load_state()

    def test_load_rejects_oversize(self):
        directory = Path(self.temp.name) / "omarchy"
        directory.mkdir(parents=True)
        (directory / "luxafor-dot.json").write_bytes(b"{" + b"\"a\":" * 3000 + b"1}")
        with self.assertRaises(PermissionError):
            mod.load_state()

    def test_load_rejects_fifo(self):
        directory = Path(self.temp.name) / "omarchy"
        directory.mkdir(parents=True)
        os.mkfifo(directory / "luxafor-dot.json")
        with self.assertRaises(PermissionError):
            mod.load_state()

    def test_load_rejects_directory_symlink(self):
        real = Path(self.temp.name) / "other"
        real.mkdir()
        (Path(self.temp.name) / "omarchy").symlink_to(real)
        with self.assertRaises(PermissionError):
            mod.load_state()

    def test_save_does_not_follow_fixed_tmp_symlink(self):
        directory = Path(self.temp.name) / "omarchy"
        directory.mkdir(parents=True)
        victim = Path(self.temp.name) / "victim"
        victim.write_text("keep\n", encoding="utf-8")
        (directory / "luxafor-dot.json.tmp").symlink_to(victim)
        mod.save_state({"hex": "#22c55e", "name": "LUX DOT"})
        self.assertEqual(victim.read_text(encoding="utf-8"), "keep\n")
        loaded = mod.load_state()
        self.assertEqual(loaded.get("hex"), "#22c55e")

    def test_save_replaces_dest_symlink(self):
        directory = Path(self.temp.name) / "omarchy"
        directory.mkdir(parents=True)
        victim = Path(self.temp.name) / "victim"
        victim.write_text("keep\n", encoding="utf-8")
        (directory / "luxafor-dot.json").symlink_to(victim)
        mod.save_state({"hex": "#22c55e", "name": "LUX DOT"})
        self.assertEqual(victim.read_text(encoding="utf-8"), "keep\n")
        self.assertEqual(mod.load_state().get("hex"), "#22c55e")

    def test_snapshot_caps_bluez_fields(self):
        info = {
            "connected": True,
            "paired": True,
            "address": "AA:BB:CC:DD:EE:FF" + "EXTRA" * 20,
            "name": "LUX DOT " + ("A" * 200) + '<img src="http://127.0.0.1/x">\x1b[31m',
        }
        payload = mod.snapshot(info, {}, "x" * 1000)
        self.assertLessEqual(len(payload["name"]), mod.MAX_NAME)
        self.assertLessEqual(len(payload["address"]), mod.MAX_ADDRESS)
        self.assertLessEqual(len(payload["error"]), mod.MAX_ERROR)
        self.assertNotIn("\x1b", payload["name"])
        self.assertNotIn("<", payload["name"])
        self.assertNotIn(">", payload["name"])


class QmlSafetyTests(unittest.TestCase):
    def test_text_sinks_are_plain(self):
        panel = (Path(__file__).resolve().parents[1] / "Panel.qml").read_text(encoding="utf-8")
        texts = panel.count("Text {")
        plains = panel.count("textFormat: Text.PlainText")
        self.assertGreater(texts, 0)
        self.assertEqual(texts, plains)
        self.assertIn("Model.displayName(light.status)", panel)
        self.assertIn("Model.plainText(light.error, 240)", panel)
        self.assertIn("Model.coerceColorArg", panel)

    def test_service_has_no_stdio_collector(self):
        service = (Path(__file__).resolve().parents[1] / "Service.qml").read_text(encoding="utf-8")
        self.assertNotIn("StdioCollector", service)
        self.assertIn("SplitParser", service)
        self.assertIn('splitMarker: ""', service)
        self.assertIn("/usr/bin/python3", service)
        self.assertIn('"-I"', service)

    def test_tree_does_not_name_package_installs(self):
        root = Path(__file__).resolve().parents[1]
        pattern = re.compile(
            r"omarchy\s+pkg\s+(?:add|drop|remove|update)"
            r"|(?:pacman|paru|yay|apt-get|apt|dnf|zypper|apk)\s+(?:-[A-Za-z]*[SRU]|install|remove|upgrade|add|del)"
            r"|(?:pip3?|pipx)\s+install"
            r"|python[23]?(?:\.[0-9]+)?\s+-m\s+pip\s+install"
            r"|(?:npm|pnpm|yarn|bun)\s+(?:install|add)"
            r"|cargo\s+install|go\s+install|gem\s+install|brew\s+(?:install|uninstall|upgrade)",
            re.I,
        )
        hits = []
        for path in root.rglob("*"):
            if not path.is_file() or path.suffix in {".png", ".svg"} or path.name == "GE":
                continue
            text = path.read_text(encoding="utf-8", errors="replace")
            for i, line in enumerate(text.splitlines(), 1):
                if pattern.search(line):
                    hits.append(f"{path.relative_to(root)}:{i}:{line.strip()}")
        self.assertEqual(hits, [])


if __name__ == "__main__":
    unittest.main()
