---
description: UI contrast, theme quirks, localization parity, and YouTube Music filter rules
---

# UI, Theme & Localization Rules

- **No hardcoded `Colors.white` / `Colors.white70` for readable text** on theme backgrounds (breaks `Studio Light` `#F4F6FA`). Always use `theme.textPrimary`, `theme.textSecondary`, or `theme.textMuted`.
- **ARB key parity:** Every user-facing string must exist in **both** `lib/l10n/app_en.arb` and `lib/l10n/app_it.arb`. Regenerate with `flutter gen-l10n`.
- **Never call `AppLocalizations.of(context)` inside `initState()`** (crashes immediately with `dependOnInheritedWidgetOfExactType` before mount!). Defer localized initialization to `didChangeDependencies()` / post-frame callback.
- **Genuine-song filter (`ytmusic_service.dart`):**
  - Never use broad substrings like `trump` that false-positive words like `"Trumpet"` (use `\bdonald\s+trump\b`).
  - Keep songs-only discovery (no Videos toggle, no `Top Hits` chip).
  - Document any filter rule that rejects non-`MUSIC_VIDEO_TYPE_ATV` items since some legitimate songs may use other types.
- **Background mini-bar:** `BackgroundJobBar` sits above the `BottomNavigationBar` in `HomeScreen` and tracks `BackgroundSongService.instance.jobs`. Never cancel active jobs in `GameScreen.dispose()`.
