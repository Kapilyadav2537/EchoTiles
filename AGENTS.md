# Echo Tiles — Engineering Invariants (`AGENTS.md`)

Echo Tiles is a Flutter (`3.50+`, Dart `3.14+`) + native Android Kotlin rhythm game forked from `sidhant947/EchoTiles` (GPL-3.0). Upstream is strictly offline local-file playback; this fork adds YouTube Music InnerTube streaming, on-device MIR beat analysis, native low-latency `AudioTrack` playback, and background preparation.

## Non-Negotiable Rules

1. **Zero `setState()` per frame during gameplay.** All 60/120 Hz rendering lives in `_GameTilesPainter` (`CustomPainter(repaint: _frameNotifier)`) wrapped in `RepaintBoundary` with pre-allocated `Paint`s.
2. **Never block audio prep behind MIR analysis.** `MainActivity.kt` keeps separate `audioExecutor` (higher priority) and `analyzerExecutor` (lower priority) threads.
3. **YouTube CDN download invariants.**
   - Never use HTTP `HEAD` on `googlevideo.com` URLs (returns `HTTP 403`).
   - Never re-encode signed stream URLs with `Uri.replace(queryParameters:)`; append `&cpn=` directly.
   - Never combine `&range=` query param with an HTTP `Range:` header (YouTube slices twice and returns `HTTP 416`). Use the `Range: bytes=start-end` header only (1 MB chunks, 2 concurrent).
   - Never call `plain GET` without `Range:` for full downloads (YouTube throttles it to ~31 KB/s).
4. **Always keep `flutter analyze` at zero issues.** Use `package:cupertino_ui/cupertino_ui.dart` for `GlobalCupertinoLocalizations` (deprecated in `flutter_localizations` after `v3.47.0-0.0.pre`).
5. **Run all verification checks before completing code changes:** `flutter gen-l10n`, `flutter analyze`, `flutter test`, and `./gradlew :app:testDebugUnitTest` (plus `flutter build apk --debug`) when modifying Kotlin/Android.
6. **Keep docs synchronized with code.** Update the scoped file under `.agents/rules/` whenever changing DSP constants, Android FGS/audio behavior, caching lifecycle, or game-logic contracts.

## Game-Logic Contracts

- **Timing windows** (`SongDifficulty`): `perfectWindowMs`, `greatWindowMs`, and `hitWindowMs` are **`±` half-windows** around `targetTimeMs`:
  - `EASY`: `±65 / ±125 / ±205 ms` (`1.0×` score, `410 ms` min gap, zero holds, zero hi-hat clutter)
  - `NORMAL`: `±52 / ±102 / ±172 ms` (`1.35×`, `280 ms` min gap)
  - `HARD`: `±42 / ±82 / ±145 ms` (`1.75×`, `185 ms` min gap)
  - `INSANE`: `±34 / ±66 / ±122 ms` (`2.3×`, `115 ms` min gap, hold+tap polyphony)
- **All 4 modes are always unlocked** and store independent `high_score_<id>_<mode>`, `stars_<id>_<mode>`, `accuracy_<id>_<mode>`, and `best_combo_<id>_<mode>` keys.
- **`Allow Mistakes`:** When enabled, missed tiles / empty-lane taps reset combo and break `FEVER`/`OVERDRIVE`, increment `_missCount` (lowering accuracy/grade/stars), and do **not** end the run. Mode score, stars, accuracy, and 4-dot cleared indicators still persist normally.
- **Auto-Sync Suggestion:** Samples signed tap errors (`effectiveTimeMs - targetTimeMs`) for hits within `±220 ms`. Requires at least **12 samples** and triggers only when `|mean| >= 18 ms`, rounded to the nearest `5 ms`, clamped to **`-300..+300 ms`**.
- **Dual Storage:** Permanent offline downloads live in `<appDocs>/songs/`; recent online tracks live in `<tmp>/recent_cache/` (LRU max 15). `DownloadService.init()` calls `BeatMapService.pruneOrphanedCaches()` to remove orphaned `_v4.json` beat maps if Android evicts `<tmp>/recent_cache/`.

## Scoped Rules

- DSP & beat maps: [.agents/rules/dsp.md](.agents/rules/dsp.md)
- Android background & audio sync: [.agents/rules/android-bg.md](.agents/rules/android-bg.md)
- UI, themes & localization: [.agents/rules/ui-l10n.md](.agents/rules/ui-l10n.md)
