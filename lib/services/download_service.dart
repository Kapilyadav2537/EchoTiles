import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/game_models.dart';
import 'beat_map_service.dart';
import 'storage_service.dart';
import 'ytmusic_service.dart';

/// Manages two completely separate audio stores:
/// 1. Permanent offline downloads (`/songs/`): kept until the user deletes them.
/// 2. Last-15 played cache (`/recent_cache/`): strictly keeps at most the 15
///    most recently played online songs (LRU evicted separately from downloads).
class DownloadService {
  static final DownloadService instance = DownloadService._internal();
  DownloadService._internal();

  static const int maxRecentCachedSongs = StorageService.maxRecentSongs;

  /// Download progress for permanent offline downloads (`0.0` .. `1.0`).
  final ValueNotifier<Map<String, double>> progress = ValueNotifier({});

  /// Set of videoIds permanently downloaded in `/songs/`.
  final ValueNotifier<Set<String>> downloadedIds = ValueNotifier({});

  /// Set of videoIds currently cached in the separate `/recent_cache/` store.
  final ValueNotifier<Set<String>> recentCachedIds = ValueNotifier({});

  final Map<String, Future<String?>> _inFlight = {};
  Directory? _songsDir;
  Directory? _recentDir;

  Future<Directory> _ensureDir() async {
    if (_songsDir != null && await _songsDir!.exists()) {
      return _songsDir!;
    }
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/songs');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _songsDir = dir;
    return dir;
  }

  Future<Directory> _ensureRecentCacheDir() async {
    if (_recentDir != null && await _recentDir!.exists()) {
      return _recentDir!;
    }
    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}/recent_cache');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _recentDir = dir;
    return dir;
  }

  Future<void> init() async {
    final permDir = await _ensureDir();
    final permFound = <String>{};
    await for (final entity in permDir.list(followLinks: false)) {
      if (entity is File &&
          (entity.path.endsWith('.m4a') || entity.path.endsWith('.webm'))) {
        final name = entity.uri.pathSegments.last;
        final dot = name.lastIndexOf('.');
        final videoId = dot > 0 ? name.substring(0, dot) : name;
        final stat = await entity.stat();
        if (stat.size > 1024) {
          permFound.add(videoId);
        }
      }
    }
    downloadedIds.value = permFound;

    final recDir = await _ensureRecentCacheDir();
    final recFound = <String>{};
    await for (final entity in recDir.list(followLinks: false)) {
      if (entity is File &&
          (entity.path.endsWith('.m4a') || entity.path.endsWith('.webm'))) {
        final name = entity.uri.pathSegments.last;
        final dot = name.lastIndexOf('.');
        final videoId = dot > 0 ? name.substring(0, dot) : name;
        final stat = await entity.stat();
        if (stat.size > 1024) {
          recFound.add(videoId);
        }
      }
    }
    recentCachedIds.value = recFound;
    await _enforceRecentCacheLimit();
  }

  bool isDownloaded(String? videoId) {
    if (videoId == null || videoId.isEmpty) return false;
    return downloadedIds.value.contains(videoId);
  }

  bool isRecentCached(String? videoId) {
    if (videoId == null || videoId.isEmpty) return false;
    return recentCachedIds.value.contains(videoId);
  }

  bool isDownloading(String? videoId) {
    if (videoId == null || videoId.isEmpty) return false;
    return progress.value.containsKey(videoId);
  }

  double? progressFor(String? videoId) {
    if (videoId == null || videoId.isEmpty) return null;
    return progress.value[videoId];
  }

  /// Checks permanent downloads (`/songs/`) first, then the separate
  /// last-15-played cache (`/recent_cache/`).
  Future<String?> getLocalAudioPath(String? videoId) async {
    if (videoId == null || videoId.isEmpty) return null;
    final dir = await _ensureDir();
    for (final ext in const ['m4a', 'webm']) {
      final f = File('${dir.path}/$videoId.$ext');
      if (await f.exists() && (await f.stat()).size > 1024) {
        if (!downloadedIds.value.contains(videoId)) {
          downloadedIds.value = {...downloadedIds.value, videoId};
        }
        return f.path;
      }
    }
    final rdir = await _ensureRecentCacheDir();
    for (final ext in const ['m4a', 'webm']) {
      final f = File('${rdir.path}/$videoId.$ext');
      if (await f.exists() && (await f.stat()).size > 1024) {
        if (!recentCachedIds.value.contains(videoId)) {
          recentCachedIds.value = {...recentCachedIds.value, videoId};
        }
        return f.path;
      }
    }
    return null;
  }

  void _setProgress(String videoId, double? value) {
    final next = Map<String, double>.from(progress.value);
    if (value == null) {
      next.remove(videoId);
    } else {
      next[videoId] = value.clamp(0.0, 1.0);
    }
    progress.value = next;
  }

  /// Permanently downloads [song] to `/songs/`, adds it to the saved library,
  /// and computes its v2 MIR beat map immediately.
  Future<String?> downloadSong(
    SongItem song, {
    bool autoAnalyze = true,
  }) async {
    final videoId = song.videoId;
    if (videoId == null || videoId.isEmpty) return null;

    final dir = await _ensureDir();
    for (final ext in const ['m4a', 'webm']) {
      final perm = File('${dir.path}/$videoId.$ext');
      if (await perm.exists() && (await perm.stat()).size > 1024) {
        await StorageService.addCustomSong(song);
        return perm.path;
      }
    }

    final inFlight = _inFlight['perm_$videoId'];
    if (inFlight != null) return inFlight;

    final future = _fetchToFile(
      song: song,
      videoId: videoId,
      targetDir: dir,
      savePermanent: true,
      autoAnalyze: autoAnalyze,
    );
    _inFlight['perm_$videoId'] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove('perm_$videoId');
    }
  }

  /// Caches a played online song into `/recent_cache/` (separate from permanent
  /// downloads), keeping only the last 15 played online tracks on disk.
  Future<String?> cacheStreamForPlay(
    SongItem song, {
    void Function(double progress)? onProgress,
    bool forceRefresh = false,
  }) async {
    final videoId = song.videoId;
    if (videoId == null || videoId.isEmpty) return null;

    if (!forceRefresh) {
      final existing = await getLocalAudioPath(videoId);
      if (existing != null) {
        // Touch mtime so LRU eviction respects play recency.
        try {
          if (existing.contains('/recent_cache/')) {
            await File(existing).setLastModified(DateTime.now());
          }
        } catch (_) {}
        onProgress?.call(1.0);
        return existing;
      }
    }

    final inFlight = _inFlight['recent_$videoId'];
    if (inFlight != null) return inFlight;

    final rdir = await _ensureRecentCacheDir();
    final future = _fetchToFile(
      song: song,
      videoId: videoId,
      targetDir: rdir,
      savePermanent: false,
      onProgress: onProgress,
      forceRefreshUrl: forceRefresh,
    );
    _inFlight['recent_$videoId'] = future;
    try {
      final path = await future;
      await _enforceRecentCacheLimit();
      return path;
    } finally {
      _inFlight.remove('recent_$videoId');
    }
  }

  /// Records [song] in the last-15 played list and evicts any overflow cache
  /// files (never touching permanent downloads!).
  Future<void> markSongPlayed(SongItem song) async {
    final evictedIds = await StorageService.recordRecentSong(song);
    if (evictedIds.isNotEmpty) {
      for (final songId in evictedIds) {
        if (songId.startsWith('ytm_')) {
          final vid = songId.substring(4);
          await _deleteFromRecentCacheOnly(vid, songId: songId);
        }
      }
    }
    await _enforceRecentCacheLimit();
  }

  Future<void> clearRecentCache() async {
    await StorageService.clearRecentSongs();
    final rdir = await _ensureRecentCacheDir();
    await for (final entity in rdir.list(followLinks: false)) {
      if (entity is File) {
        try {
          final name = entity.uri.pathSegments.last;
          final dot = name.lastIndexOf('.');
          final vid = dot > 0 ? name.substring(0, dot) : name;
          await entity.delete();
          if (!isDownloaded(vid) && !StorageService.hasCustomSong('ytm_$vid')) {
            await BeatMapService.instance.deleteCache('ytm_$vid');
          }
        } catch (_) {}
      }
    }
    recentCachedIds.value = {};
  }

  Future<void> _deleteFromRecentCacheOnly(
    String videoId, {
    String? songId,
  }) async {
    final rdir = await _ensureRecentCacheDir();
    for (final ext in const ['m4a', 'webm', 'm4a.part', 'webm.part']) {
      final f = File('${rdir.path}/$videoId.$ext');
      if (await f.exists()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
    final next = Set<String>.from(recentCachedIds.value)..remove(videoId);
    recentCachedIds.value = next;

    // Only delete beat map if this song is NOT permanently downloaded or saved.
    final id = songId ?? 'ytm_$videoId';
    if (!isDownloaded(videoId) && !StorageService.hasCustomSong(id)) {
      await BeatMapService.instance.deleteCache(id);
    }
  }

  Future<void> _enforceRecentCacheLimit() async {
    try {
      final rdir = await _ensureRecentCacheDir();
      final files = <File>[];
      await for (final entity in rdir.list(followLinks: false)) {
        if (entity is File && !entity.path.endsWith('.part')) {
          files.add(entity);
        }
      }
      if (files.length <= maxRecentCachedSongs) return;

      final mtimes = <File, DateTime>{};
      for (final f in files) {
        mtimes[f] = (await f.stat()).modified;
      }
      // Oldest first
      files.sort((a, b) => mtimes[a]!.compareTo(mtimes[b]!));
      final toRemove = files.length - maxRecentCachedSongs;
      for (int i = 0; i < toRemove; i++) {
        final f = files[i];
        final name = f.uri.pathSegments.last;
        final dot = name.lastIndexOf('.');
        final vid = dot > 0 ? name.substring(0, dot) : name;
        await f.delete();
        final next = Set<String>.from(recentCachedIds.value)..remove(vid);
        recentCachedIds.value = next;
        if (!isDownloaded(vid) && !StorageService.hasCustomSong('ytm_$vid')) {
          await BeatMapService.instance.deleteCache('ytm_$vid');
        }
      }
    } catch (_) {}
  }

  HttpClient? _downloadClient;

  HttpClient _getDownloadClient() {
    final existing = _downloadClient;
    if (existing != null) return existing;
    final c = HttpClient();
    c.connectionTimeout = const Duration(seconds: 10);
    c.idleTimeout = const Duration(seconds: 25);
    c.maxConnectionsPerHost = 4;
    _downloadClient = c;
    return c;
  }

  Future<String?> _fetchToFile({
    required SongItem song,
    required String videoId,
    required Directory targetDir,
    required bool savePermanent,
    void Function(double progress)? onProgress,
    bool forceRefreshUrl = false,
    bool autoAnalyze = true,
  }) async {
    if (savePermanent) _setProgress(videoId, 0.02);
    File? partFile;

    try {
      // Reuse cached stream URLs and skip the redundant Range probe!
      // Only refresh if the actual download fails with an HTTP error.
      YtmStreamInfo? info;
      HttpClientResponse? resp;
      for (int attempt = 0; attempt < 2; attempt++) {
        final force = forceRefreshUrl || attempt == 1;
        info = await YtMusicService.instance.resolveAudioStream(
          videoId,
          forceRefresh: force,
          verifyReachable: false,
        );
        final client = _getDownloadClient();
        final req = await client.getUrl(Uri.parse(info.url)).timeout(
              const Duration(seconds: 12),
            );
        final r = await req.close().timeout(const Duration(seconds: 12));
        if (r.statusCode >= 200 && r.statusCode < 300) {
          resp = r;
          break;
        }
        await r.drain<void>();
        YtMusicService.instance.invalidateStream(videoId);
        if (attempt == 1) {
          throw YtmException('Download failed (HTTP ${r.statusCode})');
        }
      }
      final streamInfo = info!;
      final downloadResp = resp!;

      final ext = streamInfo.mimeType.contains('webm') ? 'webm' : 'm4a';
      final finalFile = File('${targetDir.path}/$videoId.$ext');
      partFile = File('${targetDir.path}/$videoId.$ext.part');

      if (await partFile.exists()) {
        await partFile.delete();
      }

      final totalBytes = downloadResp.contentLength > 0 ? downloadResp.contentLength : -1;
      int received = 0;
      double lastReported = 0.0;
      final sink = partFile.openWrite();

      await for (final chunk in downloadResp.timeout(const Duration(seconds: 25))) {
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0) {
          final pct = received / totalBytes;
          if (pct - lastReported >= 0.03 || pct >= 0.99) {
            lastReported = pct;
            if (savePermanent) _setProgress(videoId, pct * 0.96);
            onProgress?.call(pct);
          }
        }
      }
      await sink.flush();
      await sink.close();

      if (received < 1024) {
        throw const YtmException('Downloaded file was empty.');
      }

      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await partFile.rename(finalFile.path);
      partFile = null;

      if (savePermanent) {
        _setProgress(videoId, 0.98);
        downloadedIds.value = {...downloadedIds.value, videoId};

        final durSec = streamInfo.durationSeconds ?? song.durationSeconds;
        final savedSong = song.copyWith(durationSeconds: durSec);
        await StorageService.addCustomSong(savedSong);

        if (autoAnalyze) {
          unawaited(
            BeatMapService.instance.getBeatMap(
              savedSong,
              localAudioPath: finalFile.path,
              fallbackDurationMs: durSec != null ? durSec * 1000 : null,
            ),
          );
        }
        _setProgress(videoId, null);
      } else {
        recentCachedIds.value = {...recentCachedIds.value, videoId};
        onProgress?.call(1.0);
      }

      return finalFile.path;
    } catch (e) {
      if (savePermanent) _setProgress(videoId, null);
      if (partFile != null) {
        try {
          if (await partFile.exists()) await partFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// Deletes a permanent offline download (leaving the recent cache alone unless
  /// explicitly removed via [clearRecentCache]).
  Future<void> deleteDownload(String videoId, {String? songId}) async {
    final dir = await _ensureDir();
    for (final ext in const ['m4a', 'webm', 'm4a.part', 'webm.part']) {
      final f = File('${dir.path}/$videoId.$ext');
      if (await f.exists()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
    final next = Set<String>.from(downloadedIds.value)..remove(videoId);
    downloadedIds.value = next;

    final id = songId ?? 'ytm_$videoId';
    if (!isRecentCached(videoId)) {
      await BeatMapService.instance.deleteCache(id);
    }
  }
}
