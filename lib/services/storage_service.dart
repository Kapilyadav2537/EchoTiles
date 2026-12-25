import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/game_models.dart';

class StorageService {
  static const String keyTheme = 'theme_id';
  static const String keyHaptic = 'haptic_enabled';
  static const String keyAllowMistakes = 'allow_mistakes';
  static const String keyFastSpeed = 'fast_speed';
  static const String keySound = 'sound_enabled';
  static const String keyBestCombo = 'best_combo';
  static const String keyCustomSongs = 'custom_songs';
  static const String keyRecentSongs = 'recent_songs_v1';
  static const int maxRecentSongs = 15;
  static const String keyLocale = 'locale_code';
  static const String keyAudioOffsetMs = 'audio_offset_ms';
  static const String keyUsageLogEnabled = 'usage_log_enabled';

  static late SharedPreferences _prefs;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static String getThemeId() {
    return _prefs.getString(keyTheme) ?? 'cyberpunk';
  }

  static Future<void> setThemeId(String themeId) async {
    await _prefs.setString(keyTheme, themeId);
  }

  static String? getLocaleCode() {
    return _prefs.getString(keyLocale);
  }

  static Future<void> setLocaleCode(String? value) async {
    if (value == null) {
      await _prefs.remove(keyLocale);
    } else {
      await _prefs.setString(keyLocale, value);
    }
  }

  static bool getHapticEnabled() {
    return _prefs.getBool(keyHaptic) ?? true;
  }

  static Future<void> setHapticEnabled(bool value) async {
    await _prefs.setBool(keyHaptic, value);
  }

  static bool getAllowMistakes() {
    return _prefs.getBool(keyAllowMistakes) ?? false;
  }

  static Future<void> setAllowMistakes(bool value) async {
    await _prefs.setBool(keyAllowMistakes, value);
  }

  static bool getFastSpeed() {
    return _prefs.getBool(keyFastSpeed) ?? false;
  }

  static Future<void> setFastSpeed(bool value) async {
    await _prefs.setBool(keyFastSpeed, value);
  }

  static bool getSoundEnabled() {
    return _prefs.getBool(keySound) ?? true;
  }

  static Future<void> setSoundEnabled(bool value) async {
    await _prefs.setBool(keySound, value);
  }

  static int getAudioOffsetMs() {
    return (_prefs.getInt(keyAudioOffsetMs) ?? 0).clamp(-300, 300);
  }

  static Future<void> setAudioOffsetMs(int value) async {
    await _prefs.setInt(keyAudioOffsetMs, value.clamp(-300, 300));
  }

  static bool getUsageLogEnabled() {
    return _prefs.getBool(keyUsageLogEnabled) ?? true;
  }

  static Future<void> setUsageLogEnabled(bool value) async {
    await _prefs.setBool(keyUsageLogEnabled, value);
  }

  /// Last selected difficulty mode for [songId]. All 4 modes are always unlocked!
  static SongDifficulty getDifficulty(String songId) {
    final saved = _prefs.getInt('selected_mode_$songId');
    if (saved == null) return SongDifficulty.normal;
    return SongDifficulty.fromIndex(saved);
  }

  static Future<void> setDifficulty(
    String songId,
    SongDifficulty mode,
  ) async {
    await _prefs.setInt('selected_mode_$songId', mode.index);
  }

  /// Speed level starts at 1 (1x) and increments by +1x each time the song is completed.
  static int getSpeedLevel(String songId) {
    final val = _prefs.getInt('speed_level_$songId') ?? 1;
    return val < 1 ? 1 : val;
  }

  static Future<void> setSpeedLevel(String songId, int level) async {
    await _prefs.setInt('speed_level_$songId', level < 1 ? 1 : level);
  }

  static Future<int> incrementSpeedLevel(String songId) async {
    final nextSpeed = getSpeedLevel(songId) + 1;
    await setSpeedLevel(songId, nextSpeed);
    return nextSpeed;
  }

  // ---- Per-mode score / stars / accuracy / combo records ----

  static int getModeHighScore(String songId, SongDifficulty mode) {
    return _prefs.getInt('high_score_${songId}_${mode.id}') ?? 0;
  }

  /// Saves [score] for [mode] and returns true if it beat the mode's record.
  static Future<bool> setModeHighScore(
    String songId,
    SongDifficulty mode,
    int score,
  ) async {
    final current = getModeHighScore(songId, mode);
    final isNewRecord = score > current;
    if (isNewRecord) {
      await _prefs.setInt('high_score_${songId}_${mode.id}', score);
    }
    await setHighScore(songId, score);
    return isNewRecord;
  }

  static int getModeStars(String songId, SongDifficulty mode) {
    return _prefs.getInt('stars_${songId}_${mode.id}') ?? 0;
  }

  static Future<void> setModeStars(
    String songId,
    SongDifficulty mode,
    int stars,
  ) async {
    final current = getModeStars(songId, mode);
    if (stars > current) {
      await _prefs.setInt('stars_${songId}_${mode.id}', stars);
    }
    await setStars(songId, stars);
  }

  static int getModeBestAccuracy(String songId, SongDifficulty mode) {
    return _prefs.getInt('accuracy_${songId}_${mode.id}') ?? 0;
  }

  static Future<void> setModeBestAccuracy(
    String songId,
    SongDifficulty mode,
    int accuracyPercent,
  ) async {
    final current = getModeBestAccuracy(songId, mode);
    if (accuracyPercent > current) {
      await _prefs.setInt(
        'accuracy_${songId}_${mode.id}',
        accuracyPercent.clamp(0, 100),
      );
    }
    await setBestAccuracy(songId, accuracyPercent);
  }

  static int getModeBestCombo(String songId, SongDifficulty mode) {
    return _prefs.getInt('best_combo_${songId}_${mode.id}') ?? 0;
  }

  static Future<void> setModeBestCombo(
    String songId,
    SongDifficulty mode,
    int combo,
  ) async {
    final current = getModeBestCombo(songId, mode);
    if (combo > current) {
      await _prefs.setInt('best_combo_${songId}_${mode.id}', combo);
    }
    await setBestCombo(combo);
  }

  static int getHighScore(String songId) {
    return _prefs.getInt('high_score_$songId') ?? 0;
  }

  static Future<void> setHighScore(String songId, int score) async {
    final current = getHighScore(songId);
    if (score > current) {
      await _prefs.setInt('high_score_$songId', score);
    }
  }

  static int getBestAccuracy(String songId) {
    return _prefs.getInt('accuracy_$songId') ?? 0;
  }

  static Future<void> setBestAccuracy(String songId, int accuracyPercent) async {
    final current = getBestAccuracy(songId);
    if (accuracyPercent > current) {
      await _prefs.setInt('accuracy_$songId', accuracyPercent);
    }
  }

  static int getStars(String songId) {
    return _prefs.getInt('stars_$songId') ?? 0;
  }

  static Future<void> setStars(String songId, int stars) async {
    final current = getStars(songId);
    if (stars > current) {
      await _prefs.setInt('stars_$songId', stars);
    }
  }

  static int getBestCombo() {
    return _prefs.getInt(keyBestCombo) ?? 0;
  }

  static Future<void> setBestCombo(int combo) async {
    final current = getBestCombo();
    if (combo > current) {
      await _prefs.setInt(keyBestCombo, combo);
    }
  }

  static List<SongItem> getCustomSongs() {
    final raw = _prefs.getStringList(keyCustomSongs) ?? [];
    final items = <SongItem>[];
    for (final str in raw) {
      try {
        items.add(SongItem.fromJson(jsonDecode(str) as Map<String, dynamic>));
      } catch (_) {}
    }
    return items;
  }

  static bool hasCustomSong(String songId) {
    return getCustomSongs().any((s) => s.id == songId);
  }

  static Future<void> addCustomSong(SongItem song) async {
    final current = getCustomSongs();
    final existingIdx = current.indexWhere((s) => s.id == song.id);
    if (existingIdx >= 0) {
      current[existingIdx] = song;
    } else {
      current.add(song);
    }
    final raw = current.map((s) => jsonEncode(s.toJson())).toList();
    await _prefs.setStringList(keyCustomSongs, raw);
  }

  static Future<void> removeCustomSong(String songId) async {
    final current = getCustomSongs();
    current.removeWhere((s) => s.id == songId);
    final raw = current.map((s) => jsonEncode(s.toJson())).toList();
    await _prefs.setStringList(keyCustomSongs, raw);
  }

  /// Returns up to the last 15 played songs (most recent first).
  /// Kept completely separate from saved library / downloaded songs.
  static List<SongItem> getRecentSongs() {
    final raw = _prefs.getStringList(keyRecentSongs) ?? [];
    final items = <SongItem>[];
    for (final str in raw) {
      try {
        items.add(SongItem.fromJson(jsonDecode(str) as Map<String, dynamic>));
      } catch (_) {}
    }
    return items.take(maxRecentSongs).toList(growable: false);
  }

  /// Moves [song] to the front of the last-15-played cache.
  /// Returns any song IDs evicted because the list exceeded 15 entries.
  static Future<List<String>> recordRecentSong(SongItem song) async {
    final current = getRecentSongs().toList();
    current.removeWhere((s) => s.id == song.id);
    current.insert(0, song);

    final evictedIds = <String>[];
    while (current.length > maxRecentSongs) {
      evictedIds.add(current.removeLast().id);
    }

    final raw = current.map((s) => jsonEncode(s.toJson())).toList();
    await _prefs.setStringList(keyRecentSongs, raw);
    return evictedIds;
  }

  static Future<void> removeRecentSong(String songId) async {
    final current = getRecentSongs().toList();
    current.removeWhere((s) => s.id == songId);
    final raw = current.map((s) => jsonEncode(s.toJson())).toList();
    await _prefs.setStringList(keyRecentSongs, raw);
  }

  static Future<void> clearRecentSongs() async {
    await _prefs.remove(keyRecentSongs);
  }

  static Future<void> resetHighScores() async {
    final keys = _prefs.getKeys();
    for (final key in keys) {
      if (key.startsWith('high_score_') ||
          key.startsWith('stars_') ||
          key.startsWith('accuracy_') ||
          key.startsWith('best_combo_') ||
          key.startsWith('selected_mode_') ||
          key.startsWith('speed_level_') ||
          key.startsWith('unlocked_stage_') ||
          key.startsWith('active_stage_') ||
          key == keyBestCombo) {
        await _prefs.remove(key);
      }
    }
  }

  static Future<void> resetAll() async {
    await resetHighScores();
  }
}
