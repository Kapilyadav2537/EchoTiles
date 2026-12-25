import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'storage_service.dart';

/// Privacy-first, strictly local append-only usage & performance logger.
///
/// Writes compact JSON Lines (`echotiles_usage.jsonl`) under `<appDocs>/logs/`
/// (auto-rotated above [maxLogBytes]). Never sends data off-device and never
/// records personal info, search queries, or device identifiers.
class UsageLogService {
  static final UsageLogService instance = UsageLogService._internal();
  UsageLogService._internal();

  static const int maxLogBytes = 2 * 1024 * 1024; // 2 MB cap
  static const String _fileName = 'echotiles_usage.jsonl';

  File? _logFile;
  Future<void> _writeChain = Future.value();
  Directory? _overrideDir;

  @visibleForTesting
  void setDirectoryForTesting(Directory? dir) {
    _overrideDir = dir;
    _logFile = null;
  }

  bool get isEnabled => StorageService.getUsageLogEnabled();

  Future<File> _ensureFile() async {
    final cached = _logFile;
    if (cached != null) return cached;
    final base = _overrideDir ?? await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/logs');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File('${dir.path}/$_fileName');
    _logFile = file;
    return file;
  }

  Future<String> getLogPath() async => (await _ensureFile()).path;

  Future<({int bytes, int events})> getStats() async {
    try {
      final f = await _ensureFile();
      if (!await f.exists()) return (bytes: 0, events: 0);
      final bytes = (await f.stat()).size;
      if (bytes == 0) return (bytes: 0, events: 0);
      final lines = await f.readAsLines();
      return (bytes: bytes, events: lines.where((l) => l.trim().isNotEmpty).length);
    } catch (_) {
      return (bytes: 0, events: 0);
    }
  }

  Future<void> clearLog() async {
    _writeChain = _writeChain.then((_) async {
      try {
        final f = await _ensureFile();
        if (await f.exists()) await f.delete();
        final rotated = File('${f.path}.1');
        if (await rotated.exists()) await rotated.delete();
      } catch (_) {}
    });
    return _writeChain;
  }

  void logEvent(String event, Map<String, Object?> data) {
    if (!isEnabled) return;
    final entry = <String, Object?>{
      'ts': DateTime.now().toUtc().toIso8601String(),
      'event': event,
      ...data,
    };
    final line = '${jsonEncode(entry)}\n';
    _writeChain = _writeChain.then((_) async {
      try {
        final f = await _ensureFile();
        if (await f.exists() && (await f.stat()).size >= maxLogBytes) {
          final rotated = File('${f.path}.1');
          if (await rotated.exists()) await rotated.delete();
          await f.rename(rotated.path);
        }
        await f.writeAsString(line, mode: FileMode.append, flush: false);
      } catch (_) {}
    });
  }

  void logSongLoad({
    required bool isOnline,
    required bool cachedAudio,
    required bool cachedBeatMap,
    required int totalMs,
    double? bpm,
    int? notesCount,
    int? dropsCount,
    String? error,
  }) {
    logEvent('song_load', {
      'isOnline': isOnline,
      'cachedAudio': cachedAudio,
      'cachedBeatMap': cachedBeatMap,
      'totalMs': totalMs,
      if (bpm != null) 'bpm': (bpm * 10).round() / 10.0,
      'notesCount': ?notesCount,
      'dropsCount': ?dropsCount,
      'error': ?error,
    });
  }

  void logPlaySession({
    required String mode,
    required int speedLevel,
    required int score,
    required int accuracy,
    required int maxCombo,
    required int perfect,
    required int great,
    required int good,
    required int miss,
    required bool isWin,
    required bool allowMistakes,
    required int audioOffsetMs,
    required bool nativeClock,
    double? avgSignedOffsetMs,
  }) {
    logEvent('play_session', {
      'mode': mode,
      'speedLevel': speedLevel,
      'score': score,
      'accuracy': accuracy,
      'maxCombo': maxCombo,
      'perfect': perfect,
      'great': great,
      'good': good,
      'miss': miss,
      'isWin': isWin,
      'allowMistakes': allowMistakes,
      'audioOffsetMs': audioOffsetMs,
      'nativeClock': nativeClock,
      if (avgSignedOffsetMs != null)
        'avgSignedOffsetMs': (avgSignedOffsetMs * 10).round() / 10.0,
    });
  }

  void logCalibration({
    required int offsetMs,
    required int tapsCount,
  }) {
    logEvent('calibration', {
      'offsetMs': offsetMs,
      'tapsCount': tapsCount,
    });
  }

  void logBgJob({
    required String stage,
    required int durationMs,
    required bool savePermanent,
  }) {
    logEvent('bg_job', {
      'stage': stage,
      'durationMs': durationMs,
      'savePermanent': savePermanent,
    });
  }

  @visibleForTesting
  Future<void> flushForTesting() => _writeChain;
}
