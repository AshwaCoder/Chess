# Offline Chess

A Chess.com-inspired **100% offline** chess app built with Flutter — no internet, no accounts, no ads.

## Download (Android APK)
- **[Download OfflineChess.apk (latest)](https://github.com/AshwaCoder/Chess/releases/download/latest/OfflineChess.apk)** — direct one-click download (no GitHub login required).

## Features
- **Play vs Computer (6 Offline Bots)**
  - Aarav (400), Maya (800), Kabir (1150), Rohan (1450), Ananya (1750), Vikram (2050)
  - Fixed `0x88` board evaluation, full piece-square tables (including middlegame/endgame king tables), mate/stalemate scoring, MVV-LVA move ordering, quiescence search, opening book, and iterative deepening
  - Runs on a background Dart `Isolate` so the UI never freezes
- **Offline P2P (2 Devices, No Internet)**
  - Direct **Wi-Fi / Mobile Hotspot** WebSocket host & client (`dart:io`, zero cloud servers)
  - Displays a **QR code**, **4-digit room code**, and `IP:PORT`
  - Automatic **UDP LAN discovery** on the same Wi-Fi/Hotspot subnet (plus manual IP fallback)
  - Synchronized clocks, move validation, takeback requests, draw offers, resign, rematch requests, and quick chat reactions (`GLHF!`, `Nice move!`, `GG!`)
- **Pass & Play (Same Device)**
  - Two players on one phone with custom names, clocks, and optional **auto-flip board** each turn
- **Chess.com-Style UX**
  - Custom interactive SVG Staunton board with **tap-to-move** & **drag-and-drop**
  - Legal move dots, capture rings, last-move highlights, red king-in-check glow, coordinates (`a–h`, `1–8`), and promotion picker
  - Time controls: Bullet (`1+0`, `2|1`), Blitz (`3+0`, `3|2`, `5+0`), Rapid (`10+0`, `15|10`), Classical (`30+0`), and No Clock (with sub-10s tenths display & flagging)
  - Captured pieces strip with material advantage (`+3`, etc.)
  - Scrollable SAN move history ribbon with live move scrubbing
  - Animated vertical **Evaluation Bar** (vs CPU & Pass & Play)
  - Synthesized offline wooden sound effects + haptic feedback
  - 5 board themes (Classic Green, Tournament Wood, Ice Blue, Midnight Slate, Walnut Ember)
  - Automatic local **Game History** with interactive PGN replay and clipboard export

## How to Play Offline P2P (2 Phones)
1. Connect both phones to the same Wi-Fi network **or** turn on Phone A's Mobile Hotspot and connect Phone B to it (mobile data can be OFF).
2. On Phone A: tap **Offline P2P → Host Room**, pick side & time control, and tap **Start Hosting Game**.
3. On Phone B: tap **Offline P2P → Join Room**, pick the discovered game (or enter Phone A's shown IP, port, and 4-digit room code).

## Build & CI
Every push to `main` triggers [`.github/workflows/build_apk.yml`](.github/workflows/build_apk.yml), which:
1. Generates the Android scaffold with LAN/Hotspot permissions (`INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE`).
2. Runs `flutter pub get`, `flutter analyze`, `flutter test`.
3. Builds and uploads the release APK artifact (`chess-app-release`).
