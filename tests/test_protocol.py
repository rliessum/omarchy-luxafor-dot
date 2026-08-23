#!/usr/bin/python3
"""Packet-builder tests. No Bluetooth needed."""

import sys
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
        self.assertTrue(mod.looks_like_luxafor("LUX DOT 52A1BE", []))
        self.assertTrue(mod.looks_like_luxafor("", [mod.SERVICE_UUID]))
        self.assertFalse(mod.looks_like_luxafor("WH-CH720N", []))

    def test_to_hex(self):
        self.assertEqual(mod.to_hex((239, 68, 68)), "#ef4444")


if __name__ == "__main__":
    unittest.main()
