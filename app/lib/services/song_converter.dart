import 'dart:convert';
import 'dart:typed_data';
import '../models/song.dart';
import '../models/device_config.dart';

/// Handles remapping song LED IDs to match the physical device configuration
class SongConverter {
  /// Remap song binary data to match the device's octave configuration.
  /// Returns the remapped binary data ready to send to ESP32.
  ///
  /// The remapping subtracts [config.ledOffset] from every led_id,
  /// effectively shifting the song's note range to start at physical LED 0.
  static Uint8List remapSongData(Song song, DeviceConfig config) {
    final originalBytes = base64Decode(song.data);
    final output = <int>[];
    int i = 0;

    while (i < originalBytes.length) {
      // Need at least 3 bytes (2 time + 1 note)
      if (i + 2 >= originalBytes.length) break;

      // Copy time delta as-is (2 bytes)
      final timeByte1 = originalBytes[i];
      final timeByte2 = originalBytes[i + 1];
      i += 2;

      // Check for end-of-song marker
      if (timeByte1 == 0xFF && timeByte2 == 0xFF && 
          i < originalBytes.length && originalBytes[i] == 0xFF) {
        output.addAll([0xFF, 0xFF, 0xFF]);
        break;
      }

      // Collect remapped note bytes
      final remappedNotes = <int>[];

      while (i < originalBytes.length) {
        final b = originalBytes[i];
        i++;

        final isLast = (b & 0x80) != 0;
        final originalLedId = b & 0x7F;

        if (originalLedId == 126) {
          // Special rest note — preserve without remapping
          if (isLast) {
            remappedNotes.add(126 | 0x80);
          } else {
            remappedNotes.add(126);
          }
        } else {
          // Remap the LED ID
          final remappedId = config.remapLedId(originalLedId);

          if (remappedId != null) {
            if (isLast) {
              remappedNotes.add(remappedId | 0x80);
            } else {
              remappedNotes.add(remappedId);
            }
          }
        }

        if (isLast) break;
      }

      // If all notes in this frame were out of range, convert it to a rest frame
      // to preserve the song timing instead of dropping the frame.
      if (remappedNotes.isEmpty) {
        remappedNotes.add(126 | 0x80);
      }

      output.add(timeByte1);
      output.add(timeByte2);

      // Make sure the last byte has bit 7 set
      if (remappedNotes.last & 0x80 == 0) {
        remappedNotes[remappedNotes.length - 1] |= 0x80;
      }

      output.addAll(remappedNotes);
    }

    // Ensure end-of-song marker
    if (output.length < 3 || 
        output[output.length - 3] != 0xFF ||
        output[output.length - 2] != 0xFF ||
        output[output.length - 1] != 0xFF) {
      output.addAll([0xFF, 0xFF, 0xFF]);
    }

    return Uint8List.fromList(output);
  }

  /// Get human-readable note names for a list of LED IDs
  static List<String> ledIdsToNoteNames(List<int> ledIds, DeviceConfig config) {
    const noteNames = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
    
    return ledIds.map((id) {
      // Convert physical LED id back to absolute
      final absoluteId = id + config.ledOffset;
      final octave = absoluteId ~/ 12;
      final note = absoluteId % 12;
      return '${noteNames[note]}${octave + 1}';
    }).toList();
  }
}
