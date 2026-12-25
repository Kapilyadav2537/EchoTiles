---
name: dsp-benchmark
description: Benchmark MIR beat tracking parameters against a multi-genre test corpus using ffmpeg + numpy (BPM error, onset density, complex-domain baseline).
---

# DSP Benchmark

When tuning `AudioMirEngine.kt`:
1. Decode each test file to `22,050 Hz` mono `f32le` using `ffmpeg -v error -i <file> -f f32le -ac 1 -ar 22050 -`.
2. Verify against multiple genres when available (4-on-the-floor EDM, rubato piano, hip-hop, syncopated jazz, HE-AAC/SBR `.m4a`, Opus `.webm`), not just `Brain Dance.mp3`.
3. Report: frame count, unique band count after `(lo, hi)` deduplication, detected BPM vs expected BPM, `%` of `complexOdf` frames `> 0.6`, and wall-clock time.
4. Keep `AudioMirEngine.kt` constants and `.agents/rules/dsp.md` in sync.
