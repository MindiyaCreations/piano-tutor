# Piano Tutor — Mobile App

The Flutter control app for the [Piano Tutor](../) modular LED piano-guidance system. It picks songs, pushes them to the ESP32 over BLE, and controls playback, colours and tempo. One codebase for Android and iOS.

> This folder is the app **source** (`lib/` + project config). The platform scaffolding (`android/`, `ios/`) is regenerable with `flutter create .`.

## What it does

- **Browse & select songs** from a Firebase Firestore library, with a compatibility check (songs needing octaves you haven't connected are flagged).
- **Configure the strips** — number of octaves, starting octave, key colours, and look-ahead ("next key") brightness.
- **Upload & play** — encodes the song to the compact binary format, streams it to the device over BLE, then drives play / pause / resume / stop.
- **Tempo & metronome** — 0.1× / 0.25× / 0.5× / 1× playback with an optional metronome click.

## Project structure (`lib/`)

| Path | Role |
|---|---|
| `main.dart` | App entry point and routing |
| `models/song.dart`, `models/device_config.dart` | Data models for songs and strip configuration |
| `services/ble_service.dart` | BLE connection, song upload and playback control |
| `services/ble_constants.dart` | GATT UUIDs and the control/status command set (the protocol) |
| `services/firebase_service.dart` | Firestore song library access |
| `services/song_converter.dart` | Encodes songs into the binary frame format the ESP32 parses |
| `screens/` | Home, configuration, playback and song-list screens |
| `widgets/color_picker.dart` | Per-key colour selection |
| `theme/app_theme.dart` | App styling |

See the [main README](../README.md#communication-protocol) for the BLE GATT + binary song protocol this app speaks.

## Running it

```bash
flutter pub get
flutter create .          # regenerate android/ios platform folders
flutter run
```

**Firebase:** `lib/firebase_options.dart` ships with placeholder values. Run `flutterfire configure --project=<your-project>` to point it at your own Firestore instance.
