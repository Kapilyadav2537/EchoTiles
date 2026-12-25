import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/game_models.dart';
import 'beat_map_service.dart';
import 'download_service.dart';
import 'storage_service.dart';

enum SongJobStage {
  queued,
  downloading,
  analyzing,
  ready,
  failed,
}

class SongJob {
  final SongItem song;
  final SongJobStage stage;
  final double progress;
  final bool savePermanent;
  final String? localAudioPath;
  final String? error;
  final DateTime updatedAt;

  const SongJob({
    required this.song,
    required this.stage,
    this.progress = 0.0,
    this.savePermanent = false,
    this.localAudioPath,
    this.error,
    required this.updatedAt,
  });

  bool get isActive =>
      stage == SongJobStage.queued ||
      stage == SongJobStage.downloading ||
      stage == SongJobStage.analyzing;

  String get statusLabel {
    switch (stage) {
      case SongJobStage.queued:
        return 'Queued...';
      case SongJobStage.downloading:
        final pct = (progress * 100).round().clamp(0, 99);
        return 'Downloading $pct%';
      case SongJobStage.analyzing:
        return 'Analyzing beats...';
      case SongJobStage.ready:
        return 'Ready to play!';
      case SongJobStage.failed:
        return error ?? 'Failed';
    }
  }

  SongJob copyWith({
    SongItem? song,
    SongJobStage? stage,
    double? progress,
    bool? savePermanent,
    String? localAudioPath,
    String? error,
    DateTime? updatedAt,
  }) {
    return SongJob(
      song: song ?? this.song,
      stage: stage ?? this.stage,
      progress: progress ?? this.progress,
      savePermanent: savePermanent ?? this.savePermanent,
      localAudioPath: localAudioPath ?? this.localAudioPath,
      error: error ?? this.error,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }
}

/// App-wide background job manager that downloads songs (up to 2 concurrent)
/// and runs MIR beat analysis (1 serialized background worker) **outside** any
/// screen's lifecycle.
///
/// On Android, keeps a lightweight `dataSync` Foreground Service + timed
/// WakeLock alive whenever work is active so jobs continue seamlessly even if
/// the user browses other songs, plays another track, or leaves the app.
class BackgroundSongService {
  static final BackgroundSongService instance =
      BackgroundSongService._internal();
  BackgroundSongService._internal();

  static const int maxConcurrentDownloads = 2;
  static const MethodChannel _bgChannel =
      MethodChannel('com.sidhant.echotiles/background_service');

  final ValueNotifier<Map<String, SongJob>> jobs = ValueNotifier({});

  final Queue<String> _downloadQueue = Queue();
  final Queue<String> _analyzeQueue = Queue();
  final Set<String> _activeDownloads = {};
  bool _isAnalyzing = false;
  final Map<String, Completer<String?>> _readyCompleters = {};
  final Map<String, bool> _dismissedReadyIds = {};
  bool _androidServiceRunning = false;
  DateTime _lastNotifPush = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _autoClearReadyTimer;

  SongJob? jobFor(String songId) => jobs.value[songId];

  int get activeJobCount =>
      jobs.value.values.where((j) => j.isActive).length;

  /// Returns the single most relevant job for the floating mini status bar
  /// (prioritizing active download/analysis, then the newest finished job).
  SongJob? get bannerJob {
    final all = jobs.value.values.toList();
    if (all.isEmpty) return null;

    final active = all.where((j) => j.isActive).toList()
      ..sort((a, b) => a.stage.index.compareTo(b.stage.index));
    if (active.isNotEmpty) {
      // Prefer currently downloading or analyzing over queued.
      final running = active.where((j) => j.stage != SongJobStage.queued);
      return running.isNotEmpty ? running.first : active.first;
    }

    final finished = all
        .where((j) =>
            (j.stage == SongJobStage.ready || j.stage == SongJobStage.failed) &&
            _dismissedReadyIds[j.song.id] != true)
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return finished.isNotEmpty ? finished.first : null;
  }

  void dismissBanner(String songId) {
    final job = jobs.value[songId];
    if (job != null && !job.isActive) {
      _dismissedReadyIds[songId] = true;
      final next = Map<String, SongJob>.from(jobs.value);
      next.remove(songId);
      jobs.value = next;
    }
  }

  void clearCompleted() {
    final next = <String, SongJob>{};
    jobs.value.forEach((k, v) {
      if (v.isActive) next[k] = v;
    });
    jobs.value = next;
  }

  void _setJob(SongJob job) {
    final next = Map<String, SongJob>.from(jobs.value);
    next[job.song.id] = job;
    jobs.value = next;
    _syncForegroundService();
  }

  /// Enqueues [song] for background download (if online and not local) and
  /// MIR v4 beat-map analysis. Safe to call repeatedly — deduplicates in-flight
  /// work automatically and returns a Future that resolves to the local audio
  /// path once BOTH audio and beat map are ready!
  Future<String?> ensurePrepared(
    SongItem song, {
    bool savePermanent = false,
    bool forceRefresh = false,
  }) {
    final existing = jobs.value[song.id];
    _dismissedReadyIds.remove(song.id);

    if (existing != null && existing.isActive && !forceRefresh) {
      if (savePermanent && !existing.savePermanent) {
        _setJob(existing.copyWith(savePermanent: true));
      }
      return _readyCompleters
          .putIfAbsent(song.id, () => Completer<String?>())
          .future;
    }

    if (existing != null &&
        existing.stage == SongJobStage.ready &&
        !forceRefresh &&
        !savePermanent &&
        existing.localAudioPath != null &&
        existing.localAudioPath!.isNotEmpty) {
      return Future.value(existing.localAudioPath);
    }

    final completer = _readyCompleters.putIfAbsent(
      song.id,
      () => Completer<String?>(),
    );

    _setJob(
      SongJob(
        song: song,
        stage: SongJobStage.queued,
        progress: 0.02,
        savePermanent: savePermanent,
        updatedAt: DateTime.now(),
      ),
    );

    if (!_downloadQueue.contains(song.id) &&
        !_activeDownloads.contains(song.id) &&
        !_analyzeQueue.contains(song.id)) {
      _downloadQueue.add(song.id);
    }
    _pumpQueues(forceRefreshIds: forceRefresh ? {song.id} : const {});
    return completer.future;
  }

  /// Enqueues a newly added local song so its beat map is ready before Play.
  void preAnalyzeLocalSong(SongItem song) {
    if (song.assetAudio.isEmpty ||
        song.assetAudio.startsWith('http://') ||
        song.assetAudio.startsWith('https://')) {
      return;
    }
    final existing = jobs.value[song.id];
    if (existing != null && existing.isActive) return;

    _dismissedReadyIds.remove(song.id);
    _setJob(
      SongJob(
        song: song,
        stage: SongJobStage.queued,
        progress: 0.72,
        localAudioPath: song.assetAudio,
        updatedAt: DateTime.now(),
      ),
    );
    if (!_analyzeQueue.contains(song.id)) {
      _analyzeQueue.add(song.id);
    }
    _pumpQueues();
  }

  void _pumpQueues({Set<String> forceRefreshIds = const {}}) {
    // 1. Start up to maxConcurrentDownloads downloads in parallel.
    while (_activeDownloads.length < maxConcurrentDownloads &&
        _downloadQueue.isNotEmpty) {
      final songId = _downloadQueue.removeFirst();
      final job = jobs.value[songId];
      if (job == null) continue;
      _activeDownloads.add(songId);
      unawaited(
        _runDownloadStep(
          job,
          forceRefresh: forceRefreshIds.contains(songId),
        ),
      );
    }

    // 2. Run 1 serialized native MIR beat analysis at a time so CPU stays smooth.
    if (!_isAnalyzing && _analyzeQueue.isNotEmpty) {
      final songId = _analyzeQueue.removeFirst();
      final job = jobs.value[songId];
      if (job == null) {
        _pumpQueues();
        return;
      }
      _isAnalyzing = true;
      unawaited(_runAnalyzeStep(job));
    }
  }

  Future<void> _runDownloadStep(
    SongJob initialJob, {
    bool forceRefresh = false,
  }) async {
    final song = initialJob.song;
    try {
      String? localPath;

      if (song.assetAudio.startsWith('assets/')) {
        _setJob(
          initialJob.copyWith(
            stage: SongJobStage.downloading,
            progress: 0.35,
          ),
        );
        localPath = await BeatMapService.instance.extractAssetToFile(song);
      } else if (song.isOnline) {
        final current = jobs.value[song.id] ?? initialJob;
        final existingPath = await DownloadService.instance.getLocalAudioPath(
          song.videoId,
        );
        final alreadyPermanent =
            DownloadService.instance.isDownloaded(song.videoId);

        if (existingPath != null &&
            !forceRefresh &&
            (!current.savePermanent || alreadyPermanent)) {
          localPath = existingPath;
          if (current.savePermanent) {
            await StorageService.addCustomSong(song);
          }
        } else {
          _setJob(
            current.copyWith(
              stage: SongJobStage.downloading,
              progress: 0.05,
            ),
          );
          if (current.savePermanent) {
            localPath = await DownloadService.instance.downloadSong(
              song,
              autoAnalyze: false,
            );
          } else {
            localPath = await DownloadService.instance.cacheStreamForPlay(
              song,
              forceRefresh: forceRefresh,
              onProgress: (p) {
                final latest = jobs.value[song.id];
                if (latest != null &&
                    latest.stage == SongJobStage.downloading) {
                  _setJob(
                    latest.copyWith(
                      progress: (p * 0.72).clamp(0.05, 0.74),
                    ),
                  );
                }
              },
            );
          }
        }
      } else {
        localPath = song.assetAudio;
      }

      if (localPath == null || localPath.isEmpty) {
        throw Exception('Could not fetch audio file.');
      }

      final latest = jobs.value[song.id] ?? initialJob;
      _setJob(
        latest.copyWith(
          stage: SongJobStage.queued,
          progress: 0.76,
          localAudioPath: localPath,
        ),
      );

      if (!_analyzeQueue.contains(song.id)) {
        _analyzeQueue.add(song.id);
      }
    } catch (e) {
      _finishJobError(song.id, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      _activeDownloads.remove(song.id);
      _pumpQueues();
    }
  }

  Future<void> _runAnalyzeStep(SongJob initialJob) async {
    final song = initialJob.song;
    try {
      final path = initialJob.localAudioPath ?? song.assetAudio;
      final hasCached = await BeatMapService.instance.hasValidCache(song.id);
      final latest = jobs.value[song.id] ?? initialJob;

      _setJob(
        latest.copyWith(
          stage: SongJobStage.analyzing,
          progress: hasCached ? 0.90 : 0.80,
          localAudioPath: path,
        ),
      );

      await BeatMapService.instance.getBeatMap(
        song,
        localAudioPath: path,
        fallbackDurationMs:
            song.durationSeconds != null ? song.durationSeconds! * 1000 : null,
      );

      final done = (jobs.value[song.id] ?? latest).copyWith(
        stage: SongJobStage.ready,
        progress: 1.0,
        localAudioPath: path,
        updatedAt: DateTime.now(),
      );
      _setJob(done);

      final completer = _readyCompleters.remove(song.id);
      if (completer != null && !completer.isCompleted) {
        completer.complete(path);
      }
      _scheduleAutoClearReady();
    } catch (e) {
      _finishJobError(song.id, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      _isAnalyzing = false;
      _pumpQueues();
    }
  }

  void _finishJobError(String songId, String message) {
    final existing = jobs.value[songId];
    if (existing != null) {
      _setJob(
        existing.copyWith(
          stage: SongJobStage.failed,
          error: message,
          updatedAt: DateTime.now(),
        ),
      );
    }
    final completer = _readyCompleters.remove(songId);
    if (completer != null && !completer.isCompleted) {
      completer.completeError(Exception(message));
    }
  }

  void _scheduleAutoClearReady() {
    _autoClearReadyTimer?.cancel();
    _autoClearReadyTimer = Timer(const Duration(seconds: 25), () {
      if (activeJobCount == 0) {
        final next = Map<String, SongJob>.from(jobs.value);
        next.removeWhere((_, j) =>
            j.stage == SongJobStage.ready &&
            DateTime.now().difference(j.updatedAt) >=
                const Duration(seconds: 20));
        if (next.length != jobs.value.length) {
          jobs.value = next;
        }
      }
    });
  }

  void _syncForegroundService() {
    if (kIsWeb || !Platform.isAndroid) return;
    final active = jobs.value.values.where((j) => j.isActive).toList();
    if (active.isEmpty) {
      if (_androidServiceRunning) {
        _androidServiceRunning = false;
        _bgChannel.invokeMethod('stop').catchError((_) {});
      }
      return;
    }

    final now = DateTime.now();
    if (_androidServiceRunning &&
        now.difference(_lastNotifPush) < const Duration(milliseconds: 350)) {
      return;
    }
    _lastNotifPush = now;
    _androidServiceRunning = true;

    final primary = bannerJob ?? active.first;
    final extra = active.length > 1 ? ' (+${active.length - 1} queued)' : '';
    final title = 'Echo Tiles • ${primary.song.title}$extra';
    final text = primary.statusLabel;
    final pct = (primary.progress * 100).round().clamp(0, 100);
    final indeterminate =
        primary.stage == SongJobStage.analyzing ||
        primary.stage == SongJobStage.queued;

    _bgChannel.invokeMethod('update', {
      'title': title,
      'text': text,
      'progress': pct,
      'indeterminate': indeterminate,
    }).catchError((_) {});
  }

  /// Helper solely for unit tests to inspect stage transitions cleanly.
  @visibleForTesting
  void resetForTesting() {
    _downloadQueue.clear();
    _analyzeQueue.clear();
    _activeDownloads.clear();
    _readyCompleters.clear();
    _dismissedReadyIds.clear();
    _isAnalyzing = false;
    _autoClearReadyTimer?.cancel();
    jobs.value = {};
  }
}
