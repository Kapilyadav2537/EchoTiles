import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_it.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('it'),
  ];

  /// No description provided for @tagline.
  ///
  /// In en, this message translates to:
  /// **'TAP TO THE BEAT'**
  String get tagline;

  /// No description provided for @addSong.
  ///
  /// In en, this message translates to:
  /// **'ADD SONG'**
  String get addSong;

  /// No description provided for @songName.
  ///
  /// In en, this message translates to:
  /// **'Song Name'**
  String get songName;

  /// No description provided for @songNameHint.
  ///
  /// In en, this message translates to:
  /// **'Enter song title'**
  String get songNameHint;

  /// No description provided for @chooseAudio.
  ///
  /// In en, this message translates to:
  /// **'Choose Audio'**
  String get chooseAudio;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'CANCEL'**
  String get cancel;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'ADD'**
  String get add;

  /// No description provided for @addYourSong.
  ///
  /// In en, this message translates to:
  /// **'Add your song'**
  String get addYourSong;

  /// No description provided for @howToPlay.
  ///
  /// In en, this message translates to:
  /// **'How to play'**
  String get howToPlay;

  /// No description provided for @noSongsYet.
  ///
  /// In en, this message translates to:
  /// **'NO SONGS YET'**
  String get noSongsYet;

  /// No description provided for @noSongsHint.
  ///
  /// In en, this message translates to:
  /// **'Add your audio files below to start playing!'**
  String get noSongsHint;

  /// No description provided for @bestScoreShort.
  ///
  /// In en, this message translates to:
  /// **'BEST: {score}'**
  String bestScoreShort(int score);

  /// No description provided for @customArtist.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get customArtist;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'SETTINGS'**
  String get settingsTitle;

  /// No description provided for @hapticsSection.
  ///
  /// In en, this message translates to:
  /// **'HAPTICS'**
  String get hapticsSection;

  /// No description provided for @hapticFeedback.
  ///
  /// In en, this message translates to:
  /// **'Haptic Feedback'**
  String get hapticFeedback;

  /// No description provided for @gameplaySection.
  ///
  /// In en, this message translates to:
  /// **'GAMEPLAY'**
  String get gameplaySection;

  /// No description provided for @allowMistakes.
  ///
  /// In en, this message translates to:
  /// **'Allow Mistakes'**
  String get allowMistakes;

  /// No description provided for @speedSection.
  ///
  /// In en, this message translates to:
  /// **'STARTING SPEED'**
  String get speedSection;

  /// No description provided for @speedNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get speedNormal;

  /// No description provided for @speedFast.
  ///
  /// In en, this message translates to:
  /// **'Fast'**
  String get speedFast;

  /// No description provided for @themeSection.
  ///
  /// In en, this message translates to:
  /// **'THEME'**
  String get themeSection;

  /// No description provided for @languageSection.
  ///
  /// In en, this message translates to:
  /// **'LANGUAGE'**
  String get languageSection;

  /// No description provided for @systemDefault.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get systemDefault;

  /// No description provided for @langEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get langEnglish;

  /// No description provided for @langItalian.
  ///
  /// In en, this message translates to:
  /// **'Italiano'**
  String get langItalian;

  /// No description provided for @resetHighScores.
  ///
  /// In en, this message translates to:
  /// **'RESET HIGH SCORES'**
  String get resetHighScores;

  /// No description provided for @resetScoresTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset Scores?'**
  String get resetScoresTitle;

  /// No description provided for @resetScoresMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to reset all saved high scores and stars?'**
  String get resetScoresMessage;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'RESET'**
  String get reset;

  /// No description provided for @themeNameClean.
  ///
  /// In en, this message translates to:
  /// **'Studio Light'**
  String get themeNameClean;

  /// No description provided for @themeNameAmoled.
  ///
  /// In en, this message translates to:
  /// **'AMOLED Prism'**
  String get themeNameAmoled;

  /// No description provided for @themeNameCyberpunk.
  ///
  /// In en, this message translates to:
  /// **'Neon Cyber'**
  String get themeNameCyberpunk;

  /// No description provided for @themeNameSynthwave.
  ///
  /// In en, this message translates to:
  /// **'Synthwave'**
  String get themeNameSynthwave;

  /// No description provided for @themeNameRetroArcade.
  ///
  /// In en, this message translates to:
  /// **'8-Bit Arcade'**
  String get themeNameRetroArcade;

  /// No description provided for @themeNameAurora.
  ///
  /// In en, this message translates to:
  /// **'Aurora'**
  String get themeNameAurora;

  /// No description provided for @themeNameCrimson.
  ///
  /// In en, this message translates to:
  /// **'Magma Pulse'**
  String get themeNameCrimson;

  /// No description provided for @themeNameSakura.
  ///
  /// In en, this message translates to:
  /// **'Sakura Bloom'**
  String get themeNameSakura;

  /// No description provided for @paused.
  ///
  /// In en, this message translates to:
  /// **'PAUSED'**
  String get paused;

  /// No description provided for @resume.
  ///
  /// In en, this message translates to:
  /// **'RESUME'**
  String get resume;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'HOME'**
  String get home;

  /// No description provided for @songCompleted.
  ///
  /// In en, this message translates to:
  /// **'SONG COMPLETED!'**
  String get songCompleted;

  /// No description provided for @outOfRhythm.
  ///
  /// In en, this message translates to:
  /// **'OUT OF RHYTHM!'**
  String get outOfRhythm;

  /// No description provided for @score.
  ///
  /// In en, this message translates to:
  /// **'Score'**
  String get score;

  /// No description provided for @bestScore.
  ///
  /// In en, this message translates to:
  /// **'Best Score'**
  String get bestScore;

  /// No description provided for @playAgain.
  ///
  /// In en, this message translates to:
  /// **'PLAY AGAIN'**
  String get playAgain;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'TRY AGAIN'**
  String get tryAgain;

  /// No description provided for @start.
  ///
  /// In en, this message translates to:
  /// **'START'**
  String get start;

  /// No description provided for @qualityPerfect.
  ///
  /// In en, this message translates to:
  /// **'PERFECT!'**
  String get qualityPerfect;

  /// No description provided for @qualityGreat.
  ///
  /// In en, this message translates to:
  /// **'GREAT!'**
  String get qualityGreat;

  /// No description provided for @qualityGood.
  ///
  /// In en, this message translates to:
  /// **'GOOD'**
  String get qualityGood;

  /// No description provided for @qualityMiss.
  ///
  /// In en, this message translates to:
  /// **'MISS!'**
  String get qualityMiss;

  /// No description provided for @comboLabel.
  ///
  /// In en, this message translates to:
  /// **'{combo}x COMBO'**
  String comboLabel(int combo);

  /// No description provided for @howToPlayTitle.
  ///
  /// In en, this message translates to:
  /// **'HOW TO PLAY'**
  String get howToPlayTitle;

  /// No description provided for @singleTapTitle.
  ///
  /// In en, this message translates to:
  /// **'SINGLE TAP TILES'**
  String get singleTapTitle;

  /// No description provided for @singleTapSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tap each tile right as it hits the bottom line.'**
  String get singleTapSubtitle;

  /// No description provided for @singleTapPoint1.
  ///
  /// In en, this message translates to:
  /// **'Tap when the tile reaches the white judgment line.'**
  String get singleTapPoint1;

  /// No description provided for @singleTapPoint2.
  ///
  /// In en, this message translates to:
  /// **'Tapping closer to the center gives PERFECT! rating.'**
  String get singleTapPoint2;

  /// No description provided for @singleTapPoint3.
  ///
  /// In en, this message translates to:
  /// **'A single tap clears the tile immediately.'**
  String get singleTapPoint3;

  /// No description provided for @holdTilesTitle.
  ///
  /// In en, this message translates to:
  /// **'HOLD TILES'**
  String get holdTilesTitle;

  /// No description provided for @holdTilesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Identified by the circle head and straight line.'**
  String get holdTilesSubtitle;

  /// No description provided for @holdTilesPoint1.
  ///
  /// In en, this message translates to:
  /// **'Tap the circle head when it hits the line, then keep holding.'**
  String get holdTilesPoint1;

  /// No description provided for @holdTilesPoint2.
  ///
  /// In en, this message translates to:
  /// **'Holding charges bonus points and builds your combo.'**
  String get holdTilesPoint2;

  /// No description provided for @holdTilesPoint3.
  ///
  /// In en, this message translates to:
  /// **'Releasing early won\'t cause a game over—any tap or hold is valid!'**
  String get holdTilesPoint3;

  /// No description provided for @avoidMistakesTitle.
  ///
  /// In en, this message translates to:
  /// **'AVOID MISTAKES'**
  String get avoidMistakesTitle;

  /// No description provided for @avoidMistakesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Keep your song streak alive.'**
  String get avoidMistakesSubtitle;

  /// No description provided for @avoidMistakesPoint1.
  ///
  /// In en, this message translates to:
  /// **'Never tap an empty lane where no tile is passing.'**
  String get avoidMistakesPoint1;

  /// No description provided for @avoidMistakesPoint2.
  ///
  /// In en, this message translates to:
  /// **'Don\'t let tiles scroll past the bottom without touching them.'**
  String get avoidMistakesPoint2;

  /// No description provided for @avoidMistakesPoint3.
  ///
  /// In en, this message translates to:
  /// **'Play with multiple fingers for fast BPM songs.'**
  String get avoidMistakesPoint3;

  /// No description provided for @judgmentLine.
  ///
  /// In en, this message translates to:
  /// **'JUDGMENT LINE'**
  String get judgmentLine;

  /// No description provided for @tap.
  ///
  /// In en, this message translates to:
  /// **'TAP'**
  String get tap;

  /// No description provided for @chargingCombo.
  ///
  /// In en, this message translates to:
  /// **'CHARGING COMBO'**
  String get chargingCombo;

  /// No description provided for @missTriggerTitle.
  ///
  /// In en, this message translates to:
  /// **'MISS TRIGGER'**
  String get missTriggerTitle;

  /// No description provided for @missTriggerText.
  ///
  /// In en, this message translates to:
  /// **'Tapping empty spaces or letting tiles fall through ends your run immediately.'**
  String get missTriggerText;

  /// No description provided for @gotItLetsPlay.
  ///
  /// In en, this message translates to:
  /// **'GOT IT, LET\'S PLAY!'**
  String get gotItLetsPlay;

  /// No description provided for @onlineSearch.
  ///
  /// In en, this message translates to:
  /// **'Search Online Songs'**
  String get onlineSearch;

  /// No description provided for @searchSongsTitle.
  ///
  /// In en, this message translates to:
  /// **'DISCOVER'**
  String get searchSongsTitle;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search any song or artist...'**
  String get searchHint;

  /// No description provided for @searchPromptHint.
  ///
  /// In en, this message translates to:
  /// **'Search a song or artist, or tap a genre above.'**
  String get searchPromptHint;

  /// No description provided for @recentlyPlayed.
  ///
  /// In en, this message translates to:
  /// **'RECENTLY PLAYED'**
  String get recentlyPlayed;

  /// No description provided for @cachedBadge.
  ///
  /// In en, this message translates to:
  /// **'CACHED'**
  String get cachedBadge;

  /// No description provided for @offlineBadge.
  ///
  /// In en, this message translates to:
  /// **'OFFLINE'**
  String get offlineBadge;

  /// No description provided for @clearRecent.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearRecent;

  /// No description provided for @loadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get loadMore;

  /// No description provided for @searchErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'COULDN\'T LOAD SONGS'**
  String get searchErrorTitle;

  /// No description provided for @searchEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'NO MATCHES FOUND'**
  String get searchEmptyTitle;

  /// No description provided for @searchEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Try a different song title or artist name.'**
  String get searchEmptyHint;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'RETRY'**
  String get retry;

  /// No description provided for @saveToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Save to library'**
  String get saveToLibrary;

  /// No description provided for @savedToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Saved to library'**
  String get savedToLibrary;

  /// No description provided for @removedFromLibrary.
  ///
  /// In en, this message translates to:
  /// **'Removed from library'**
  String get removedFromLibrary;

  /// No description provided for @liveNotSupported.
  ///
  /// In en, this message translates to:
  /// **'Live streams cannot be played in Echo Tiles.'**
  String get liveNotSupported;

  /// No description provided for @liveBadge.
  ///
  /// In en, this message translates to:
  /// **'LIVE'**
  String get liveBadge;

  /// No description provided for @loadingAudio.
  ///
  /// In en, this message translates to:
  /// **'LOADING AUDIO...'**
  String get loadingAudio;

  /// No description provided for @streamErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'AUDIO UNAVAILABLE'**
  String get streamErrorTitle;

  /// No description provided for @streamErrorHint.
  ///
  /// In en, this message translates to:
  /// **'Could not stream this song. Check your connection and try again.'**
  String get streamErrorHint;

  /// No description provided for @beatSyncedBadge.
  ///
  /// In en, this message translates to:
  /// **'BEAT-SYNCED'**
  String get beatSyncedBadge;

  /// No description provided for @accuracy.
  ///
  /// In en, this message translates to:
  /// **'Accuracy'**
  String get accuracy;

  /// No description provided for @speedUpNotice.
  ///
  /// In en, this message translates to:
  /// **'SPEED UP: {prev}x → {next}x'**
  String speedUpNotice(int prev, int next);

  /// No description provided for @resetSpeedTo1x.
  ///
  /// In en, this message translates to:
  /// **'Reset speed to 1x'**
  String get resetSpeedTo1x;

  /// No description provided for @difficultyLabel.
  ///
  /// In en, this message translates to:
  /// **'Difficulty'**
  String get difficultyLabel;

  /// No description provided for @downloadSong.
  ///
  /// In en, this message translates to:
  /// **'Download for offline play'**
  String get downloadSong;

  /// No description provided for @downloaded.
  ///
  /// In en, this message translates to:
  /// **'Downloaded offline'**
  String get downloaded;

  /// No description provided for @downloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed'**
  String get downloadFailed;

  /// No description provided for @syncSection.
  ///
  /// In en, this message translates to:
  /// **'AUDIO SYNC'**
  String get syncSection;

  /// No description provided for @audioOffsetLabel.
  ///
  /// In en, this message translates to:
  /// **'Touch / Audio Offset'**
  String get audioOffsetLabel;

  /// No description provided for @audioOffsetHint.
  ///
  /// In en, this message translates to:
  /// **'Shift positive if audio plays late (e.g. Bluetooth).'**
  String get audioOffsetHint;

  /// No description provided for @preparingAudio.
  ///
  /// In en, this message translates to:
  /// **'PREPARING AUDIO...'**
  String get preparingAudio;

  /// No description provided for @fetchingSong.
  ///
  /// In en, this message translates to:
  /// **'FETCHING SONG FOR BEAT SYNC...'**
  String get fetchingSong;

  /// No description provided for @loadingCachedBeats.
  ///
  /// In en, this message translates to:
  /// **'LOADING CACHED BEAT MAP...'**
  String get loadingCachedBeats;

  /// No description provided for @analyzingBeats.
  ///
  /// In en, this message translates to:
  /// **'ANALYZING BEATS & INSTRUMENTS...'**
  String get analyzingBeats;

  /// No description provided for @newModeRecord.
  ///
  /// In en, this message translates to:
  /// **'NEW {mode} RECORD!'**
  String newModeRecord(String mode);

  /// No description provided for @autoSyncLabel.
  ///
  /// In en, this message translates to:
  /// **'Auto-sync {delta}ms'**
  String autoSyncLabel(String delta);

  /// No description provided for @hintEarly.
  ///
  /// In en, this message translates to:
  /// **'EARLY'**
  String get hintEarly;

  /// No description provided for @hintLate.
  ///
  /// In en, this message translates to:
  /// **'LATE'**
  String get hintLate;

  /// No description provided for @dropsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} DROPS'**
  String dropsCount(int count);

  /// No description provided for @notesCountLabel.
  ///
  /// In en, this message translates to:
  /// **'{count} NOTES'**
  String notesCountLabel(int count);

  /// No description provided for @speedBadgeLabel.
  ///
  /// In en, this message translates to:
  /// **'{speed}x SPEED'**
  String speedBadgeLabel(int speed);

  /// No description provided for @overdriveLabel.
  ///
  /// In en, this message translates to:
  /// **'OVERDRIVE 2x'**
  String get overdriveLabel;

  /// No description provided for @runInBackground.
  ///
  /// In en, this message translates to:
  /// **'RUN IN BACKGROUND'**
  String get runInBackground;

  /// No description provided for @bgReadyToPlay.
  ///
  /// In en, this message translates to:
  /// **'Ready to play! Tap to jump in.'**
  String get bgReadyToPlay;

  /// No description provided for @queuedInBackground.
  ///
  /// In en, this message translates to:
  /// **'Preparing in background...'**
  String get queuedInBackground;

  /// No description provided for @tapToCalibrate.
  ///
  /// In en, this message translates to:
  /// **'TAP TO CALIBRATE SYNC'**
  String get tapToCalibrate;

  /// No description provided for @calibrationTitle.
  ///
  /// In en, this message translates to:
  /// **'AUDIO SYNC'**
  String get calibrationTitle;

  /// No description provided for @calibrationHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the pad right when the ring hits the center dot (120 BPM).'**
  String get calibrationHint;

  /// No description provided for @calibrationSaved.
  ///
  /// In en, this message translates to:
  /// **'Estimated offset: {offset}ms'**
  String calibrationSaved(String offset);

  /// No description provided for @calibrationProgress.
  ///
  /// In en, this message translates to:
  /// **'Tap on the beat: {current}/{total}'**
  String calibrationProgress(int current, int total);

  /// No description provided for @bluetoothWarning.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth earbuds often add 150–300ms delay. Use speakers/wired or calibrate.'**
  String get bluetoothWarning;

  /// No description provided for @calibrationTapPad.
  ///
  /// In en, this message translates to:
  /// **'TAP ON BEAT'**
  String get calibrationTapPad;

  /// No description provided for @calibrationSaveOffset.
  ///
  /// In en, this message translates to:
  /// **'SAVE OFFSET'**
  String get calibrationSaveOffset;

  /// No description provided for @calibrationRetry.
  ///
  /// In en, this message translates to:
  /// **'RE-CALIBRATE'**
  String get calibrationRetry;

  /// No description provided for @diagnosticsSection.
  ///
  /// In en, this message translates to:
  /// **'DIAGNOSTICS'**
  String get diagnosticsSection;

  /// No description provided for @usageLogToggle.
  ///
  /// In en, this message translates to:
  /// **'Local Usage Log'**
  String get usageLogToggle;

  /// No description provided for @usageLogHint.
  ///
  /// In en, this message translates to:
  /// **'Stored only on device (echotiles_usage.jsonl) — {events} events ({kb} KB).'**
  String usageLogHint(int events, String kb);

  /// No description provided for @clearUsageLog.
  ///
  /// In en, this message translates to:
  /// **'Clear local usage log'**
  String get clearUsageLog;

  /// No description provided for @modeBestBanner.
  ///
  /// In en, this message translates to:
  /// **'BEST • {mode}'**
  String modeBestBanner(String mode);

  /// No description provided for @noRecordYet.
  ///
  /// In en, this message translates to:
  /// **'No score yet'**
  String get noRecordYet;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'it'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'it':
      return AppLocalizationsIt();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
