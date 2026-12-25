---
description: Android background execution (dataSync/WorkManager, API 34+ WifiLock) and AudioTrack.getTimestamp() sync rules
---

# Android Background & Audio Sync Rules

- **Foreground Service (`BackgroundTaskService.kt`):**
  - Do **not** acquire `WIFI_MODE_FULL_HIGH_PERF` (deprecated API 34) or assume `WIFI_MODE_FULL_LOW_LATENCY` stays active when backgrounded or screen-off (it does not).
  - `dataSync` enforces a **6-hour-per-24h** cumulative quota and throws `ForegroundServiceStartNotAllowedException` if started from the background. Always override `onTimeout(startId, fgsType)` and call `stopSelf(startId)` promptly.
  - `POST_NOTIFICATIONS` on Android 13+ only controls notification visibility, not FGS execution.
  - For guaranteed long background transfers surviving process death, migrate scheduling to `WorkManager`.
  - Keep CPU-heavy MIR analysis strictly separated from `dataSync` assumptions in docs and future refactors (`mediaProcessing` exists for processing work, sharing the 6-hour limit).
- **Audio Clock (`NativeRhythmAudio.kt` + `game_screen.dart`):**
  - Android 14 CDD targets `±2 ms` for `AudioTrack.getTimestamp()` on conforming paths — do not claim universal sub-2ms lock on all hardware. Bluetooth A2DP latency is external and handled via the **`-300..+300 ms`** offset slider and auto-sync suggestion.
  - Always check `track.getTimestamp(timestamp) == true`, `timestamp.framePosition >= 0`, `ageMs in 0.0..100.0`, and cross-check `|presentedMs - headMs| <= 300.0` before trusting the timestamp; otherwise fall back to `playbackHeadPosition`.
  - Keep native clock lerp gain gentle (`0.18`, hard snap `28 ms`) and poll every **4 frames** (15 IPC/s @ 60 Hz, 30/s @ 120 Hz) to avoid micro-jumps and UI-thread IPC churn.
- **Lifecycle & Audio Focus:**
  - `NativeRhythmAudio.kt` requests `AudioFocusRequest` (`AUDIOFOCUS_GAIN`, API 26+ with legacy fallback) on play/resume, abandons focus on stop/release, and emits `onAudioFocusLost` so `GameScreen` auto-pauses cleanly on phone calls, alarms, or other media apps.
  - `GameScreen` implements `WidgetsBindingObserver` and auto-pauses active gameplay on `paused`/`hidden` without canceling `BackgroundSongService` jobs.
