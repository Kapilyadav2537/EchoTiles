# Roadmap


1. Use a fixed local audio fixture and scripted taps at each scoring boundary in all four modes. Test independent best scores, Allow Mistakes and the 12-sample sync threshold.
2. Profile ten runs on 60 Hz and 120 Hz Android devices. Record startup, late frames and audio underruns. Keep the 99th percentile frame time within one refresh interval and verify cache eviction leaves permanent songs intact.
3. Gate releases on localization generation, Flutter analysis and tests, Android unit tests and a debug build. Test an upgrade with existing scores and a cold offline launch. Retain the previous signed build.
