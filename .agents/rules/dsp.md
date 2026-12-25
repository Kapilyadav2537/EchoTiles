---
description: DSP math, FFT bin spacing, HPSS limits, and BeatMap v4 schema contract for AudioMirEngine.kt and beat_map_service.dart
---

# DSP & Beat-Map Rules

- **Analysis parameters (`AudioMirEngine.kt` v4):**
  - Resampled mono rate: `22,050 Hz` (must track `MediaCodec.INFO_OUTPUT_FORMAT_CHANGED` for HE-AAC/SBR).
  - `FFT_SIZE = 512`, `HOP_SIZE = 256` (`~11.61 ms` hop, **`43.07 Hz` raw FFT bin spacing**).
  - Filterbank (`35 Hz – 10.5 kHz`) **deduplicates identical `(lo, hi)` FFT bin pairs** so low-frequency bins are not oversampled across duplicate bands into the vertical HPSS median.
  - `HPSS_WIN = 7` (`~81 ms` horizontal span — effective for percussive transients and short attacks, limited for long sustained chords/pads).
  - `complexOdf`: subtracts 25th-percentile floor before robust normalization.
  - `trackBeatsEllisDP`: step range `[0.65τ, 1.48τ]`.
- **Accurate terminology:** The `140–2400 Hz` weighted harmonic log-frequency average is a **harmonic spectral centroid contour** (tracks tonal register/brightness), **not** polyphonic melody pitch extraction.
- **Priming-delay caveat:** Omitting `firstPtsUs` avoids double-offsetting only when `AudioMirEngine` and `NativeRhythmAudio` decode from sample `0` identically; AAC/Opus encoder priming delay can still differ across decoders or seeks.
- **Cache lifecycle:** `BeatMapData.currentSchemaVersion = 4` (`_v4.json`). Whenever changing analysis parameters or JSON shape, bump the schema version and update `deleteCache` / `pruneOrphanedCaches`.
