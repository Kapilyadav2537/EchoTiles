import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../models/game_models.dart';

/// Client configuration mirroring YouTube Music's `VISIONOS` InnerTube profiles
/// used by SimpMusic's extraction fallback pipeline (PipePipe -> BravePipe).
class _VisionOsProfile {
  final String label;
  final String clientVersion;
  final String deviceModel;
  final String osVersion;
  final String visitorIdUrl;
  final String hl;
  final String gl;
  final String userAgentCountry;
  final String visitorIdAcceptLanguage;
  final String playerAcceptLanguage;

  const _VisionOsProfile({
    required this.label,
    required this.clientVersion,
    required this.deviceModel,
    required this.osVersion,
    required this.visitorIdUrl,
    required this.hl,
    required this.gl,
    required this.userAgentCountry,
    required this.visitorIdAcceptLanguage,
    required this.playerAcceptLanguage,
  });

  String get userAgent {
    final osShort = osVersion.split('.').take(3).join('_');
    return 'com.google.visionos.youtube/$clientVersion'
        '($deviceModel; U; CPU visionOS $osShort like Mac OS X; $userAgentCountry)';
  }

  static const pipePipe = _VisionOsProfile(
    label: 'VISIONOS-1.02',
    clientVersion: '1.02',
    deviceModel: 'RealityDevice14,1',
    osVersion: '25.6.0.23O471',
    visitorIdUrl: 'https://youtubei.googleapis.com/youtubei/v1/visitor_id',
    hl: 'en',
    gl: 'GB',
    userAgentCountry: '',
    visitorIdAcceptLanguage: 'en-GB, en;q=0.9',
    playerAcceptLanguage: 'en',
  );

  static const bravePipe = _VisionOsProfile(
    label: 'VISIONOS-1.04',
    clientVersion: '1.04',
    deviceModel: 'RealityDevice17,1',
    osVersion: '26.6.0.23O770',
    visitorIdUrl: 'https://www.youtube.com/youtubei/v1/visitor_id',
    hl: 'en-GB',
    gl: 'GB',
    userAgentCountry: 'GB',
    visitorIdAcceptLanguage: 'en-GB, en;q=0.9',
    playerAcceptLanguage: 'en-GB, en;q=0.9',
  );

  static const List<_VisionOsProfile> fallbackOrder = [pipePipe, bravePipe];
}

class _CachedVisitor {
  final String data;
  final DateTime fetchedAt;

  const _CachedVisitor(this.data, this.fetchedAt);

  bool get isFresh =>
      DateTime.now().difference(fetchedAt) < const Duration(minutes: 30);
}

class YtmSongResult {
  final String videoId;
  final String title;
  final String artist;
  final String? album;
  final int? durationSeconds;
  final String? thumbnailUrl;
  final bool isLive;
  final bool isExplicit;
  final String? musicVideoType;

  const YtmSongResult({
    required this.videoId,
    required this.title,
    required this.artist,
    this.album,
    this.durationSeconds,
    this.thumbnailUrl,
    this.isLive = false,
    this.isExplicit = false,
    this.musicVideoType,
  });

  String get songId => 'ytm_$videoId';

  String get formattedDuration {
    final total = durationSeconds;
    if (total == null || total <= 0) return '';
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    final secStr = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:$secStr';
    }
    return '$minutes:$secStr';
  }

  SongItem toSongItem() {
    final notesCount = durationSeconds != null && durationSeconds! > 0
        ? (durationSeconds! * 2.3).round().clamp(60, 5000)
        : 220;
    return SongItem(
      id: songId,
      title: title,
      artist: artist,
      assetAudio: '',
      bpm: 120.0,
      notesCount: notesCount,
      videoId: videoId,
      thumbnailUrl: thumbnailUrl,
      durationSeconds: durationSeconds,
      album: album,
    );
  }
}

class YtmSearchResponse {
  final List<YtmSongResult> items;
  final String? continuation;

  const YtmSearchResponse({
    required this.items,
    this.continuation,
  });
}

class YtmStreamInfo {
  final String videoId;
  final String url;
  final String mimeType;
  final int itag;
  final int? bitrate;
  final int? contentLength;
  final int? durationSeconds;
  final DateTime expiresAt;
  final String sourceLabel;

  const YtmStreamInfo({
    required this.videoId,
    required this.url,
    required this.mimeType,
    required this.itag,
    required this.expiresAt,
    required this.sourceLabel,
    this.bitrate,
    this.contentLength,
    this.durationSeconds,
  });

  /// Treat a URL as expired 5 minutes early so playback never hits a 403 mid-song.
  bool get isExpired =>
      DateTime.now().isAfter(expiresAt.subtract(const Duration(minutes: 5)));
}

class YtmException implements Exception {
  final String message;

  const YtmException(this.message);

  @override
  String toString() => message;
}

/// Pure-Dart YouTube Music InnerTube service inspired by SimpMusic's
/// `kotlinYtmusicScraper`:
/// - Search & suggestions via `WEB_REMIX` (`music.youtube.com/youtubei/v1/`)
/// - Direct unencrypted audio stream resolution via `VISIONOS` profiles
///   (`visitor_id` -> `player`) with multi-tier fallback and range-based verification.
class YtMusicService {
  static final YtMusicService instance = YtMusicService._internal();

  YtMusicService._internal();

  static const String _webRemixBaseUrl = 'https://music.youtube.com/youtubei/v1';
  static const String _webRemixClientVersion = '1.20260304.03.00';
  static const String _webRemixUserAgent =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
      'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36';
  static const String _filterSong = 'EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D';
  static const String _nonceAlphabet =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_';
  static const Duration _requestTimeout = Duration(seconds: 10);

  /// Preferred AAC/M4A itags first (best cross-device compatibility with
  /// Android MediaPlayer/audioplayers), then Opus/WebM fallbacks.
  static const List<int> _preferredAudioItags = [140, 139, 141, 251, 250, 249];

  final Random _rng = Random.secure();
  final Map<String, _CachedVisitor> _visitorCache = {};
  final Map<String, YtmStreamInfo> _streamCache = {};
  final Map<String, Future<YtmStreamInfo>> _inFlightStreams = {};
  HttpClient? _sharedClient;

  HttpClient _getHttpClient() {
    final existing = _sharedClient;
    if (existing != null) return existing;
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 8);
    client.idleTimeout = const Duration(seconds: 25);
    client.maxConnectionsPerHost = 6;
    _sharedClient = client;
    return client;
  }

  String _nonce(int length) {
    final buf = StringBuffer();
    for (int i = 0; i < length; i++) {
      buf.write(_nonceAlphabet[_rng.nextInt(_nonceAlphabet.length)]);
    }
    return buf.toString();
  }

  Map<String, String> get _webRemixHeaders => const {
        'Content-Type': 'application/json',
        'User-Agent': _webRemixUserAgent,
        'Referer': 'https://music.youtube.com/',
        'Origin': 'https://music.youtube.com',
        'X-Goog-Api-Format-Version': '1',
        'X-YouTube-Client-Name': '1',
        'X-YouTube-Client-Version': _webRemixClientVersion,
        'Accept-Language': 'en-US,en;q=0.9',
      };

  Map<String, dynamic> get _webRemixContext => const {
        'client': {
          'clientName': 'WEB_REMIX',
          'clientVersion': _webRemixClientVersion,
          'gl': 'US',
          'hl': 'en',
        },
      };

  Future<Map<String, dynamic>> _postJson(
    String url,
    Map<String, dynamic> body,
    Map<String, String> headers,
  ) async {
    final client = _getHttpClient();
    try {
      final req = await client.postUrl(Uri.parse(url)).timeout(_requestTimeout);
      headers.forEach((k, v) => req.headers.set(k, v));
      final bytes = utf8.encode(jsonEncode(body));
      req.contentLength = bytes.length;
      req.add(bytes);

      final resp = await req.close().timeout(_requestTimeout);
      final text = await resp.transform(utf8.decoder).join().timeout(_requestTimeout);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw YtmException('Request failed (HTTP ${resp.statusCode})');
      }
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      throw const YtmException('Unexpected response format');
    } on TimeoutException {
      throw const YtmException('Connection timed out. Please try again.');
    } on SocketException {
      throw const YtmException('No internet connection.');
    }
  }

  Future<String> _getText(String url, Map<String, String> headers) async {
    final client = _getHttpClient();
    final req = await client.getUrl(Uri.parse(url)).timeout(_requestTimeout);
    headers.forEach((k, v) => req.headers.set(k, v));
    final resp = await req.close().timeout(_requestTimeout);
    final text = await resp.transform(utf8.decoder).join().timeout(_requestTimeout);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw YtmException('Request failed (HTTP ${resp.statusCode})');
    }
    return text;
  }

  /// Verifies stream playability using a small byte-range GET rather than HEAD,
  /// because YouTube's CDN often rejects HEAD requests with HTTP 403 while
  /// serving Range GETs with HTTP 206.
  Future<bool> _verifyStreamReachable(String url) async {
    final client = _getHttpClient();
    try {
      final req = await client.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 6));
      req.headers.set('Range', 'bytes=0-1023');
      final resp = await req.close().timeout(const Duration(seconds: 6));
      await resp.drain<void>();
      return resp.statusCode == 200 || resp.statusCode == 206;
    } catch (_) {
      return false;
    }
  }

  Future<YtmSearchResponse> searchSongs(
    String query, {
    String? continuation,
  }) async {
    final trimmed = query.trim();
    if (continuation == null && trimmed.isEmpty) {
      return const YtmSearchResponse(items: []);
    }

    final uri = Uri.parse('$_webRemixBaseUrl/search').replace(
      queryParameters: {
        'prettyPrint': 'false',
        if (continuation != null && continuation.isNotEmpty) ...{
          'continuation': continuation,
          'ctoken': continuation,
        },
      },
    );

    final body = <String, dynamic>{
      'context': _webRemixContext,
      if (continuation == null) ...{
        'query': trimmed,
        'params': _filterSong,
      },
    };

    final json = await _postJson(uri.toString(), body, _webRemixHeaders);
    return _parseSearchResponse(json, isContinuation: continuation != null);
  }

  Future<List<String>> getSearchSuggestions(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    try {
      final json = await _postJson(
        '$_webRemixBaseUrl/music/get_search_suggestions?prettyPrint=false',
        {
          'context': _webRemixContext,
          'input': trimmed,
        },
        _webRemixHeaders,
      );
      final suggestions = _parseSuggestions(json);
      if (suggestions.isNotEmpty) return suggestions;
    } catch (_) {}

    // Fallback to public YouTube suggest endpoint.
    try {
      final uri = Uri.https('suggestqueries.google.com', '/complete/search', {
        'client': 'firefox',
        'ds': 'yt',
        'q': trimmed,
      });
      final text = await _getText(uri.toString(), {
        'User-Agent': _webRemixUserAgent,
      });
      final decoded = jsonDecode(text);
      if (decoded is List && decoded.length >= 2 && decoded[1] is List) {
        return (decoded[1] as List)
            .whereType<String>()
            .take(8)
            .toList(growable: false);
      }
    } catch (_) {}

    return const [];
  }

  List<String> _parseSuggestions(Map<String, dynamic> json) {
    final results = <String>[];
    final contents = json['contents'];
    if (contents is! List) return results;
    for (final section in contents) {
      final items = _asList(_asMap(section)?['searchSuggestionsSectionRenderer']?['contents']);
      for (final item in items) {
        final runs = _asList(
          _asMap(item)?['searchSuggestionRenderer']?['suggestion']?['runs'],
        );
        final text = runs
            .map((r) => _asMap(r)?['text'])
            .whereType<String>()
            .join();
        if (text.isNotEmpty && !results.contains(text)) {
          results.add(text);
        }
      }
    }
    return results.take(8).toList(growable: false);
  }

  /// Strict genuine single-song duration bounds (1:15 to 8:00).
  /// Filters out intros/clips/teasers and long DJ mixes/playlists/albums.
  static const int maxSingleSongSeconds = 480;
  static const int minSingleSongSeconds = 75;

  /// Matches playlists, full albums, DJ mixes, compilations, and SEO spam.
  static final RegExp _collectionOrSpamPattern = RegExp(
    r'\b('
    r'full\s*album|complete\s*album|entire\s*album|album\s*mix|'
    r'non[\s-]*stop|jukebox|playlist|megamix|mega\s*mix|'
    r'continuous\s*mix|dj\s*mix|party\s*mix|workout\s*mix|gym\s*mix|'
    r'power\s*mix|study\s*mix|sleep\s*mix|chill\s*mix|lofi\s*mix|lo-fi\s*mix|'
    r'club\s*mix|club\s*anthems|mashup|medley|'
    r'best\s*of|greatest\s*hits|compilation|collection|all\s*songs|'
    r'back\s*to\s*back|popular\s*songs|evergreen\s*hits|superhit|'
    r'blockbuster\s*hits|full\s*soundtrack|full\s*ost|'
    r'top\s*\d+|vol\.\s*\d+|'
    r'\d+\s*(hr|hrs|hour|hours|min|mins|minutes)\b|'
    r'20\d{2}\s*(hits|mix|songs|playlist|music|anthems)'
    r')\b',
    caseSensitive: false,
  );

  /// Matches derivative/UGC/non-genuine song uploads that YouTube Music still
  /// occasionally tags as MUSIC_VIDEO_TYPE_ATV.
  static final RegExp _nonGenuineUploadPattern = RegExp(
    r'\b('
    r'slowed|reverb|sped\s*up|speed\s*up|nightcore|daycore|'
    r'8d\s*audio|bass\s*boosted|super\s*bass|heavy\s*bass|'
    r'best\s*part|karaoke|ringtone|loop|tiktok|reels|shorts|'
    r'whatsapp|status|parody|meme|funny|reaction|podcast|interview|'
    r'trailer|teaser|snippet|lyric\s*video|lyrics\s*video|'
    r'official\s*video|music\s*video|live\s*at|live\s*performance|'
    r'concert|unplugged|cover\s*by|piano\s*cover|guitar\s*cover|'
    r'drum\s*cover|vocal\s*cover|instrumental\s*cover|tribute|'
    r'meditation|relaxing|study\s*music|sleep\s*music|workout\s*music|'
    r'fitness|cardio|zumba|jive|\d+\s*bpm|donald\s+trump'
    r')\b',
    caseSensitive: false,
  );

  static final RegExp _spamSeparators = RegExp(r'\|');

  /// Returns true when a track is NOT a genuine single song (e.g., playlists,
  /// compilations, DJ mixes, slowed/reverb edits, parodies, covers, clips).
  static bool isNonGenuineSong({
    required String title,
    String? album,
    String? artist,
    int? durationSeconds,
    bool isLive = false,
    String? musicVideoType,
  }) {
    if (isLive) return true;

    // Require official Audio Track Version whenever YouTube reports musicVideoType.
    if (musicVideoType != null &&
        musicVideoType.isNotEmpty &&
        musicVideoType != 'MUSIC_VIDEO_TYPE_ATV') {
      return true;
    }

    if (durationSeconds != null) {
      if (durationSeconds > maxSingleSongSeconds ||
          durationSeconds < minSingleSongSeconds) {
        return true;
      }
    }

    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty || cleanTitle.length > 82) return true;
    if (_spamSeparators.hasMatch(cleanTitle)) return true;

    // Reject SEO ALL-CAPS multi-word titles (e.g. "EDM DROP TRANCE MEGA BASS")
    final letters = cleanTitle.replaceAll(RegExp(r'[^A-Za-z]'), '');
    if (letters.length >= 14 && letters == letters.toUpperCase()) {
      return true;
    }

    if (_collectionOrSpamPattern.hasMatch(cleanTitle) ||
        _nonGenuineUploadPattern.hasMatch(cleanTitle)) {
      return true;
    }

    if (album != null && album.isNotEmpty) {
      if (_spamSeparators.hasMatch(album) ||
          _collectionOrSpamPattern.hasMatch(album) ||
          _nonGenuineUploadPattern.hasMatch(album)) {
        return true;
      }
    }

    if (artist != null && artist.isNotEmpty) {
      final lowArtist = artist.toLowerCase();
      if (lowArtist.contains('production') && cleanTitle.length > 35) {
        return true;
      }
    }

    return false;
  }

  String _normalizeKey(String title, String artist) {
    final baseTitle = title
        .toLowerCase()
        .replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), '')
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
    final baseArtist = artist
        .toLowerCase()
        .split(',')
        .first
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
    return '$baseTitle|$baseArtist';
  }

  YtmSearchResponse _parseSearchResponse(
    Map<String, dynamic> json, {
    required bool isContinuation,
  }) {
    final items = <YtmSongResult>[];
    final seenIds = <String>{};
    final seenKeys = <String>{};
    String? nextContinuation;

    void addIfGenuine(YtmSongResult? parsed) {
      if (parsed == null) return;
      if (isNonGenuineSong(
        title: parsed.title,
        album: parsed.album,
        artist: parsed.artist,
        durationSeconds: parsed.durationSeconds,
        isLive: parsed.isLive,
        musicVideoType: parsed.musicVideoType,
      )) {
        return;
      }
      final normKey = _normalizeKey(parsed.title, parsed.artist);
      if (!seenIds.add(parsed.videoId) || !seenKeys.add(normKey)) {
        return;
      }
      items.add(parsed);
    }

    if (isContinuation) {
      final shelf = _asMap(
        _asMap(json['continuationContents'])?['musicShelfContinuation'],
      );
      if (shelf != null) {
        for (final raw in _asList(shelf['contents'])) {
          final renderer = _asMap(_asMap(raw)?['musicResponsiveListItemRenderer']);
          addIfGenuine(_parseSongRenderer(renderer));
        }
        nextContinuation = _extractContinuation(shelf['continuations']);
      }
    } else {
      final tabs = _asList(
        _asMap(_asMap(json['contents'])?['tabbedSearchResultsRenderer'])?['tabs'],
      );
      final sections = _asList(
        _asMap(
          _asMap(_asMap(tabs.isNotEmpty ? tabs.first : null)?['tabRenderer'])?['content'],
        )?['sectionListRenderer']?['contents'],
      );
      for (final section in sections) {
        final shelf = _asMap(_asMap(section)?['musicShelfRenderer']);
        if (shelf == null) continue;
        for (final raw in _asList(shelf['contents'])) {
          final renderer = _asMap(_asMap(raw)?['musicResponsiveListItemRenderer']);
          addIfGenuine(_parseSongRenderer(renderer));
        }
        nextContinuation ??= _extractContinuation(shelf['continuations']);
      }
    }

    return YtmSearchResponse(items: items, continuation: nextContinuation);
  }

  String? _extractContinuation(dynamic continuations) {
    final list = _asList(continuations);
    for (final entry in list) {
      final token = _asMap(_asMap(entry)?['nextContinuationData'])?['continuation'];
      if (token is String && token.isNotEmpty) return token;
    }
    return null;
  }

  YtmSongResult? _parseSongRenderer(Map<String, dynamic>? renderer) {
    if (renderer == null) return null;

    // SimpMusic checks three locations because YouTube Music moved videoId
    // across responses in 2026.
    final videoId = _asString(_asMap(renderer['playlistItemData'])?['videoId']) ??
        _asString(
          _asMap(
            _asMap(
              _asMap(
                _asMap(_asMap(renderer['overlay'])?['musicItemThumbnailOverlayRenderer'])?['content'],
              )?['musicPlayButtonRenderer'],
            )?['playNavigationEndpoint'],
          )?['watchEndpoint']?['videoId'],
        ) ??
        _extractFirstRunWatchVideoId(renderer['flexColumns']);

    if (videoId == null || videoId.isEmpty) return null;

    final flexColumns = _asList(renderer['flexColumns']);
    final titleRuns = _runsForColumn(flexColumns, 0);
    final title = _asString(_asMap(titleRuns.isNotEmpty ? titleRuns.first : null)?['text']);
    if (title == null || title.isEmpty) return null;

    final secondaryRuns = _runsForColumn(flexColumns, 1);
    final segments = _splitRunsBySeparator(secondaryRuns);

    final artists = <String>[];
    String? album;
    int? durationSeconds;

    int startSeg = 0;
    if (segments.isNotEmpty) {
      final firstText = segments.first
          .map((r) => _asString(r['text']) ?? '')
          .join()
          .trim()
          .toLowerCase();
      if (segments.length > 1 &&
          (firstText == 'song' ||
              firstText == 'video' ||
              firstText == 'single' ||
              firstText == 'ep' ||
              firstText == 'podcast')) {
        startSeg = 1;
      }
    }

    if (segments.length > startSeg) {
      for (final run in segments[startSeg]) {
        final text = _asString(run['text']);
        if (text == null) continue;
        final t = text.trim();
        if (t.isEmpty || t == ',' || t == '&' || t == '•') continue;
        artists.add(t);
      }
    }

    for (int i = startSeg + 1; i < segments.length; i++) {
      final segText = segments[i]
          .map((r) => _asString(r['text']) ?? '')
          .join()
          .trim();
      if (segText.isEmpty) continue;
      final parsedDur = _parseDuration(segText);
      if (parsedDur != null) {
        durationSeconds = parsedDur;
      } else if (album == null) {
        final hasAlbumEndpoint = segments[i].any(
          (r) => _asMap(_asMap(r['navigationEndpoint'])?['browseEndpoint']) != null,
        );
        if (hasAlbumEndpoint ||
            (!segText.toLowerCase().contains('play') &&
                !segText.toLowerCase().contains('view'))) {
          album = segText;
        }
      }
    }

    final badges = _asList(renderer['badges']);
    final isLive = badges.any((b) => _asMap(b)?['liveBadgeRenderer'] != null);
    final isExplicit = badges.any(
      (b) =>
          _asString(_asMap(_asMap(b)?['musicInlineBadgeRenderer'])?['icon']?['iconType']) ==
          'MUSIC_EXPLICIT_BADGE',
    );

    final thumbnailUrl = _pickBestThumbnail(renderer['thumbnail']);
    final musicVideoType = _extractMusicVideoType(renderer);

    return YtmSongResult(
      videoId: videoId,
      title: title,
      artist: artists.isEmpty ? 'YouTube Music' : artists.join(', '),
      album: album,
      durationSeconds: durationSeconds,
      thumbnailUrl: thumbnailUrl,
      isLive: isLive,
      isExplicit: isExplicit,
      musicVideoType: musicVideoType,
    );
  }

  String? _extractMusicVideoType(Map<String, dynamic> renderer) {
    String? readFromWatchEndpoint(dynamic endpoint) {
      return _asString(
        _asMap(
          _asMap(endpoint)?['watchEndpoint']?['watchEndpointMusicSupportedConfigs'],
        )?['watchEndpointMusicConfig']?['musicVideoType'],
      );
    }

    final fromNav = readFromWatchEndpoint(renderer['navigationEndpoint']);
    if (fromNav != null && fromNav.isNotEmpty) return fromNav;

    final fromOverlay = readFromWatchEndpoint(
      _asMap(
        _asMap(
          _asMap(_asMap(renderer['overlay'])?['musicItemThumbnailOverlayRenderer'])?['content'],
        )?['musicPlayButtonRenderer'],
      )?['playNavigationEndpoint'],
    );
    if (fromOverlay != null && fromOverlay.isNotEmpty) return fromOverlay;

    final runs = _runsForColumn(_asList(renderer['flexColumns']), 0);
    if (runs.isNotEmpty) {
      return readFromWatchEndpoint(_asMap(runs.first)?['navigationEndpoint']);
    }
    return null;
  }

  String? _extractFirstRunWatchVideoId(dynamic flexColumns) {
    final runs = _runsForColumn(_asList(flexColumns), 0);
    for (final run in runs) {
      final vid = _asString(
        _asMap(_asMap(_asMap(run)?['navigationEndpoint'])?['watchEndpoint'])?['videoId'],
      );
      if (vid != null && vid.isNotEmpty) return vid;
    }
    return null;
  }

  List<dynamic> _runsForColumn(List<dynamic> flexColumns, int index) {
    if (index >= flexColumns.length) return const [];
    return _asList(
      _asMap(
        _asMap(flexColumns[index])?['musicResponsiveListItemFlexColumnRenderer'],
      )?['text']?['runs'],
    );
  }

  List<List<Map<String, dynamic>>> _splitRunsBySeparator(List<dynamic> runs) {
    final groups = <List<Map<String, dynamic>>>[];
    var current = <Map<String, dynamic>>[];
    for (final raw in runs) {
      final map = _asMap(raw);
      if (map == null) continue;
      final text = _asString(map['text']) ?? '';
      if (text.trim() == '•') {
        if (current.isNotEmpty) {
          groups.add(current);
          current = [];
        }
      } else {
        current.add(map);
      }
    }
    if (current.isNotEmpty) {
      groups.add(current);
    }
    return groups;
  }

  String? _pickBestThumbnail(dynamic thumbnailField) {
    final thumbs = _asList(
      _asMap(
        _asMap(_asMap(thumbnailField)?['musicThumbnailRenderer'])?['thumbnail'],
      )?['thumbnails'],
    );
    if (thumbs.isEmpty) return null;
    Map<String, dynamic>? best;
    int bestArea = -1;
    for (final raw in thumbs) {
      final map = _asMap(raw);
      if (map == null) continue;
      final url = _asString(map['url']);
      if (url == null || url.isEmpty) continue;
      final w = _asInt(map['width']) ?? 0;
      final h = _asInt(map['height']) ?? 0;
      final area = w * h;
      if (area >= bestArea) {
        bestArea = area;
        best = map;
      }
    }
    final url = _asString(best?['url']);
    if (url == null) return null;
    // Request a slightly crisper square thumbnail when Google serves lh3/yt3 size tags.
    return url
        .replaceAll(RegExp(r'=w\d+-h\d+-l\d+-rj'), '=w240-h240-l90-rj');
  }

  int? _parseDuration(String text) {
    final match = RegExp(r'^(\d+:)?\d{1,2}:\d{2}$').firstMatch(text.trim());
    if (match == null) return null;
    final parts = text.trim().split(':').map(int.tryParse).toList();
    if (parts.any((p) => p == null)) return null;
    if (parts.length == 2) {
      return parts[0]! * 60 + parts[1]!;
    }
    if (parts.length == 3) {
      return parts[0]! * 3600 + parts[1]! * 60 + parts[2]!;
    }
    return null;
  }

  /// Resolves a direct, playable audio URL for [videoId] using SimpMusic's
  /// `VISIONOS` multi-tier method (no JS cipher/PO token required).
  /// Pass [verifyReachable: false] when the caller immediately downloads the
  /// full URL so we skip an extra TLS + HTTP Range round trip!
  Future<YtmStreamInfo> resolveAudioStream(
    String videoId, {
    bool forceRefresh = false,
    bool verifyReachable = true,
  }) async {
    if (!forceRefresh) {
      final cached = _streamCache[videoId];
      if (cached != null && !cached.isExpired) {
        return cached;
      }
      final existing = _inFlightStreams[videoId];
      if (existing != null) {
        return existing;
      }
    }

    final future = _fetchAudioStreamWithFallback(
      videoId,
      verifyReachable: verifyReachable,
    );
    _inFlightStreams[videoId] = future;
    try {
      final info = await future;
      _streamCache[videoId] = info;
      return info;
    } finally {
      if (identical(_inFlightStreams[videoId], future)) {
        _inFlightStreams.remove(videoId);
      }
    }
  }

  void invalidateStream(String videoId) {
    _streamCache.remove(videoId);
  }

  Future<YtmStreamInfo> _fetchAudioStreamWithFallback(
    String videoId, {
    required bool verifyReachable,
  }) async {
    Object? lastError;

    for (final profile in _VisionOsProfile.fallbackOrder) {
      for (int attempt = 0; attempt < 2; attempt++) {
        final forceVisitorRefresh = attempt == 1;
        try {
          final info = await _fetchWithProfile(
            profile,
            videoId,
            forceVisitorRefresh: forceVisitorRefresh,
          );
          if (!verifyReachable || await _verifyStreamReachable(info.url)) {
            return info;
          }
          lastError = const YtmException('Audio stream rejected by server.');
          // Only refresh visitorData once if the URL was rejected.
          if (attempt == 0) continue;
        } on YtmException catch (e) {
          lastError = e;
          // No point retrying a definitively unplayable/live video with the same profile.
          if (e.message.toLowerCase().contains('live stream') ||
              e.message.toLowerCase().contains('no internet')) {
            rethrow;
          }
          if (attempt == 0) continue;
        } catch (e) {
          lastError = e;
          if (attempt == 0) continue;
        }
      }
    }

    if (lastError is YtmException) {
      throw lastError;
    }
    throw YtmException(
      lastError?.toString() ?? 'Could not load audio stream for this song.',
    );
  }

  Map<String, dynamic> _visionOsBody(
    _VisionOsProfile profile, {
    String? visitorData,
    Map<String, dynamic>? extra,
  }) {
    final client = <String, dynamic>{
      'clientName': 'VISIONOS',
      'clientVersion': profile.clientVersion,
      'clientScreen': 'WATCH',
      'platform': 'MOBILE',
      'deviceMake': 'Apple',
      'deviceModel': profile.deviceModel,
      'osName': 'visionOS',
      'osVersion': profile.osVersion,
      'hl': profile.hl,
      'gl': profile.gl,
      'utcOffsetMinutes': 0,
    };
    if (visitorData != null && visitorData.isNotEmpty) {
      client['visitorData'] = visitorData;
    }
    return <String, dynamic>{
      'context': {
        'client': client,
        'request': {
          'internalExperimentFlags': <dynamic>[],
          'useSsl': true,
        },
        'user': {
          'lockedSafetyMode': false,
        },
      },
      ...?extra,
    };
  }

  Future<String> _getVisitorData(
    _VisionOsProfile profile, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cached = _visitorCache[profile.label];
      if (cached != null && cached.isFresh) {
        return cached.data;
      }
    }
    final json = await _postJson(
      '${profile.visitorIdUrl}?prettyPrint=false',
      _visionOsBody(profile),
      {
        'Content-Type': 'application/json',
        'User-Agent': profile.userAgent,
        'X-Goog-Api-Format-Version': '2',
        'Accept-Language': profile.visitorIdAcceptLanguage,
      },
    );
    final visitorData = _asString(
      _asMap(json['responseContext'])?['visitorData'],
    );
    if (visitorData == null || visitorData.isEmpty) {
      throw const YtmException('Could not obtain session token.');
    }
    _visitorCache[profile.label] = _CachedVisitor(visitorData, DateTime.now());
    return visitorData;
  }

  Future<YtmStreamInfo> _fetchWithProfile(
    _VisionOsProfile profile,
    String videoId, {
    bool forceVisitorRefresh = false,
  }) async {
    final visitorData = await _getVisitorData(
      profile,
      forceRefresh: forceVisitorRefresh,
    );
    final cpn = _nonce(16);
    final playerUrl = Uri.parse(
      'https://youtubei.googleapis.com/youtubei/v1/player',
    ).replace(
      queryParameters: {
        'prettyPrint': 'false',
        't': _nonce(12),
        'id': videoId,
      },
    );

    final json = await _postJson(
      playerUrl.toString(),
      _visionOsBody(
        profile,
        visitorData: visitorData,
        extra: {
          'videoId': videoId,
          'cpn': cpn,
          'contentCheckOk': true,
          'racyCheckOk': true,
        },
      ),
      {
        'Content-Type': 'application/json',
        'User-Agent': profile.userAgent,
        'X-Goog-Api-Format-Version': '2',
        'Accept-Language': profile.playerAcceptLanguage,
      },
    );

    final videoDetails = _asMap(json['videoDetails']);
    if (videoDetails?['isLive'] == true ||
        (videoDetails?['isLiveContent'] == true &&
            _asString(videoDetails?['lengthSeconds']) == '0')) {
      throw const YtmException('Live streams are not supported in Echo Tiles.');
    }

    final status = _asString(_asMap(json['playabilityStatus'])?['status']);
    if (status != 'OK') {
      final reason = _asString(_asMap(json['playabilityStatus'])?['reason']);
      throw YtmException(reason ?? 'Song is unavailable for streaming.');
    }

    final streamingData = _asMap(json['streamingData']);
    final adaptive = _asList(streamingData?['adaptiveFormats'])
        .map(_asMap)
        .whereType<Map<String, dynamic>>()
        .where((f) {
          final mime = _asString(f['mimeType']) ?? '';
          final url = _asString(f['url']);
          return mime.startsWith('audio/') && url != null && url.isNotEmpty;
        })
        .toList();

    if (adaptive.isEmpty) {
      throw const YtmException('No direct audio stream found for this song.');
    }

    Map<String, dynamic>? chosen;
    for (final wantedItag in _preferredAudioItags) {
      for (final f in adaptive) {
        if (_asInt(f['itag']) == wantedItag) {
          chosen = f;
          break;
        }
      }
      if (chosen != null) break;
    }

    // Fallback: prefer any audio/mp4, otherwise highest bitrate audio.
    if (chosen == null) {
      final mp4Audio = adaptive
          .where((f) => (_asString(f['mimeType']) ?? '').startsWith('audio/mp4'))
          .toList();
      final pool = mp4Audio.isNotEmpty ? mp4Audio : adaptive;
      pool.sort((a, b) => (_asInt(b['bitrate']) ?? 0).compareTo(_asInt(a['bitrate']) ?? 0));
      chosen = pool.first;
    }

    final rawUrl = _asString(chosen['url'])!;
    final separator = rawUrl.contains('?') ? '&' : '?';
    final finalUrl = '$rawUrl${separator}cpn=${Uri.encodeQueryComponent(cpn)}';

    final mimeType = (_asString(chosen['mimeType']) ?? 'audio/mp4').split(';').first.trim();
    final expiresInSec = int.tryParse(_asString(streamingData?['expiresInSeconds']) ?? '') ?? 18000;
    final lengthSec = int.tryParse(_asString(videoDetails?['lengthSeconds']) ?? '');
    if (lengthSec != null && lengthSec > maxSingleSongSeconds) {
      throw const YtmException(
        'Playlists and long mixes are not supported. Pick a single song.',
      );
    }

    return YtmStreamInfo(
      videoId: videoId,
      url: finalUrl,
      mimeType: mimeType,
      itag: _asInt(chosen['itag']) ?? 0,
      bitrate: _asInt(chosen['bitrate']),
      contentLength: _asInt(chosen['contentLength']),
      durationSeconds: lengthSec,
      expiresAt: DateTime.now().add(Duration(seconds: expiresInSec)),
      sourceLabel: profile.label,
    );
  }

  Map<String, dynamic>? _asMap(dynamic value) =>
      value is Map<String, dynamic> ? value : null;

  List<dynamic> _asList(dynamic value) => value is List ? value : const [];

  String? _asString(dynamic value) => value is String ? value : null;

  int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}
