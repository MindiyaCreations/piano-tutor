import unittest
import base64
import struct
from convert_mxl import (
    frames_to_binary,
    analyze_song,
    led_id_to_note,
    MIDI_OFFSET,
    MAX_LED_ID,
    END_MARKER
)

class TestPianoLEDConverter(unittest.TestCase):
    def test_led_id_to_note(self):
        # C1 -> LED 0 -> "C1"
        self.assertEqual(led_id_to_note(0), "C1")
        # C#1 -> LED 1 -> "C#1"
        self.assertEqual(led_id_to_note(1), "C#1")
        # B1 -> LED 11 -> "B1"
        self.assertEqual(led_id_to_note(11), "B1")
        # C2 -> LED 12 -> "C2"
        self.assertEqual(led_id_to_note(12), "C2")
        # B7 -> LED 83 -> "B7"
        self.assertEqual(led_id_to_note(83), "B7")

    def test_frames_to_binary_single_note(self):
        frames = [
            {"time_ms": 100, "led_ids": [12]},  # C2
        ]
        # time delta = 100 (0x0064)
        # LED ID = 12 (0x0C). Last note has bit 7 set: 12 | 0x80 = 140 (0x8C)
        # expected: [0x00, 0x64, 0x8C] + END_MARKER
        binary = frames_to_binary(frames)
        expected = bytes([0x00, 0x64, 0x8C]) + END_MARKER
        self.assertEqual(binary, expected)

    def test_frames_to_binary_chord(self):
        frames = [
            {"time_ms": 200, "led_ids": [12, 16, 19]},  # C2, E2, G2
        ]
        # time delta = 200 (0x00C8)
        # LED IDs:
        # 12 -> 0x0C (no bit 7 set)
        # 16 -> 0x10 (no bit 7 set)
        # 19 -> 0x13 | 0x80 = 0x93 (bit 7 set)
        # expected: [0x00, 0xC8, 0x0C, 0x10, 0x93] + END_MARKER
        binary = frames_to_binary(frames)
        expected = bytes([0x00, 0xC8, 0x0C, 0x10, 0x93]) + END_MARKER
        self.assertEqual(binary, expected)

    def test_frames_to_binary_long_gap(self):
        frames = [
            {"time_ms": 70000, "led_ids": [12]}
        ]
        # delta = 70000. 70000 > 65535.
        # It should insert an empty frame with delta 65535, note [0xFE] (meaning rest/no notes, or note 126 | 0x80)
        # Remaining delta = 70000 - 65535 = 4465 (0x1171)
        # next frame delta = 4465, note = 12 | 0x80 = 140 (0x8C)
        # Expected bytes:
        # [0xFF, 0xFF, 0xFE] (empty frame)
        # [0x11, 0x71, 0x8C] (remaining frame)
        # END_MARKER
        binary = frames_to_binary(frames)
        expected = bytes([0xFF, 0xFF, 0xFE, 0x11, 0x71, 0x8C]) + END_MARKER
        self.assertEqual(binary, expected)

    def test_analyze_song(self):
        # Frame 1: C2 (12 -> octave 1)
        # Frame 2: G4 (55 -> octave 4), C5 (60 -> octave 5)
        frames = [
            {"time_ms": 0, "led_ids": [12]},
            {"time_ms": 1000, "led_ids": [55, 60]}
        ]
        analysis = analyze_song(frames)
        self.assertEqual(analysis["octaves_used"], [1, 4, 5])
        self.assertEqual(analysis["min_octave"], 1)
        self.assertEqual(analysis["max_octave"], 5)
        self.assertEqual(analysis["num_octaves"], 3)
        self.assertEqual(analysis["duration_sec"], 1)

    def test_analyze_empty_song(self):
        analysis = analyze_song([])
        self.assertEqual(analysis["octaves_used"], [])
        self.assertEqual(analysis["min_octave"], 0)
        self.assertEqual(analysis["max_octave"], 0)
        self.assertEqual(analysis["num_octaves"], 0)
        self.assertEqual(analysis["duration_sec"], 0)

if __name__ == "__main__":
    unittest.main()
