---
name: innertube-fixtures
description: Validate ytmusic_service.dart parsers and isNonGenuineSong regexes against live or snapshot WEB_REMIX and VISIONOS responses without regressions.
---

# InnerTube Fixtures & Filter Checks

1. Verify `isNonGenuineSong` rejects playlists, mixes, live streams, slowed+reverb, karaoke, parodies, and clips **without** false-positiving real song titles like `"Trumpet"`, `"Trumpets"`, or album releases.
2. Verify `DownloadService` sends `Range: bytes=start-end` header **only** (never combined with `&range=` query param, which triggers `HTTP 416` on YouTube CDN).
3. Run `flutter test test/echotiles_core_test.dart` after any parser or filter change.
