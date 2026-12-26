# Piano LED MXL Converter

This tool parses MusicXML (`.mxl` or `.musicxml`) files, converts them to the custom binary format for the Piano LED system, and uploads them to Firebase Firestore.

## Prerequisites

Ensure you have Python 3.8+ installed.

Install the required dependencies:
```bash
pip install -r requirements.txt
```

## Firebase Configuration

To upload songs to Firestore:
1. Go to the Firebase Console.
2. Select your project (`piano-teacher-edp`).
3. Navigate to **Project Settings** > **Service Accounts**.
4. Click **Generate New Private Key**.
5. Save the generated JSON file as `firebase_config.json` in this directory.

## Usage

### 1. Preview Song Notes (No Upload)
To verify the notes parsed and printed in a human-readable list:
```bash
python convert_mxl.py path/to/song.mxl --preview
```

### 2. Save Binary Locally
To output the converted binary data to a file (useful for debugging or manual transfer):
```bash
python convert_mxl.py path/to/song.mxl --output song.bin
```

### 3. Upload to Firebase
To convert and upload a song to Firestore:
```bash
python convert_mxl.py path/to/song.mxl --name "Für Elise" --artist "Beethoven" --upload
```
If your service account key is saved in a different location, specify it using `--credentials`:
```bash
python convert_mxl.py path/to/song.mxl --upload --credentials path/to/key.json
```

### 4. Print Metadata JSON
To output the document metadata as JSON:
```bash
python convert_mxl.py path/to/song.mxl --json
```

## Binary Format Spec

Each song consists of a sequence of frames followed by an end marker:
- **Frame time delta**: 2 bytes, Big-Endian uint16 (milliseconds since previous frame)
- **Note data**: Variable length
  - Single Note: `[led_id | 0x80]` (Bit 7 set)
  - Chord: `[led_id_1] [led_id_2] ... [led_id_N | 0x80]` (Last byte has Bit 7 set)
- **End Marker**: `0xFF 0xFF 0xFF`
- **LED IDs**: Range `0–83` (corresponds to MIDI note numbers `24–107`, which represents 7 octaves starting at C1).
