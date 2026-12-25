---
name: android-device-diag
description: Collect live runtime diagnostics from a connected Android phone via adb for AudioTrack, MediaCodec, BackgroundTaskService, WifiLock, and frame jank.
---

# Android Device Diagnostics

Run these read-only checks when debugging audio sync, background timeouts, or frame jank on a real device:

1. Check device connection: `adb devices -l`
2. Tail filtered logs: `adb logcat -d -s EchoTiles AudioTrack MediaCodec AndroidRuntime`
3. Inspect Wi-Fi lock state when backgrounded: `adb shell dumpsys wifi | grep -i -A 5 -B 2 "WifiLock"`
4. Check 60/120 Hz p95/p99 frame stats: `adb shell dumpsys gfxinfo com.sidhant.echotiles framestats`
5. Optional Android 15 `dataSync` timeout test (revert afterwards):
   - `adb shell am compat enable FGS_INTRODUCE_TIME_LIMITS com.sidhant.echotiles`
   - `adb shell device_config put activity_manager data_sync_fgs_timeout_duration 15000`
