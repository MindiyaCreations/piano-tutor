#!/usr/bin/env python3
"""
MXL to Piano LED Binary Format Converter

Parses MusicXML (.mxl / .musicxml) files and converts them to a compact
binary format for the Piano LED ESP32 system, then uploads to Firebase Firestore.

Binary Format Specification:
  Each frame: [time_hi][time_lo][note1]...[noteN | 0x80]
  - 2 bytes: time delta in ms (big-endian uint16, max 65535ms)
  - N bytes: LED IDs (0-83), last byte has bit 7 set as terminator
  End-of-song marker: 0xFF 0xFF 0xFF

LED Mapping:
  led_id = midi_note - 24
  Octave 0: C1 (MIDI 24) = LED 0  ... B1 (MIDI 35) = LED 11
  Octave 6: C7 (MIDI 96) = LED 72 ... B7 (MIDI 107) = LED 83

Usage:
  python convert_mxl.py <input.mxl> [--name "Song Name"] [--artist "Artist"]
  python convert_mxl.py <input.mxl> --upload    # Upload to Firestore
  python convert_mxl.py <input.mxl> --preview   # Preview without uploading
  python convert_mxl.py <input.mxl> --output out.bin  # Save binary to file
"""

import argparse
import base64
import json
import struct
import sys
import os
from collections import defaultdict

try:
    import music21
except ImportError:
    print("ERROR: music21 is required. Install with: pip install music21")
    sys.exit(1)


# ─── Constants ───────────────────────────────────────────────────────────────

MIDI_OFFSET = 24       # MIDI note number for C1 (LED 0)
MAX_LED_ID = 83        # B7 = MIDI 107 - 24 = 83
MAX_OCTAVE = 6         # 0-indexed, 7 octaves total (0-6)
LEDS_PER_OCTAVE = 12
REST_LED_ID = 126      # Special LED ID representing no note (rest)
END_MARKER = bytes([0xFF, 0xFF, 0xFF])


# ─── Core Conversion ────────────────────────────────────────────────────────

def parse_mxl(filepath: str) -> list[dict]:
    """
    Parse a MusicXML file and extract note events with absolute timestamps.

    Returns a list of dicts: [{"time_ms": int, "led_ids": [int, ...]}]
    sorted by time_ms, with simultaneous notes grouped together.
    """
    print(f"  Parsing: {filepath}")
    score = music21.converter.parse(filepath)

    # Get tempo from the score (default 120 BPM if not specified)
    tempo_marks = list(score.flatten().getElementsByClass(music21.tempo.MetronomeMark))
    if tempo_marks:
        bpm = tempo_marks[0].number
        print(f"  Tempo: {bpm} BPM")
    else:
        bpm = 120
        print(f"  Tempo: {bpm} BPM (default)")

    # Quarter note duration in ms
    quarter_ms = 60000.0 / bpm

    # Collect all note events with their absolute onset times
    # Key: onset_time_ms -> [led_id, ...]
    events = defaultdict(list)
    notes_total = 0
    notes_skipped = 0

    for element in score.flatten().notes:
        # Get absolute offset in quarter lengths
        onset_ql = float(element.offset)
        onset_ms = round(onset_ql * quarter_ms)

        if element.isNote:
            midi = element.pitch.midi
            led_id = midi - MIDI_OFFSET
            if 0 <= led_id <= MAX_LED_ID:
                events[onset_ms].append(led_id)
                notes_total += 1
            else:
                notes_skipped += 1

        elif element.isChord:
            for pitch in element.pitches:
                midi = pitch.midi
                led_id = midi - MIDI_OFFSET
                if 0 <= led_id <= MAX_LED_ID:
                    events[onset_ms].append(led_id)
                    notes_total += 1
                else:
                    notes_skipped += 1

    # Sort by time and deduplicate led_ids within each event
    sorted_times = sorted(events.keys())
    frames = []
    for t in sorted_times:
        unique_ids = list(dict.fromkeys(events[t]))  # preserve order, remove dupes
        unique_ids.sort()  # Sort for consistent output
        frames.append({"time_ms": t, "led_ids": unique_ids})

    print(f"  Notes parsed: {notes_total} ({notes_skipped} out of range, skipped)")
    print(f"  Frames: {len(frames)}")

    return frames


def frames_to_binary(frames: list[dict]) -> bytes:
    """
    Convert parsed frames to the compact binary format.

    Format per frame:
      [time_delta_hi][time_delta_lo][led1]...[ledN | 0x80]
    """
    output = bytearray()
    prev_time_ms = 0

    for frame in frames:
        # Calculate time delta
        delta = frame["time_ms"] - prev_time_ms
        prev_time_ms = frame["time_ms"]

        # Clamp to uint16 max
        if delta > 65535:
            # For very long gaps, insert empty frames
            while delta > 65535:
                output.extend(struct.pack(">H", 65535))
                output.append(REST_LED_ID | 0x80)  # empty note (rest note with terminator)
                delta -= 65535

        # Write time delta (big-endian uint16)
        output.extend(struct.pack(">H", delta))

        # Write note data
        led_ids = frame["led_ids"]
        if not led_ids:
            output.append(REST_LED_ID | 0x80)  # edge case: empty frame
            continue

        for i, led_id in enumerate(led_ids):
            if i == len(led_ids) - 1:
                # Last byte: set bit 7 as terminator
                output.append(led_id | 0x80)
            else:
                output.append(led_id)

    # End-of-song marker
    output.extend(END_MARKER)

    return bytes(output)


def analyze_song(frames: list[dict]) -> dict:
    """Analyze the song to extract metadata."""
    if not frames:
        return {
            "octaves_used": [],
            "min_octave": 0,
            "max_octave": 0,
            "num_octaves": 0,
            "duration_sec": 0,
        }

    all_led_ids = set()
    for frame in frames:
        all_led_ids.update(frame["led_ids"])

    octaves = set()
    for lid in all_led_ids:
        octaves.add(lid // LEDS_PER_OCTAVE)

    octaves_sorted = sorted(octaves)
    duration_ms = frames[-1]["time_ms"] if frames else 0

    return {
        "octaves_used": octaves_sorted,
        "min_octave": min(octaves_sorted) if octaves_sorted else 0,
        "max_octave": max(octaves_sorted) if octaves_sorted else 0,
        "num_octaves": len(octaves_sorted),
        "duration_sec": round(duration_ms / 1000),
    }


# ─── Preview ─────────────────────────────────────────────────────────────────

NOTE_NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']


def led_id_to_note(led_id: int) -> str:
    """Convert LED ID to human-readable note name."""
    octave = led_id // 12
    note = led_id % 12
    return f"{NOTE_NAMES[note]}{octave + 1}"


def preview_frames(frames: list[dict], max_frames: int = 30):
    """Print a human-readable preview of the first N frames."""
    print(f"\n  ╔══════════════════════════════════════════════════╗")
    print(f"  ║  Song Preview (first {min(max_frames, len(frames))} of {len(frames)} frames)      ║")
    print(f"  ╠══════════════════════════════════════════════════╣")
    print(f"  ║  {'Time (ms)':>10}  │  Notes                          ║")
    print(f"  ╟────────────┼──────────────────────────────────────╢")

    for i, frame in enumerate(frames[:max_frames]):
        notes = ", ".join(led_id_to_note(lid) for lid in frame["led_ids"])
        time_str = f"{frame['time_ms']:>10}"
        # Truncate long note lists
        if len(notes) > 34:
            notes = notes[:31] + "..."
        print(f"  ║  {time_str}  │  {notes:<34} ║")

    if len(frames) > max_frames:
        print(f"  ║  {'...':>10}  │  {'...':<34} ║")

    print(f"  ╚══════════════════════════════════════════════════╝")


# ─── Firebase Upload ─────────────────────────────────────────────────────────

def upload_to_firestore(song_data: dict, credentials_path: str = None):
    """Upload the converted song to Firebase Firestore."""
    try:
        import firebase_admin
        from firebase_admin import credentials, firestore
    except ImportError:
        print("ERROR: firebase-admin is required. Install with: pip install firebase-admin")
        sys.exit(1)

    # Initialize Firebase if not already done
    if not firebase_admin._apps:
        if credentials_path and os.path.exists(credentials_path):
            cred = credentials.Certificate(credentials_path)
            firebase_admin.initialize_app(cred)
        else:
            # Try default credentials (e.g., from GOOGLE_APPLICATION_CREDENTIALS env var)
            try:
                firebase_admin.initialize_app()
            except Exception:
                print("ERROR: No Firebase credentials found.")
                print("  Set GOOGLE_APPLICATION_CREDENTIALS env var, or")
                print("  provide --credentials path/to/serviceAccountKey.json")
                sys.exit(1)

    db = firestore.client()

    # Upload to 'songs' collection
    doc_ref = db.collection("songs").document()
    doc_ref.set(song_data)

    print(f"\n  ✅ Uploaded to Firestore!")
    print(f"     Collection: songs")
    print(f"     Document ID: {doc_ref.id}")
    print(f"     Name: {song_data['name']}")

    return doc_ref.id


# ─── CLI ─────────────────────────────────────────────────────────────────────

def main():
    parser = argparse.ArgumentParser(
        description="Convert MusicXML (.mxl) to Piano LED binary format",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  python convert_mxl.py song.mxl --preview
  python convert_mxl.py song.mxl --name "Für Elise" --artist "Beethoven" --upload
  python convert_mxl.py song.mxl --output song.bin
  python convert_mxl.py song.mxl --upload --credentials serviceAccountKey.json
        """,
    )

    parser.add_argument("input", help="Path to .mxl or .musicxml file")
    parser.add_argument("--name", "-n", help="Song name (default: filename)")
    parser.add_argument("--artist", "-a", default="Unknown", help="Artist name")
    parser.add_argument("--preview", "-p", action="store_true",
                        help="Preview the parsed frames")
    parser.add_argument("--upload", "-u", action="store_true",
                        help="Upload to Firebase Firestore")
    parser.add_argument("--credentials", "-c",
                        help="Path to Firebase service account JSON")
    parser.add_argument("--output", "-o",
                        help="Save binary data to a file")
    parser.add_argument("--json", "-j", action="store_true",
                        help="Output metadata as JSON")

    args = parser.parse_args()

    # Validate input file
    if not os.path.exists(args.input):
        print(f"ERROR: File not found: {args.input}")
        sys.exit(1)

    # Default song name from filename
    if not args.name:
        args.name = os.path.splitext(os.path.basename(args.input))[0]

    print(f"\n  🎵 Piano LED Converter")
    print(f"  {'─' * 40}")

    # Step 1: Parse MXL
    frames = parse_mxl(args.input)

    if not frames:
        print("  ⚠️  No playable notes found in the file!")
        sys.exit(1)

    # Step 2: Convert to binary
    binary_data = frames_to_binary(frames)
    b64_data = base64.b64encode(binary_data).decode("ascii")

    # Step 3: Analyze
    metadata = analyze_song(frames)

    print(f"\n  Song: {args.name}")
    print(f"  Artist: {args.artist}")
    print(f"  Duration: {metadata['duration_sec']}s")
    print(f"  Octaves used: {[o + 1 for o in metadata['octaves_used']]} "
          f"(0-indexed: {metadata['octaves_used']})")
    print(f"  Binary size: {len(binary_data)} bytes")
    print(f"  Base64 size: {len(b64_data)} chars")

    # Preview
    if args.preview:
        preview_frames(frames)

    # Save binary file
    if args.output:
        with open(args.output, "wb") as f:
            f.write(binary_data)
        print(f"\n  💾 Binary saved to: {args.output}")

    # Build Firestore document
    song_doc = {
        "name": args.name,
        "artist": args.artist,
        "data": b64_data,
        "octaves_used": metadata["octaves_used"],
        "min_octave": metadata["min_octave"],
        "max_octave": metadata["max_octave"],
        "num_octaves": metadata["num_octaves"],
        "duration_sec": metadata["duration_sec"],
    }

    # JSON output
    if args.json:
        # Don't include full data in JSON preview (too long)
        json_preview = {**song_doc, "data": f"<base64, {len(b64_data)} chars>"}
        print(f"\n  📋 Metadata JSON:")
        print(json.dumps(json_preview, indent=2))

    # Upload to Firestore
    if args.upload:
        cred_path = args.credentials
        if not cred_path:
            # Check common locations
            for candidate in ["firebase_config.json", "serviceAccountKey.json",
                              "../firebase_config.json"]:
                if os.path.exists(candidate):
                    cred_path = candidate
                    break
        upload_to_firestore(song_doc, cred_path)
    elif not args.output:
        print(f"\n  💡 Use --upload to send to Firestore, or --output to save binary")

    print()


if __name__ == "__main__":
    main()
