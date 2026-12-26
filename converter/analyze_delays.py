import base64
import firebase_admin
from firebase_admin import credentials, firestore

cred = credentials.Certificate("firebase_config.json")
firebase_admin.initialize_app(cred)
db = firestore.client()

def parse_binary(data_b64):
    bytes_data = base64.b64decode(data_b64)
    delays = []
    i = 0
    while i < len(bytes_data):
        if i + 2 >= len(bytes_data):
            break
        time_delta = (bytes_data[i] << 8) | bytes_data[i + 1]
        i += 2
        
        if time_delta == 0xFFFF and i < len(bytes_data) and bytes_data[i] == 0xFF:
            break
            
        while i < len(bytes_data):
            b = bytes_data[i]
            i += 1
            if b & 0x80 != 0:
                break
        delays.append(time_delta)
    return delays

songs = db.collection("songs").stream()
for song in songs:
    data = song.to_dict()
    delays = parse_binary(data['data'])
    non_zero = [d for d in delays if d > 0]
    freq = {}
    for d in non_zero:
        freq[d] = freq.get(d, 0) + 1
    sorted_freq = sorted(freq.items(), key=lambda x: x[1], reverse=True)
    print(f"Name: {data['name']} | Total frames: {len(delays)} | Top 5 non-zero delays: {sorted_freq[:5]}")
