import os
import music21

songs_dir = "songs"
for file in os.listdir(songs_dir):
    if file.endswith(".mxl") or file.endswith(".musicxml"):
        path = os.path.join(songs_dir, file)
        try:
            score = music21.converter.parse(path)
            tempo_marks = list(score.flatten().getElementsByClass(music21.tempo.MetronomeMark))
            if tempo_marks:
                print(f"{file}: {tempo_marks[0].number} BPM")
            else:
                print(f"{file}: 120 BPM (default)")
        except Exception as e:
            print(f"Error {file}: {e}")
