# 🎹 Piano Tutor

> A modular LED guidance system that teaches you to play piano by lighting the keys to press — no sheet-music reading required. Detachable, magnetically-linked octave strips that adapt to any keyboard, driven by an ESP32 and a Flutter mobile app.

![Role](https://img.shields.io/badge/Role-Team_Leader_%7C_Hardware_Design_%7C_ESP32_Firmware_%7C_Comms_Protocol-8A2BE2)

![Team](https://img.shields.io/badge/Team-Circuit_Breakers_(3)-orange) ![Module](https://img.shields.io/badge/Module-EN1190_Engineering_Design_Project-lightgrey) ![University](https://img.shields.io/badge/University-Moratuwa-8A1538)

![ESP32-S3](https://img.shields.io/badge/ESP32--S3-blue) ![WS2812B](https://img.shields.io/badge/WS2812B_RGB_LEDs-blue) ![Flutter](https://img.shields.io/badge/Flutter-blue?logo=flutter&logoColor=white) ![Firebase](https://img.shields.io/badge/Firebase_Firestore-blue?logo=firebase&logoColor=white) ![BLE](https://img.shields.io/badge/BLE-blue) ![Altium Designer](https://img.shields.io/badge/Altium_Designer-blue)

![Piano Tutor — assembled modular LED guidance device](images/final_device.png)

---

## Overview

Beginners quit piano because translating sheet music into finger movement in real time is mentally exhausting — attention is split between the page and the keys. Piano Tutor removes the notation barrier entirely: LED strips mount above the keys and **light each key as you need to press it**, while a mobile app controls songs, colours, tempo and a metronome. The strips are **modular** — one detachable unit per octave, magnetically linked — so the system fits any keyboard size, unlike fixed-length commercial products.

As **team leader** I owned the hardware architecture (schematics and PCB layout), the ESP32 firmware that drives the LEDs, and the **communication protocol** that ties the mobile app, the ESP32 and the song format together.

## The problem

- Reading notation while finding keys causes hesitation, mistakes and high dropout.
- Existing aids are either non-interactive (videos) or **expensive, closed, fixed-length** pre-lit keyboards (e.g. a €199 / ~LKR 76,000 competitor that only fits 88-key instruments).
- Goal: an **accessible, customizable** guide that needs **no music-notation knowledge** and adapts to different keyboards.

## System design

![System block diagram](images/block_diagram.png)

Three subsystems:

**1. Main controller.** ESP32-S3 driving the LED strips and syncing songs from the app over BLE, with onboard rechargeable power. Controller PCB carries the ESP32, an **AMS1117-3.3** (logic) and **LM1086-5.0** (LED) regulator, and a status/debug RGB LED.

| Controller schematic | Controller PCB |
|---|---|
| ![Controller schematic](images/controller_sch.jpg) | ![Controller PCB](images/controller_pcb.jpg) |

**2. LED strips.** Custom PCBs of **WS2812B** addressable RGB LEDs, spaced to match a specific piano, connecting **magnetically via pogo-pin connectors** for tool-free attach/detach and per-octave modularity.

![LED strip schematic](images/led_sch.jpg)

**3. Mobile app (Flutter).** Configure the strip setup (number of octaves, starting octave), pick key colours, set playback tempo, and toggle the metronome — one codebase for iOS and Android. Song library lives in **Firebase Firestore**.

| Home | Configuration | Playback | Song selection |
|---|---|---|---|
| ![App home](images/app_home_page.jpeg) | ![App configuration](images/app_configuration_page.jpeg) | ![App playback](images/app_playback_page.jpeg) | ![Song selection](images/app_song_selection.jpeg) |

Songs are stored and version-managed in Firebase Firestore:

![Firebase Firestore song database](images/firebase.png)

## Communication protocol

I designed the end-to-end protocol that lets the app, the ESP32 and the song data all agree on one format — a **BLE GATT service** plus a **compact binary song encoding** so whole songs fit in the ESP32's limited RAM.

**BLE GATT service** — one service with four characteristics, each with a clear job:

| Characteristic | Purpose |
|---|---|
| Song data | Streams the encoded song to the device in chunks |
| Control | Playback commands — start/end upload, play, pause, resume, stop, and tempo (0.1× / 0.25× / 0.5× / 1×) |
| Status | Device → app state: idle, receiving, ready, countdown, playing, paused |
| Config | Strip layout (octave count / starting octave), colours and brightness |

**Binary song format** — each note event is a frame of `[16-bit time-delta in ms]` followed by one byte per active key (`LED id = byte & 0x7F`, so several keys can light at once for chords), with a reserved rest code and an `0xFFFF 0xFF` end-of-song marker. A Python converter (see [`converter/`](converter)) turns MusicXML/MIDI into this format; the firmware's [`SongParser`](firmware/src/song_parser.h) decodes it frame-by-frame in real time.

## Features

- **Key-press lighting** with a second colour to signal a repeated note.
- **Predictive "next key" lighting** — a dimmable look-ahead indicator (brightness 0 turns it off).
- **Tempo control** at 0.1× / 0.25× / 0.5× / 1×.
- **Metronome** toggle.
- **Compatibility check** — songs needing octaves you haven't connected show in red, playable ones in green.
- **~9.2 hours battery** (2× 3.7 V 1200 mAh Li-ion in series; feasibility verified against a 0.7 A worst-case all-white-keys load).

## Engineering decisions & iteration

- **V1 LED PCB misaligned** with the department's Yamaha keyboard because we trusted an online datasheet for a different model. **V2 fixed it** by physically measuring the keyboard — and this directly justified the **modular, per-keyboard-version strategy**.

| V1 LED PCB (misaligned) | V2 LED PCB (measured to fit) |
|---|---|
| ![LED PCB V1](images/led_pcb_v1.jpeg) | ![LED PCB V2](images/led_pcb_v2.jpg) |

- **Predictive lighting** came from analysing competitor reviews, where users repeatedly praised look-ahead cues for chord changes.
- **Metronome** was added after a test user struggled to hold tempo.

## Enclosure

The detachable octave strips and controller housing went from a hand sketch to a 3D-printed PLA enclosure:

| Concept sketch | CAD render |
|---|---|
| ![Hand-drawn enclosure concept](images/hand_drawn_enclosure.jpeg) | ![3D enclosure render](images/3d_enclosure_1.jpeg) |

| | |
|---|---|
| ![3D enclosure render](images/3d_enclosure_2.jpeg) | ![3D enclosure render](images/3d_enclosure_3.jpeg) |

## Results

- Working device validated by real learners (feedback praised removing the "split-attention" problem and the easy magnetic setup).
- **~$46 build cost for 7 octaves** (≈ LKR 15,500) against a ~LKR 30,000 target price — roughly **half** the €199 incumbent.

## What I learned

- **Measure the real thing.** The V1 fit failure was an avoidable assumption; it reshaped the whole product toward modularity.
- **Users surface the right features.** The metronome and predictive lighting both came from feedback/competitor analysis, not from us guessing.
- **Lead by integrating.** As team lead I had to make the hardware, firmware and app agree on one communication protocol.

## Future work

Close the loop with **real-time played-note detection** (`flutter_piano_audio_detection`, a TensorFlow-Lite port of Google Magenta's Onsets-and-Frames) so the app transcribes what you actually play, compares it to what the LEDs expected, and scores accuracy — turning a visual guide into a self-paced practice trainer.

## 📂 Repository contents

- [`firmware/`](firmware) — **ESP32-S3** firmware (PlatformIO): BLE handler, LED controller and the binary [`SongParser`](firmware/src/song_parser.h)
- [`app/`](app) — **Flutter** mobile app source (`lib/`): BLE service + protocol constants, Firebase integration, and the config/playback/song-list screens
- [`converter/`](converter) — **Python** tool that converts MusicXML/MIDI into the compact binary song format, with sample scores
- [`hardware/`](hardware) — **Altium Designer** source for the controller and LED-strip boards ([`altium/`](hardware/altium)), manufacturing **Gerbers** ([`gerbers/`](hardware/gerbers)) and PDF schematic/layout exports ([`pdf/`](hardware/pdf))

> **Note:** the Firebase Admin service-account key (`converter/firebase_config.json`) is intentionally excluded — add your own to run the converter against a Firestore database.
