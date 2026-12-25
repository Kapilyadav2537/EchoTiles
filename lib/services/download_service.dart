import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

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
    // Clean up orphaned `_v5.json` beat maps asynchronously so cold start stays instant.
    final savedOnlineIds = StorageService.getCustomSongs()
        .map((s) => s.videoId)
        .whereType<String>()
        .toSet();
    unawaited(
      BeatMapService.instance.pruneOrphanedCaches({
        ...permFound,
        ...recentCachedIds.value,
        ...savedOnlineIds,
      }),
    );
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

  static const int _rangeChunkBytes = 1024 * 1024; // 1 MB chunks bypass YouTube CDN 31 KB/s throttle!
  static const int _maxChunkConcurrency = 2;
  static const String _downloadUserAgent =
      'com.google.visionos.youtube/1.02(RealityDevice14,1; U; CPU visionOS 25_6_0 like Mac OS X; )';

  HttpClient? _downloadClient;

  HttpClient _getDownloadClient() {
    final existing = _downloadClient;
    if (existing != null) return existing;
    final c = HttpClient();
    c.connectionTimeout = const Duration(seconds: 10);
    c.idleTimeout = const Duration(seconds: 25);
    c.maxConnectionsPerHost = 6;
    c.userAgent = _downloadUserAgent;
    _downloadClient = c;
    return c;
  }

  /// Parses total byte length from a `Content-Range: bytes 0-1048575/4250167` header.
  int? _parseTotalFromContentRange(String? header) {
    if (header == null || header.isEmpty) return null;
    final slash = header.lastIndexOf('/');
    if (slash < 0 || slash + 1 >= header.length) return null;
    return int.tryParse(header.substring(slash + 1).trim());
  }

  /// Fetches a single byte range (`[start, end]` inclusive) using the HTTP
  /// `Range` header only (~1.5 MB/s vs 31 KB/s on plain GET!).
  /// NOTE: Never combine `&range=` query param with a `Range` header —
  /// YouTube CDN applies `Range` on top of the query slice, returning HTTP 416!
  Future<({List<int> bytes, int? totalBytes, int statusCode, bool isFullBody})>
      _fetchRangeChunk({
    required String url,
    required int start,
    required int end,
  }) async {
    final client = _getDownloadClient();
    final req = await client.getUrl(Uri.parse(url)).timeout(
          const Duration(seconds: 12),
        );
    req.headers.set('Range', 'bytes=$start-$end');
    final resp = await req.close().timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200 && resp.statusCode != 206) {
      await resp.drain<void>();
      return (
        bytes: const <int>[],
        totalBytes: null,
        statusCode: resp.statusCode,
        isFullBody: false,
      );
    }

    final builder = BytesBuilder(copy: false);
    await for (final chunk in resp.timeout(const Duration(seconds: 20))) {
      builder.add(chunk);
    }
    final bytes = builder.takeBytes();
    final total = _parseTotalFromContentRange(
          resp.headers.value('content-range'),
        ) ??
        (resp.statusCode == 200 ? bytes.length : null);
    return (
      bytes: bytes,
      totalBytes: total,
      statusCode: resp.statusCode,
      isFullBody: resp.statusCode == 200 && start == 0,
    );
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
      // Resolve stream URL (reuses cache unless forceRefreshUrl is set).
      YtmStreamInfo streamInfo = await YtMusicService.instance.resolveAudioStream(
        videoId,
        forceRefresh: forceRefreshUrl,
        verifyReachable: false,
      );

      // Probe & fetch chunk 0 via byte-range (bypasses YouTube's 31 KB/s plain GET throttle!).
      ({List<int> bytes, int? totalBytes, int statusCode, bool isFullBody})
          first = await _fetchRangeChunk(
        url: streamInfo.url,
        start: 0,
        end: _rangeChunkBytes - 1,
      );

      // If cached URL expired/403, refresh once and retry immediately!
      if (first.statusCode != 200 && first.statusCode != 206) {
        YtMusicService.instance.invalidateStream(videoId);
        streamInfo = await YtMusicService.instance.resolveAudioStream(
          videoId,
          forceRefresh: true,
          verifyReachable: false,
        );
        first = await _fetchRangeChunk(
          url: streamInfo.url,
          start: 0,
          end: _rangeChunkBytes - 1,
        );
        if (first.statusCode != 200 && first.statusCode != 206) {
          throw YtmException('Download failed (HTTP ${first.statusCode})');
        }
      }

      final ext = streamInfo.mimeType.contains('webm') ? 'webm' : 'm4a';
      final finalFile = File('${targetDir.path}/$videoId.$ext');
      partFile = File('${targetDir.path}/$videoId.$ext.part');

      // Resume from existing `.part` bytes if a prior download was interrupted!
      int resumeFrom = 0;
      if (!forceRefreshUrl && await partFile.exists()) {
        final existingLen = (await partFile.stat()).size;
        final expectedTotal = first.totalBytes ?? streamInfo.contentLength ?? 0;
        if (existingLen > 0 &&
            expectedTotal > 0 &&
            existingLen < expectedTotal &&
            existingLen >= first.bytes.length) {
          resumeFrom = existingLen;
        }
      }

      final totalBytes = first.totalBytes ?? streamInfo.contentLength ?? 0;
      late final IOSink sink;
      int received;
      if (resumeFrom > 0) {
        sink = partFile.openWrite(mode: FileMode.append);
        received = resumeFrom;
      } else {
        if (await partFile.exists()) {
          await partFile.delete();
        }
        sink = partFile.openWrite();
        sink.add(first.bytes);
        received = first.bytes.length;
      }

      if (totalBytes > 0) {
        final pct = (received / totalBytes).clamp(0.02, 0.99);
        if (savePermanent) _setProgress(videoId, pct * 0.96);
        onProgress?.call(pct);
      }

      // Fetch remaining 1 MB chunks in small parallel batches (2x) in order!
      if (!first.isFullBody && totalBytes > received) {
        final ranges = <({int start, int end})>[];
        int cursor = received;
        while (cursor < totalBytes) {
          final end = (cursor + _rangeChunkBytes - 1) < (totalBytes - 1)
              ? (cursor + _rangeChunkBytes - 1)
              : (totalBytes - 1);
          ranges.add((start: cursor, end: end));
          cursor = end + 1;
        }

        for (int i = 0; i < ranges.length; i += _maxChunkConcurrency) {
          final batch = ranges.skip(i).take(_maxChunkConcurrency).toList();
          final results = await Future.wait(
            batch.map((r) async {
              for (int attempt = 0; attempt < 2; attempt++) {
                final res = await _fetchRangeChunk(
                  url: streamInfo.url,
                  start: r.start,
                  end: r.end,
                );
                if (res.statusCode == 200 || res.statusCode == 206) {
                  return res;
                }
                if (attempt == 1) {
                  throw YtmException(
                    'Download chunk failed (HTTP ${res.statusCode})',
                  );
                }
              }
              throw const YtmException('Download chunk failed.');
            }),
          );
          for (final res in results) {
            sink.add(res.bytes);
            received += res.bytes.length;
          }
          if (totalBytes > 0) {
            final pct = (received / totalBytes).clamp(0.02, 0.99);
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
      // Keep partial `.part` bytes on transient errors so retry resumes seamlessly;
      // only discard when explicitly forcing a fresh URL or file is too tiny.
      if (partFile != null && forceRefreshUrl) {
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
