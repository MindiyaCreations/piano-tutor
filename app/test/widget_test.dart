import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:piano_led_app/models/song.dart';
import 'package:piano_led_app/models/device_config.dart';
import 'package:piano_led_app/services/song_converter.dart';

void main() {
  group('DeviceConfig', () {
    test('calculates LED offset correctly', () {
      const config = DeviceConfig(startingOctave: 5, numOctaves: 2);
      expect(config.ledOffset, 60);
      expect(config.totalLeds, 24);
      expect(config.endOctave, 6);
    });

    test('remaps LED IDs correctly', () {
      const config = DeviceConfig(startingOctave: 3, numOctaves: 3);
      // Octave 3, note C = led_id 36, should remap to 0
      expect(config.remapLedId(36), 0);
      // Octave 5, note B = led_id 71, should remap to 35
      expect(config.remapLedId(71), 35);
      // Octave 2 (out of range) = led_id 24, should return null
      expect(config.remapLedId(24), null);
    });

    test('checks octave availability', () {
      const config = DeviceConfig(startingOctave: 2, numOctaves: 3);
      expect(config.hasOctave(2), true);
      expect(config.hasOctave(4), true);
      expect(config.hasOctave(1), false);
      expect(config.hasOctave(5), false);
    });
  });

  group('SongCompatibility', () {
    test('compatible song', () {
      const song = Song(
        id: 'test',
        name: 'Test',
        artist: 'Test',
        data: '',
        octavesUsed: [3, 4],
        minOctave: 3,
        maxOctave: 4,
        numOctaves: 2,
        durationSec: 60,
      );
      final compat = song.checkCompatibility(3, 3);
      expect(compat.isPlayable, true);
    });

    test('incompatible song', () {
      const song = Song(
        id: 'test',
        name: 'Test',
        artist: 'Test',
        data: '',
        octavesUsed: [2, 3, 4, 5],
        minOctave: 2,
        maxOctave: 5,
        numOctaves: 4,
        durationSec: 120,
      );
      final compat = song.checkCompatibility(3, 3);
      expect(compat.isPlayable, false);
      expect(compat.missingOctaves, contains(2));
    });
  });

  group('SongDecodingAndRemapping', () {
    test('decodes frames including rest notes correctly', () {
      final bytes = [0, 100, 140, 0, 200, 254, 255, 255, 255];
      final b64 = base64Encode(bytes);

      final song = Song(
        id: 'test',
        name: 'Test',
        artist: 'Test',
        data: b64,
        octavesUsed: [1],
        minOctave: 1,
        maxOctave: 1,
        numOctaves: 1,
        durationSec: 1,
      );

      final frames = song.decodeFrames();
      expect(frames.length, 2);
      expect(frames[0].timeDeltaMs, 100);
      expect(frames[0].ledIds, [12]); // C2
      expect(frames[1].timeDeltaMs, 200);
      expect(frames[1].ledIds, isEmpty); // Special rest note 126 ignored for ledIds list but timing preserved
    });

    test('remaps song data with rests and handles out-of-range notes by converting to rests', () {
      // Input has:
      // - Frame 1: delta 100, notes = [36] (C4, octave 3)
      // - Frame 2: delta 200, notes = [12] (C2, octave 1 - out of range)
      // - Frame 3: delta 300, notes = [126] (rest note)
      // Bytes:
      // Frame 1: [0, 100, 36 | 0x80] = [0, 100, 164]
      // Frame 2: [0, 200, 12 | 0x80] = [0, 200, 140]
      // Frame 3: [1, 44, 126 | 0x80] = [1, 44, 254] (delta 300 = 0x012C)
      // End marker: [255, 255, 255]
      final bytes = [0, 100, 164, 0, 200, 140, 1, 44, 254, 255, 255, 255];
      final b64 = base64Encode(bytes);

      final song = Song(
        id: 'test',
        name: 'Test',
        artist: 'Test',
        data: b64,
        octavesUsed: [1, 3],
        minOctave: 1,
        maxOctave: 3,
        numOctaves: 3,
        durationSec: 1,
      );

      // DeviceConfig covers startingOctave: 3, numOctaves: 2 (ledOffset = 36)
      const config = DeviceConfig(startingOctave: 3, numOctaves: 2);
      
      final remappedBytes = SongConverter.remapSongData(song, config);

      // Expected output:
      // - Frame 1: delta 100, notes = [36 - 36] = [0] -> bytes: [0, 100, 128]
      // - Frame 2: delta 200, notes = [12] (out of range) -> converts to rest [126] -> bytes: [0, 200, 254]
      // - Frame 3: delta 300, notes = [126] (rest) -> preserved [126] -> bytes: [1, 44, 254]
      // - End: [255, 255, 255]
      final expectedBytes = [0, 100, 128, 0, 200, 254, 1, 44, 254, 255, 255, 255];
      expect(remappedBytes, expectedBytes);
    });
  });
}
