import 'package:flutter/material.dart';

/// Device configuration for the connected LED setup
class DeviceConfig {
  final int startingOctave; // 0-indexed (0-6)
  final int numOctaves;     // 1-7
  final Color color1;
  final Color color2;
  final int futureNoteBrightness; // 0-100 (percentage)
  final bool metronomeEnabled;

  const DeviceConfig({
    required this.startingOctave,
    required this.numOctaves,
    this.color1 = const Color(0xFFFFB74D), // AppTheme.accent
    this.color2 = const Color(0xFF42A5F5), // AppTheme.primary
    this.futureNoteBrightness = 50,
    this.metronomeEnabled = false,
  });

  /// Total number of LEDs in the current setup
  int get totalLeds => numOctaves * 12;

  /// The highest octave index (0-indexed)
  int get endOctave => startingOctave + numOctaves - 1;

  /// Calculate the offset to subtract from song LED IDs
  /// to map to physical LED positions
  int get ledOffset => startingOctave * 12;

  /// List of available octave indices (0-indexed)
  List<int> get availableOctaves =>
      List.generate(numOctaves, (i) => startingOctave + i);

  /// Remap a song LED ID to a physical LED position
  /// Returns null if the note is out of range
  int? remapLedId(int originalLedId) {
    final remapped = originalLedId - ledOffset;
    if (remapped < 0 || remapped >= totalLeds) {
      return null; // Out of range
    }
    return remapped;
  }

  /// Check if a given octave (0-indexed) is available
  bool hasOctave(int octave) {
    return octave >= startingOctave && octave <= endOctave;
  }

  /// Default configuration (3 octaves starting from octave 2)
  static const defaultConfig = DeviceConfig(
    startingOctave: 2,
    numOctaves: 3,
    color1: Color(0xFFFFB74D),
    color2: Color(0xFF42A5F5),
    futureNoteBrightness: 50,
    metronomeEnabled: false,
  );

  DeviceConfig copyWith({
    int? startingOctave,
    int? numOctaves,
    Color? color1,
    Color? color2,
    int? futureNoteBrightness,
    bool? metronomeEnabled,
  }) {
    return DeviceConfig(
      startingOctave: startingOctave ?? this.startingOctave,
      numOctaves: numOctaves ?? this.numOctaves,
      color1: color1 ?? this.color1,
      color2: color2 ?? this.color2,
      futureNoteBrightness: futureNoteBrightness ?? this.futureNoteBrightness,
      metronomeEnabled: metronomeEnabled ?? this.metronomeEnabled,
    );
  }
}

/// Playback speed multiplier options
enum PlaybackSpeed {
  tenth(0.1, 'x0.1', 0x13),
  quarter(0.25, 'x0.25', 0x10),
  half(0.5, 'x0.5', 0x11),
  normal(1.0, 'x1.0', 0x12);

  final double multiplier;
  final String label;
  final int bleCommand;

  const PlaybackSpeed(this.multiplier, this.label, this.bleCommand);
}
