import firebase_admin
from firebase_admin import credentials, firestore

cred = credentials.Certificate("firebase_config.json")
firebase_admin.initialize_app(cred)
db = firestore.client()

songs = db.collection("songs").stream()
for song in songs:
    data = song.to_dict()
    # print all fields except the large 'data' field
    data_preview = {k: v for k, v in data.items() if k != 'data'}
    print(f"ID: {song.id} | Fields: {data_preview}")
