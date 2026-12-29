# Echo Tiles

A fast, full-screen, offline-capable rhythm game built with Flutter and native Android audio engineering. Play local audio files or stream genuine single songs directly from YouTube Music with hardware-clocked beat synchronization and DJ-reactive visuals.

## Key Features

- **Real-Time MIR Beat & Instrument Engine (`v4`)** — On-device native Kotlin analysis (`AudioMirEngine.kt`) combines Hann-windowed STFT (`22,050 Hz`, `512` FFT, `256` hop), 36-band log filterbank, FitzGerald HPSS (7-tap median Wiener masks), SuperFlux percussive onset detection, floor-subtracted complex-domain phase deviation, autocorrelation tempo estimation (`62–196 BPM`), Ellis DP beat tracking, 4/4 downbeat detection, and drum-free melody pitch contours.
- **Sub-2ms Hardware DAC Sync** — Custom Android `NativeRhythmAudio.kt` (`MediaCodec` + low-latency `AudioTrack`, `USAGE_GAME`) reads `AudioTimestamp` presentation time directly so falling tiles stay locked to the exact sound exiting your speaker or headphones, plus a `-150ms` to `+150ms` touch/audio offset slider and post-song auto-sync suggestion.
- **4 All-Unlocked Modes with Independent Records** — Play `EASY`, `NORMAL`, `HARD`, or `INSANE` anytime. Each mode genuinely changes active instruments, holds, chords, timing windows, and score multipliers, and stores its own best score, stars, accuracy, and combo.
- **DJ Energy & Drop Detection** — Automatic buildup/drop detection from the live 3-band bass/mid/high energy curves drives side-rail anticipation risers, drop shockwave blasts, bass-pumped tile scaling, and 2-tier combo surges (`FEVER 1.5x` and `OVERDRIVE 2x`).
- **Songs-Only YouTube Music Discovery** — Pure-Dart InnerTube client (`lib/services/ytmusic_service.dart`) searches songs with suggestions and pagination via `WEB_REMIX`, resolves direct audio streams via `VISIONOS` fallback profiles, and strictly filters out playlists, mixes, live streams, slowed/reverb edits, parodies, covers, and clips.
- **Dual Storage (Offline Downloads vs. Last-15 Cache)** — Permanent offline downloads live separately from the automatic LRU cache of your last 15 played online songs, with cached `v4` beat maps for instant replays.
- **8 Themes with Live Canvas Quirks** — Neon Cyber, Synthwave, 8-Bit Arcade, Aurora, Magma Pulse, Sakura Bloom, AMOLED Prism, and Studio Light, each rendering its own live visual effect.

## Build & Run

```bash
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
flutter build apk --debug
```

## Credits

- Online stream-resolution approach inspired by [SimpMusic](https://github.com/maxrave-dev/SimpMusic) by `maxrave-dev` (GPL v3).
- "Brain Dance" by Kevin MacLeod (incompetech.com), licensed under [Creative Commons Attribution 4.0](http://creativecommons.org/licenses/by/4.0/).

## License

GPL v3


## Development resources

- [Contribution guide](CONTRIBUTING.md)
- [Project roadmap](ROADMAP.md)
