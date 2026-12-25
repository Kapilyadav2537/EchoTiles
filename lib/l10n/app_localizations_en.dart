// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get tagline => 'TAP TO THE BEAT';

  @override
  String get addSong => 'ADD SONG';

  @override
  String get songName => 'Song Name';

  @override
  String get songNameHint => 'Enter song title';

  @override
  String get chooseAudio => 'Choose Audio';

  @override
  String get cancel => 'CANCEL';

  @override
  String get add => 'ADD';

  @override
  String get addYourSong => 'Add your song';

  @override
  String get howToPlay => 'How to play';

  @override
  String get noSongsYet => 'NO SONGS YET';

  @override
  String get noSongsHint => 'Add your audio files below to start playing!';

  @override
  String bestScoreShort(int score) {
    return 'BEST: $score';
  }

  @override
  String get customArtist => 'Custom';

  @override
  String get settingsTitle => 'SETTINGS';

  @override
  String get hapticsSection => 'HAPTICS';

  @override
  String get hapticFeedback => 'Haptic Feedback';

  @override
  String get gameplaySection => 'GAMEPLAY';

  @override
  String get allowMistakes => 'Allow Mistakes';

  @override
  String get speedSection => 'STARTING SPEED';

  @override
  String get speedNormal => 'Normal';

  @override
  String get speedFast => 'Fast';

  @override
  String get themeSection => 'THEME';

  @override
  String get languageSection => 'LANGUAGE';

  @override
  String get systemDefault => 'System default';

  @override
  String get langEnglish => 'English';

  @override
  String get langItalian => 'Italiano';

  @override
  String get resetHighScores => 'RESET HIGH SCORES';

  @override
  String get resetScoresTitle => 'Reset Scores?';

  @override
  String get resetScoresMessage =>
      'Are you sure you want to reset all saved high scores and stars?';

  @override
  String get reset => 'RESET';

  @override
  String get themeNameClean => 'Studio Light';

  @override
  String get themeNameAmoled => 'AMOLED Prism';

  @override
  String get themeNameCyberpunk => 'Neon Cyber';

  @override
  String get themeNameSynthwave => 'Synthwave';

  @override
  String get themeNameRetroArcade => '8-Bit Arcade';

  @override
  String get themeNameAurora => 'Aurora';

  @override
  String get themeNameCrimson => 'Magma Pulse';

  @override
  String get themeNameSakura => 'Sakura Bloom';

  @override
  String get paused => 'PAUSED';

  @override
  String get resume => 'RESUME';

  @override
  String get home => 'HOME';

  @override
  String get songCompleted => 'SONG COMPLETED!';

  @override
  String get outOfRhythm => 'OUT OF RHYTHM!';

  @override
  String get score => 'Score';

  @override
  String get bestScore => 'Best Score';

  @override
  String get playAgain => 'PLAY AGAIN';

  @override
  String get tryAgain => 'TRY AGAIN';

  @override
  String get start => 'START';

  @override
  String get qualityPerfect => 'PERFECT!';

  @override
  String get qualityGreat => 'GREAT!';

  @override
  String get qualityGood => 'GOOD';

  @override
  String get qualityMiss => 'MISS!';

  @override
  String comboLabel(int combo) {
    return '${combo}x COMBO';
  }

  @override
  String get howToPlayTitle => 'HOW TO PLAY';

  @override
  String get singleTapTitle => 'SINGLE TAP TILES';

  @override
  String get singleTapSubtitle =>
      'Tap each tile right as it hits the bottom line.';

  @override
  String get singleTapPoint1 =>
      'Tap when the tile reaches the white judgment line.';

  @override
  String get singleTapPoint2 =>
      'Tapping closer to the center gives PERFECT! rating.';

  @override
  String get singleTapPoint3 => 'A single tap clears the tile immediately.';

  @override
  String get holdTilesTitle => 'HOLD TILES';

  @override
  String get holdTilesSubtitle =>
      'Identified by the circle head and straight line.';

  @override
  String get holdTilesPoint1 =>
      'Tap the circle head when it hits the line, then keep holding.';

  @override
  String get holdTilesPoint2 =>
      'Holding charges bonus points and builds your combo.';

  @override
  String get holdTilesPoint3 =>
      'Releasing early won\'t cause a game over—any tap or hold is valid!';

  @override
  String get avoidMistakesTitle => 'AVOID MISTAKES';

  @override
  String get avoidMistakesSubtitle => 'Keep your song streak alive.';

  @override
  String get avoidMistakesPoint1 =>
      'Never tap an empty lane where no tile is passing.';

  @override
  String get avoidMistakesPoint2 =>
      'Don\'t let tiles scroll past the bottom without touching them.';

  @override
  String get avoidMistakesPoint3 =>
      'Play with multiple fingers for fast BPM songs.';

  @override
  String get judgmentLine => 'JUDGMENT LINE';

  @override
  String get tap => 'TAP';

  @override
  String get chargingCombo => 'CHARGING COMBO';

  @override
  String get missTriggerTitle => 'MISS TRIGGER';

  @override
  String get missTriggerText =>
      'Tapping empty spaces or letting tiles fall through ends your run immediately.';

  @override
  String get gotItLetsPlay => 'GOT IT, LET\'S PLAY!';

  @override
  String get onlineSearch => 'Search Online Songs';

  @override
  String get searchSongsTitle => 'DISCOVER';

  @override
  String get searchHint => 'Search any song or artist...';

  @override
  String get searchPromptHint =>
      'Search a song or artist, or tap a genre above.';

  @override
  String get recentlyPlayed => 'RECENTLY PLAYED';

  @override
  String get cachedBadge => 'CACHED';

  @override
  String get offlineBadge => 'OFFLINE';

  @override
  String get clearRecent => 'Clear';

  @override
  String get loadMore => 'Load more';

  @override
  String get searchErrorTitle => 'COULDN\'T LOAD SONGS';

  @override
  String get searchEmptyTitle => 'NO MATCHES FOUND';

  @override
  String get searchEmptyHint => 'Try a different song title or artist name.';

  @override
  String get retry => 'RETRY';

  @override
  String get saveToLibrary => 'Save to library';

  @override
  String get savedToLibrary => 'Saved to library';

  @override
  String get removedFromLibrary => 'Removed from library';

  @override
  String get liveNotSupported => 'Live streams cannot be played in Echo Tiles.';

  @override
  String get liveBadge => 'LIVE';

  @override
  String get loadingAudio => 'LOADING AUDIO...';

  @override
  String get streamErrorTitle => 'AUDIO UNAVAILABLE';

  @override
  String get streamErrorHint =>
      'Could not stream this song. Check your connection and try again.';

  @override
  String get beatSyncedBadge => 'BEAT-SYNCED';

  @override
  String get accuracy => 'Accuracy';

  @override
  String speedUpNotice(int prev, int next) {
    return 'SPEED UP: ${prev}x → ${next}x';
  }

  @override
  String get resetSpeedTo1x => 'Reset speed to 1x';

  @override
  String get difficultyLabel => 'Difficulty';

  @override
  String get downloadSong => 'Download for offline play';

  @override
  String get downloaded => 'Downloaded offline';

  @override
  String get downloadFailed => 'Download failed';

  @override
  String get syncSection => 'AUDIO SYNC';

  @override
  String get audioOffsetLabel => 'Touch / Audio Offset';

  @override
  String get audioOffsetHint =>
      'Shift positive if audio plays late (e.g. Bluetooth).';

  @override
  String get preparingAudio => 'PREPARING AUDIO...';

  @override
  String get fetchingSong => 'FETCHING SONG FOR BEAT SYNC...';

  @override
  String get loadingCachedBeats => 'LOADING CACHED BEAT MAP...';

  @override
  String get analyzingBeats => 'ANALYZING BEATS & INSTRUMENTS...';

  @override
  String newModeRecord(String mode) {
    return 'NEW $mode RECORD!';
  }

  @override
  String autoSyncLabel(String delta) {
    return 'Auto-sync ${delta}ms';
  }

  @override
  String get hintEarly => 'EARLY';

  @override
  String get hintLate => 'LATE';

  @override
  String dropsCount(int count) {
    return '$count DROPS';
  }

  @override
  String notesCountLabel(int count) {
    return '$count NOTES';
  }

  @override
  String speedBadgeLabel(int speed) {
    return '${speed}x SPEED';
  }

  @override
  String get overdriveLabel => 'OVERDRIVE 2x';

  @override
  String get runInBackground => 'RUN IN BACKGROUND';

  @override
  String get bgReadyToPlay => 'Ready to play! Tap to jump in.';

  @override
  String get queuedInBackground => 'Preparing in background...';

  @override
  String get tapToCalibrate => 'TAP TO CALIBRATE SYNC';

  @override
  String get calibrationTitle => 'AUDIO SYNC';

  @override
  String get calibrationHint =>
      'Tap the pad right when the ring hits the center dot (120 BPM).';

  @override
  String calibrationSaved(String offset) {
    return 'Estimated offset: ${offset}ms';
  }

  @override
  String calibrationProgress(int current, int total) {
    return 'Tap on the beat: $current/$total';
  }

  @override
  String get bluetoothWarning =>
      'Bluetooth earbuds often add 150–300ms delay. Use speakers/wired or calibrate.';

  @override
  String get calibrationTapPad => 'TAP ON BEAT';

  @override
  String get calibrationSaveOffset => 'SAVE OFFSET';

  @override
  String get calibrationRetry => 'RE-CALIBRATE';

  @override
  String get diagnosticsSection => 'DIAGNOSTICS';

  @override
  String get usageLogToggle => 'Local Usage Log';

  @override
  String usageLogHint(int events, String kb) {
    return 'Stored only on device (echotiles_usage.jsonl) — $events events ($kb KB).';
  }

  @override
  String get clearUsageLog => 'Clear local usage log';

  @override
  String modeBestBanner(String mode) {
    return 'BEST • $mode';
  }

  @override
  String get noRecordYet => 'No score yet';
}
