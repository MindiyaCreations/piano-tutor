#!/usr/bin/env python3
import os
try:
    import music21
except ImportError:
    print("ERROR: music21 is required. Install with: pip install music21")
    import sys
    sys.exit(1)

def create_twinkle_xml(output_filename="row_row_row_your_boat.musicxml"):
    # 1. Create a Stream for the melody
    melody = music21.stream.Stream()
    
    # 2. Add metadata and basic properties
    melody.insert(0, music21.metadata.Metadata())
    melody.metadata.title = "Row Row Row Your Boat"
    melody.metadata.composer = "Folklore"
    
    # Set 6/8 time signature and a moderate tempo
    melody.append(music21.meter.TimeSignature('6/8'))
    melody.append(music21.tempo.MetronomeMark(number=100))

    # Define the notes (Pitch, Duration in quarter lengths)
    twinkle_notes = [
        # Measure 1: Row, row,
        ('G4', 1.5), ('G4', 1.5),

        # Measure 2: row your boat
        ('G4', 1.0), ('A4', 0.5), ('B4', 1.5),

        # Measure 3: gent - ly down the
        ('B4', 1.0), ('A4', 0.5), ('B4', 1.0), ('C5', 0.5),

        # Measure 4: stream, (Dotted half note = 3 quarter lengths)
        ('D5', 3.0),

        # Measure 5: Mer - ri - ly, mer - ri - ly,
        ('G5', 0.5), ('G5', 0.5), ('G5', 0.5), 
        ('D5', 0.5), ('D5', 0.5), ('D5', 0.5),

        # Measure 6: mer - ri - ly, mer - ri - ly,
        ('B4', 0.5), ('B4', 0.5), ('B4', 0.5), 
        ('G4', 0.5), ('G4', 0.5), ('G4', 0.5),

        # Measure 7: life is but a
        ('D5', 1.0), ('C5', 0.5), ('B4', 1.0), ('A4', 0.5),

        # Measure 8: dream. (Dotted half note = 3 quarter lengths)
        ('G4', 3.0)
    ]
    # 4. Populate the stream with Note objects
    for pitch_name, duration_val in twinkle_notes:
        n = music21.note.Note(pitch_name)
        n.quarterLength = duration_val
        melody.append(n)
    
    # 5. Export to MusicXML format
    # music21 defaults to .musicxml for text-based XML
    out_path = melody.write('musicxml', fp=output_filename)
    print(f"✅ Successfully generated MusicXML at: {out_path}")

if __name__ == "__main__":
    create_twinkle_xml()