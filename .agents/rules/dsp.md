---
description: DSP math, FFT bin spacing, HPSS limits, and BeatMap v4 schema contract for AudioMirEngine.kt and beat_map_service.dart
---

# DSP & Beat-Map Rules

- **Analysis parameters (`AudioMirEngine.kt` v5):**
  - Resampled mono rate: `22,050 Hz` (must track `MediaCodec.INFO_OUTPUT_FORMAT_CHANGED` for HE-AAC/SBR).
  - `FFT_SIZE = 1024`, `HOP_SIZE = 512` (`~23.22 ms` hop — standard `librosa` `22050/512`, **`21.53 Hz` raw FFT bin spacing**, 5 unique kick bands).
  - Filterbank (`35 Hz – 10.5 kHz`) **deduplicates identical `(lo, hi)` FFT bin pairs** so low-frequency bins are not oversampled across duplicate bands into the vertical HPSS median.
  - Asymmetric librosa-style HPSS: `HPSS_TIME_WIN = 9` (`~209 ms` horizontal harmonic window), `HPSS_FREQ_WIN = 7` (7 unique vertical bands), and margin-weighted Wiener masking (`HPSS_PERC_MARGIN = 1.4`: `M_P = P² / ((1.4·H)² + P²)`).
  - `complexOdf`: computes phase deviation strictly on rising energy bins (`m > 0.01 && m >= prevMag * 1.04`) using `Float` math, then subtracts 25th-percentile floor before robust normalization.
  - `trackBeatsEllisDP`: step range `[0.65τ, 1.48τ]`.
- **Accurate terminology:** The `140–2400 Hz` weighted harmonic log-frequency average is a **harmonic spectral centroid contour** (tracks tonal register/brightness), **not** polyphonic melody pitch extraction.
- **Priming-delay caveat:** Omitting `firstPtsUs` avoids double-offsetting only when `AudioMirEngine` and `NativeRhythmAudio` decode from sample `0` identically; AAC/Opus encoder priming delay can still differ across decoders or seeks.
- **Cache lifecycle:** `BeatMapData.currentSchemaVersion = 5` (`_v5.json`). Whenever changing analysis parameters or JSON shape, bump the schema version and update `deleteCache` / `pruneOrphanedCaches`.
