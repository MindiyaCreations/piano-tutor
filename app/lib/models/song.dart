import 'dart:convert';
import 'dart:typed_data';

/// Represents a single time-event frame in a song.
/// Each frame has a time delta (ms) and a list of LED IDs to light up.
class SongFrame {
  final int timeDeltaMs;
  final List<int> ledIds;

  const SongFrame({required this.timeDeltaMs, required this.ledIds});

  /// Get note names for display (e.g., "C4", "E4", "G4")
  List<String> get noteNames => ledIds.map(_ledIdToNoteName).toList();

  static String _ledIdToNoteName(int ledId) {
    const noteNames = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
    final octave = ledId ~/ 12;
    final note = ledId % 12;
    return '${noteNames[note]}${octave + 1}';
  }
}

/// Represents a song fetched from Firebase
class Song {
  final String id;
  final String name;
  final String artist;
  final String data; // base64-encoded binary
  final List<int> octavesUsed;
  final int minOctave;
  final int maxOctave;
  final int numOctaves;
  final int durationSec;

  const Song({
    required this.id,
    required this.name,
    required this.artist,
    required this.data,
    required this.octavesUsed,
    required this.minOctave,
    required this.maxOctave,
    required this.numOctaves,
    required this.durationSec,
  });

  factory Song.fromFirestore(String id, Map<String, dynamic> map) {
    return Song(
      id: id,
      name: map['name'] ?? 'Untitled',
      artist: map['artist'] ?? 'Unknown',
      data: map['data'] ?? '',
      octavesUsed: List<int>.from(map['octaves_used'] ?? []),
      minOctave: map['min_octave'] ?? 0,
      maxOctave: map['max_octave'] ?? 6,
      numOctaves: map['num_octaves'] ?? 7,
      durationSec: map['duration_sec'] ?? 0,
    );
  }

  /// Calculates the BPM dynamically from the frame delays (LED blinking delays)
  int get bpm {
    try {
      final frames = decodeFrames();
      final nonZeroDelays = frames
          .map((f) => f.timeDeltaMs)
          .where((delay) => delay > 0)
          .toList();

      if (nonZeroDelays.isEmpty) return 120; // fallback

      // Find the mode (most common delay)
      final counts = <int, int>{};
      for (final delay in nonZeroDelays) {
        counts[delay] = (counts[delay] ?? 0) + 1;
      }

      int modeDelay = nonZeroDelays.first;
      int maxCount = 0;
      counts.forEach((delay, count) {
        if (count > maxCount) {
          maxCount = count;
          modeDelay = delay;
        }
      });

      // Calculate beat duration based on the mode delay (blinking delay)
      int beatDurationMs;
      if (modeDelay < 200) {
        beatDurationMs = modeDelay * 4;
      } else if (modeDelay < 350) {
        beatDurationMs = modeDelay * 2;
      } else {
        beatDurationMs = modeDelay;
      }

      return (60000 / beatDurationMs).round();
    } catch (e) {
      return 120; // fallback
    }
  }

  /// Decode the base64 binary data into a list of SongFrames
  List<SongFrame> decodeFrames() {
    final bytes = base64Decode(data);
    return parseBinary(Uint8List.fromList(bytes));
  }

  /// Parse the compact binary format into frames
  static List<SongFrame> parseBinary(Uint8List bytes) {
    final frames = <SongFrame>[];
    int i = 0;

    while (i < bytes.length) {
      // Need at least 3 bytes (2 for time + 1 for note)
      if (i + 2 >= bytes.length) break;

      // Read time delta (big-endian uint16)
      final timeDelta = (bytes[i] << 8) | bytes[i + 1];
      i += 2;

      // End-of-song marker
      if (timeDelta == 0xFFFF && i < bytes.length && bytes[i] == 0xFF) {
        break;
      }

      // Read note data until we find a byte with bit 7 set
      final ledIds = <int>[];
      while (i < bytes.length) {
        final b = bytes[i];
        i++;
        final noteId = b & 0x7F;
        if (noteId != 126) {
          ledIds.add(noteId);
        }
        if (b & 0x80 != 0) {
          break;
        }
      }

      // Keep the frame even if ledIds is empty to preserve timing deltas
      frames.add(SongFrame(timeDeltaMs: timeDelta, ledIds: ledIds));
    }

    return frames;
  }

  /// Check compatibility with a device config
  SongCompatibility checkCompatibility(int startingOctave, int numOctavesAvailable) {
    final availableOctaves = List.generate(
      numOctavesAvailable,
      (i) => startingOctave + i,
    );

    final missingOctaves = <int>[];
    for (final oct in octavesUsed) {
      if (!availableOctaves.contains(oct)) {
        missingOctaves.add(oct);
      }
    }

    if (missingOctaves.isEmpty) {
      return SongCompatibility.compatible;
    } else {
      return SongCompatibility(
        isPlayable: false,
        missingOctaves: missingOctaves,
      );
    }
  }

  /// Get formatted duration string
  String get formattedDuration {
    final minutes = durationSec ~/ 60;
    final seconds = durationSec % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}

class SongCompatibility {
  final bool isPlayable;
  final List<int> missingOctaves;

  const SongCompatibility({
    required this.isPlayable,
    this.missingOctaves = const [],
  });

  static const compatible = SongCompatibility(isPlayable: true);

  String get message {
    if (isPlayable) return 'Compatible with your setup';
    final octaveNames = missingOctaves.map((o) => 'Octave ${o + 1}').join(', ');
    return 'Missing: $octaveNames';
  }
}
