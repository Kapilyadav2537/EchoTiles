import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../models/game_models.dart';

class BeatMapData {
  /// Schema v5: FFT=1024 / HOP=256 (21.53 Hz bin spacing), deduplicated log bands,
  /// asymmetric HPSS (11x7, marginP=1.4), floor-subtracted complex phase, DJ drops.
  static const int currentSchemaVersion = 5;

  final int schemaVersion;
  final String songId;
  final int durationMs;
  final double bpm;
  final double tempoConfidence;
  final int downbeatPhase;
  final bool isAnalyzed;
  final List<int> beatsMs;
  final List<int> onsetsMs;
  final List<double> strengths;
  final List<int> bands;
  final List<double> centroids;
  final List<double> sustains;
  final List<double> energyCurve;
  final List<double> lowEnergy;
  final List<double> midEnergy;
  final List<double> highEnergy;

  const BeatMapData({
    this.schemaVersion = currentSchemaVersion,
    required this.songId,
    required this.durationMs,
    required this.bpm,
    this.tempoConfidence = 0.5,
    this.downbeatPhase = 0,
    required this.isAnalyzed,
    required this.beatsMs,
    required this.onsetsMs,
    required this.strengths,
    required this.bands,
    required this.centroids,
    required this.sustains,
    required this.energyCurve,
    this.lowEnergy = const [],
    this.midEnergy = const [],
    this.highEnergy = const [],
  });

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'songId': songId,
        'durationMs': durationMs,
        'bpm': bpm,
        'tempoConfidence': tempoConfidence,
        'downbeatPhase': downbeatPhase,
        'isAnalyzed': isAnalyzed,
        'beatsMs': beatsMs,
        'onsetsMs': onsetsMs,
        'strengths': strengths,
        'bands': bands,
        'centroids': centroids,
        'sustains': sustains,
        'energyCurve': energyCurve,
        'lowEnergy': lowEnergy,
        'midEnergy': midEnergy,
        'highEnergy': highEnergy,
      };

  factory BeatMapData.fromJson(Map<String, dynamic> json) {
    List<int> ints(String k) => (json[k] as List<dynamic>? ?? const [])
        .map((e) => (e as num).toInt())
        .toList(growable: false);
    List<double> doubles(String k) => (json[k] as List<dynamic>? ?? const [])
        .map((e) => (e as num).toDouble())
        .toList(growable: false);

    return BeatMapData(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      songId: json['songId'] as String? ?? '',
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      bpm: (json['bpm'] as num?)?.toDouble() ?? 120.0,
      tempoConfidence: (json['tempoConfidence'] as num?)?.toDouble() ?? 0.5,
      downbeatPhase: (json['downbeatPhase'] as num?)?.toInt() ?? 0,
      isAnalyzed: json['isAnalyzed'] as bool? ?? false,
      beatsMs: ints('beatsMs'),
      onsetsMs: ints('onsetsMs'),
      strengths: doubles('strengths'),
      bands: ints('bands'),
      centroids: doubles('centroids'),
      sustains: doubles('sustains'),
      energyCurve: doubles('energyCurve'),
      lowEnergy: doubles('lowEnergy'),
      midEnergy: doubles('midEnergy'),
      highEnergy: doubles('highEnergy'),
    );
  }

  /// Linearly interpolated lookup into any normalized energy envelope.
  double _sampleCurve(List<double> curve, double timeMs) {
    if (curve.isEmpty || durationMs <= 0) return 0.5;
    final pos = (timeMs / durationMs).clamp(0.0, 0.9999) * (curve.length - 1);
    final i0 = pos.floor();
    final i1 = min(curve.length - 1, i0 + 1);
    final frac = pos - i0;
    return curve[i0] + (curve[i1] - curve[i0]) * frac;
  }

  double energyAt(num timeMs) => _sampleCurve(energyCurve, timeMs.toDouble());
  double lowEnergyAt(num timeMs) =>
      _sampleCurve(lowEnergy.isNotEmpty ? lowEnergy : energyCurve, timeMs.toDouble());
  double midEnergyAt(num timeMs) =>
      _sampleCurve(midEnergy.isNotEmpty ? midEnergy : energyCurve, timeMs.toDouble());
  double highEnergyAt(num timeMs) =>
      _sampleCurve(highEnergy.isNotEmpty ? highEnergy : energyCurve, timeMs.toDouble());

  /// Detects major DJ drop timestamps directly from sharp bass/energy surges
  /// compared to the preceding ~2.5s window (zero extra native analysis cost!).
  List<int> computeDropTimesMs() {
    final bass = lowEnergy.isNotEmpty ? lowEnergy : energyCurve;
    if (bass.length < 16 || durationMs <= 8000) return const [];
    final drops = <int>[];
    final binMs = durationMs / bass.length;
    final lookbackBins = max(2, (2400.0 / binMs).round());
    final minGapMs = 9500;
    int lastDropMs = -minGapMs;

    for (int i = lookbackBins; i < bass.length - 1; i++) {
      double prevSum = 0.0;
      for (int k = i - lookbackBins; k < i; k++) {
        prevSum += bass[k];
      }
      final prevAvg = prevSum / lookbackBins;
      final now = (bass[i] + bass[i + 1]) * 0.5;
      final surge = now - prevAvg;
      final tMs = (i * binMs).round();
      if (tMs >= 3500 &&
          tMs <= durationMs - 3000 &&
          now >= 0.68 &&
          surge >= 0.22 &&
          tMs - lastDropMs >= minGapMs) {
        drops.add(tMs);
        lastDropMs = tMs;
      }
    }
    return drops;
  }

  /// Returns `0.0..1.0` build-up tension rising during the ~1.8s right before a drop.
  double buildupIntensityAt(num timeMs, List<int> dropTimesMs) {
    final t = timeMs.toDouble();
    double maxTension = 0.0;
    for (final d in dropTimesMs) {
      final delta = d - t;
      if (delta > 0 && delta <= 1850) {
        final tension = (1.0 - delta / 1850.0).clamp(0.0, 1.0);
        if (tension > maxTension) maxTension = tension;
      }
    }
    return maxTension;
  }

  /// Returns `1.0` at the exact instant a drop lands, decaying smoothly over 3.2s.
  double dropIntensityAt(num timeMs, List<int> dropTimesMs) {
    final t = timeMs.toDouble();
    double maxDrop = 0.0;
    for (final d in dropTimesMs) {
      final delta = t - d;
      if (delta >= 0 && delta <= 3200) {
        final val = (1.0 - delta / 3200.0).clamp(0.0, 1.0);
        if (val > maxDrop) maxDrop = val;
      }
    }
    return maxDrop;
  }

  List<BeatGridLine> buildGridLines() {
    if (beatsMs.isNotEmpty) {
      final lines = <BeatGridLine>[];
      for (int i = 0; i < beatsMs.length; i++) {
        final isDown = ((i - downbeatPhase) % 4) == 0;
        lines.add(BeatGridLine(timeMs: beatsMs[i], isDownbeat: isDown));
      }
      return lines;
    }
    final safeBpm = bpm.clamp(62.0, 196.0);
    final beatMs = 60000.0 / safeBpm;
    final lines = <BeatGridLine>[];
    double t = 0;
    int i = 0;
    while (t < durationMs) {
      lines.add(BeatGridLine(timeMs: t.round(), isDownbeat: i % 4 == 0));
      t += beatMs;
      i++;
    }
    return lines;
  }
}

class GeneratedChart {
  final List<GameTile> tiles;
  final List<BeatGridLine> gridLines;
  final Map<InstrumentType, int> instrumentCounts;
  final List<int> dropTimesMs;

  const GeneratedChart({
    required this.tiles,
    required this.gridLines,
    required this.instrumentCounts,
    this.dropTimesMs = const [],
  });
}

/// Research-grade BeatMap service bridging `AudioMirEngine` v4 (fast HOP=256 HPSS
/// + SuperFlux + baseline-subtracted Complex-Domain Phase + Ellis DP beat tracker
/// + 3-band live energy envelopes + DJ drop detection).
class BeatMapService {
  static final BeatMapService instance = BeatMapService._internal();
  BeatMapService._internal();

  static const MethodChannel _channel =
      MethodChannel('com.sidhant.echotiles/audio_analyzer');

  final Map<String, BeatMapData> _memoryCache = {};

  String _safeFileName(String songId) {
    return songId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  }

  Future<Directory> _beatMapDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/beatmaps');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _cacheFileFor(String songId) async {
    final dir = await _beatMapDir();
    return File('${dir.path}/${_safeFileName(songId)}_v5.json');
  }

  Future<bool> hasValidCache(String songId) async {
    final cached = await _readCache(songId);
    return cached != null && cached.isAnalyzed;
  }

  /// Returns the already-computed in-memory beat map (including grid fallback)
  /// so callers don't accidentally run native MIR twice on the same session.
  BeatMapData? getMemoryBeatMap(String songId) => _memoryCache[songId];

  Future<BeatMapData?> _readCache(String songId) async {
    final mem = _memoryCache[songId];
    if (mem != null &&
        mem.isAnalyzed &&
        mem.schemaVersion == BeatMapData.currentSchemaVersion) {
      return mem;
    }
    try {
      final file = await _cacheFileFor(songId);
      if (await file.exists()) {
        final raw = await file.readAsString();
        final data =
            BeatMapData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        if (data.schemaVersion == BeatMapData.currentSchemaVersion &&
            (data.onsetsMs.isNotEmpty || data.beatsMs.isNotEmpty)) {
          _memoryCache[songId] = data;
          return data;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> _writeCache(BeatMapData data) async {
    _memoryCache[data.songId] = data;
    if (!data.isAnalyzed) return;
    try {
      final file = await _cacheFileFor(data.songId);
      await file.writeAsString(jsonEncode(data.toJson()), flush: true);
    } catch (_) {}
  }

  Future<void> deleteCache(String songId) async {
    _memoryCache.remove(songId);
    try {
      final dir = await _beatMapDir();
      final base = _safeFileName(songId);
      for (final suffix in const ['.json', '_v2.json', '_v3.json', '_v4.json', '_v5.json']) {
        final f = File('${dir.path}/$base$suffix');
        if (await f.exists()) await f.delete();
      }
    } catch (_) {}
  }

  /// Removes orphaned beat-map cache files whose online audio was evicted by
  /// Android from `<tmp>/recent_cache/` without notifying the app.
  Future<void> pruneOrphanedCaches(Set<String> validOnlineVideoIds) async {
    try {
      final dir = await _beatMapDir();
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (!name.startsWith('ytm_')) continue;
        // Strip `_v5.json` / `_v4.json` / `_v3.json` / `_v2.json` / `.json` suffix to recover videoId.
        final base = name.replaceFirst(RegExp(r'(_v[2345])?\.json$'), '');
        if (!base.startsWith('ytm_')) continue;
        final videoId = base.substring(4);
        if (!validOnlineVideoIds.contains(videoId)) {
          try {
            await entity.delete();
            _memoryCache.remove(base);
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  Future<String?> extractAssetToFile(SongItem song) async {
    if (!song.assetAudio.startsWith('assets/')) return null;
    final tmp = await getTemporaryDirectory();
    final ext = song.assetAudio.contains('.')
        ? song.assetAudio.substring(song.assetAudio.lastIndexOf('.'))
        : '.mp3';
    final file = File('${tmp.path}/asset_${_safeFileName(song.id)}$ext');
    if (!await file.exists() || (await file.stat()).size < 1024) {
      final byteData = await rootBundle.load(song.assetAudio);
      await file.writeAsBytes(
        byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        ),
        flush: true,
      );
    }
    return file.path;
  }

  Future<BeatMapData> getBeatMap(
    SongItem song, {
    String? localAudioPath,
    int? fallbackDurationMs,
    bool forceReanalyze = false,
  }) async {
    if (!forceReanalyze) {
      final cached = await _readCache(song.id);
      if (cached != null && cached.isAnalyzed) {
        return cached;
      }
    }

    String? analyzePath = localAudioPath;
    try {
      if ((analyzePath == null || analyzePath.isEmpty) &&
          song.assetAudio.startsWith('assets/')) {
        analyzePath = await extractAssetToFile(song);
      } else if ((analyzePath == null || analyzePath.isEmpty) &&
          song.assetAudio.isNotEmpty &&
          !song.assetAudio.startsWith('http://') &&
          !song.assetAudio.startsWith('https://')) {
        analyzePath = song.assetAudio;
      }

      if (Platform.isAndroid && analyzePath != null && analyzePath.isNotEmpty) {
        final result = await _channel.invokeMapMethod<String, dynamic>(
          'analyzeAudio',
          {'path': analyzePath},
        );
        if (result != null) {
          final durationMs = (result['durationMs'] as num?)?.toInt() ??
              fallbackDurationMs ??
              (song.durationSeconds ?? 180) * 1000;
          final bpm = (result['bpm'] as num?)?.toDouble() ?? song.bpm;
          final tempoConf =
              (result['tempoConfidence'] as num?)?.toDouble() ?? 0.5;
          final downbeatPhase =
              (result['downbeatPhase'] as num?)?.toInt() ?? 0;

          List<int> ints(String k) => (result[k] as List<dynamic>? ?? const [])
              .map((e) => (e as num).toInt())
              .toList(growable: false);
          List<double> doubles(String k) =>
              (result[k] as List<dynamic>? ?? const [])
                  .map((e) => (e as num).toDouble())
                  .toList(growable: false);

          final beats = ints('beatsMs');
          final onsets = ints('onsets');
          if (onsets.length >= 10 || beats.length >= 8) {
            final data = BeatMapData(
              schemaVersion: BeatMapData.currentSchemaVersion,
              songId: song.id,
              durationMs: durationMs,
              bpm: bpm.clamp(62.0, 196.0),
              tempoConfidence: tempoConf,
              downbeatPhase: downbeatPhase,
              isAnalyzed: true,
              beatsMs: beats,
              onsetsMs: onsets,
              strengths: doubles('strengths'),
              bands: ints('bands'),
              centroids: doubles('centroids'),
              sustains: doubles('sustains'),
              energyCurve: doubles('energy'),
              lowEnergy: doubles('lowEnergy'),
              midEnergy: doubles('midEnergy'),
              highEnergy: doubles('highEnergy'),
            );
            await _writeCache(data);
            return data;
          }
        }
      }
    } catch (_) {}

    final durationMs = fallbackDurationMs ??
        (song.durationSeconds != null && song.durationSeconds! > 0
            ? song.durationSeconds! * 1000
            : 180000);
    final grid = generateGridBeatMap(
      songId: song.id,
      durationMs: durationMs,
      bpm: song.bpm,
    );
    _memoryCache[song.id] = grid;
    return grid;
  }

  BeatMapData generateGridBeatMap({
    required String songId,
    required int durationMs,
    required double bpm,
  }) {
    final safeBpm = bpm.clamp(62.0, 196.0);
    final beatMs = 60000.0 / safeBpm;
    final beats = <int>[];
    final onsets = <int>[];
    final strengths = <double>[];
    final bands = <int>[];
    final centroids = <double>[];
    final sustains = <double>[];
    final energy = <double>[];

    double bt = 500.0;
    int bi = 0;
    final endMs = max(1200, durationMs - 800);
    while (bt < endMs) {
      final bms = bt.round();
      beats.add(bms);
      final isDown = bi % 4 == 0;
      onsets.add(bms);
      strengths.add(isDown ? 1.0 : (bi.isEven ? 0.78 : 0.65));
      bands.add(isDown ? 0 : (bi.isEven ? 2 : 1));
      centroids.add(((bi % 4) / 3.0).clamp(0.0, 1.0));
      sustains.add(isDown ? 0.2 : 0.45);

      final off = (bt + beatMs * 0.5).round();
      if (off < endMs) {
        onsets.add(off);
        strengths.add(0.45);
        bands.add(bi.isEven ? 3 : 4);
        centroids.add(((3 - (bi % 4)) / 3.0).clamp(0.0, 1.0));
        sustains.add(0.18);
      }

      bt += beatMs;
      bi++;
    }

    for (int i = 0; i < 64; i++) {
      final frac = i / 64.0;
      energy.add((0.55 + 0.35 * sin(frac * pi * 4.0)).clamp(0.25, 1.0));
    }

    return BeatMapData(
      schemaVersion: BeatMapData.currentSchemaVersion,
      songId: songId,
      durationMs: durationMs,
      bpm: safeBpm,
      tempoConfidence: 0.5,
      downbeatPhase: 0,
      isAnalyzed: false,
      beatsMs: beats,
      onsetsMs: onsets,
      strengths: strengths,
      bands: bands,
      centroids: centroids,
      sustains: sustains,
      energyCurve: energy,
      lowEnergy: energy,
      midEnergy: energy,
      highEnergy: energy,
    );
  }

  List<GameTile> buildChart(BeatMapData data, SongDifficulty mode) {
    return buildDetailedChart(data, mode).tiles;
  }

  /// Builds a DJ-energy, instrument-choreographed chart tailored to [mode]:
  /// - `EASY`   : Kick pulse & lead melody groove (zero clutter, zero holds).
  /// - `NORMAL` : Adds snares, bassline shifts & sustained vocal holds.
  /// - `HARD`   : Adds hi-hats, pitch-contour melody runs & drop chords.
  /// - `INSANE` : Full DJ overdrive — every layer, drop bursts & hold+tap polyphony!
  GeneratedChart buildDetailedChart(
    BeatMapData data,
    SongDifficulty mode,
  ) {
    final rng = Random(data.songId.hashCode ^ mode.index * 1319);
    final gridLines = data.buildGridLines();
    final dropTimesMs = data.computeDropTimesMs();
    final counts = <InstrumentType, int>{
      InstrumentType.kick: 0,
      InstrumentType.snare: 0,
      InstrumentType.melody: 0,
      InstrumentType.hihat: 0,
      InstrumentType.bass: 0,
    };

    final beatSet = data.beatsMs;
    int nearestBeatIdx(int timeMs) {
      if (beatSet.isEmpty) return -1;
      int lo = 0;
      int hi = beatSet.length - 1;
      while (lo < hi) {
        final mid = (lo + hi) >> 1;
        if (beatSet[mid] < timeMs) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      if (lo > 0 &&
          (timeMs - beatSet[lo - 1]).abs() < (beatSet[lo] - timeMs).abs()) {
        return lo - 1;
      }
      return lo;
    }

    // Decide which instrument layers are active in this difficulty mode!
    bool instrumentAllowed(InstrumentType inst, bool isOnBeat, double str) {
      switch (mode) {
        case SongDifficulty.easy:
          // Core heartbeat + strongest melody peaks only.
          return inst == InstrumentType.kick ||
              (inst == InstrumentType.melody && (isOnBeat || str >= 0.60)) ||
              (isOnBeat && str >= 0.54);
        case SongDifficulty.normal:
          // Adds snares & bassline groove!
          return inst != InstrumentType.hihat || (isOnBeat && str >= 0.72);
        case SongDifficulty.hard:
        case SongDifficulty.insane:
          // Full multi-instrument DJ tapestry!
          return true;
      }
    }

    double baseStrengthGate() {
      switch (mode) {
        case SongDifficulty.easy:
          return 0.43;
        case SongDifficulty.normal:
          return 0.30;
        case SongDifficulty.hard:
          return 0.20;
        case SongDifficulty.insane:
          return 0.10;
      }
    }

    final events = <_ChartEvent>[];
    for (int i = 0; i < data.onsetsMs.length; i++) {
      final rawT = data.onsetsMs[i];
      if (rawT < 320 || (data.durationMs > 5000 && rawT > data.durationMs - 550)) {
        continue;
      }
      final str = i < data.strengths.length ? data.strengths[i] : 0.6;
      final band = i < data.bands.length ? data.bands[i] : 2;
      final centroid = i < data.centroids.length ? data.centroids[i] : 0.5;
      final sustain = i < data.sustains.length ? data.sustains[i] : 0.2;
      final inst = InstrumentType.fromBand(band);

      // Quantize tightly when within 18 ms of the tracked beat grid (kills jitter!),
      // while preserving genuine acoustic swing/syncopation further away.
      int finalT = rawT;
      bool isOnBeat = false;
      bool isDownbeat = false;
      if (beatSet.isNotEmpty) {
        final bi = nearestBeatIdx(rawT);
        if (bi >= 0) {
          final bt = beatSet[bi];
          final diff = (rawT - bt).abs();
          if (diff <= 48) {
            isOnBeat = true;
            isDownbeat = ((bi - data.downbeatPhase) % 4) == 0;
            if (diff <= 18 && data.tempoConfidence > 0.40) {
              finalT = bt;
            } else if (diff <= 34 && data.tempoConfidence > 0.50) {
              finalT = ((rawT * 0.6) + (bt * 0.4)).round();
            }
          }
        }
      }

      if (!instrumentAllowed(inst, isOnBeat, str)) continue;

      events.add(
        _ChartEvent(
          timeMs: finalT,
          strength: (str + (isDownbeat ? 0.20 : (isOnBeat ? 0.08 : 0.0)))
              .clamp(0.0, 1.25),
          instrument: inst,
          centroid: centroid,
          sustain: sustain,
          isOnBeat: isOnBeat,
          isDownbeat: isDownbeat,
        ),
      );
    }

    // Reinforce strong tracked beats so the song's pulse NEVER goes missing!
    for (int bi = 0; bi < beatSet.length; bi++) {
      final bt = beatSet[bi];
      if (bt < 320 || (data.durationMs > 5000 && bt > data.durationMs - 550)) {
        continue;
      }
      final sectionE = data.energyAt(bt);
      if (sectionE < 0.20) continue;
      final isDown = ((bi - data.downbeatPhase) % 4) == 0;
      final hasNearby = events.any((e) => (e.timeMs - bt).abs() <= 60);
      if (!hasNearby &&
          (isDown || mode != SongDifficulty.easy || sectionE >= 0.45)) {
        events.add(
          _ChartEvent(
            timeMs: bt,
            strength: isDown ? 0.90 : 0.60 * (0.65 + sectionE * 0.45),
            instrument: isDown ? InstrumentType.kick : InstrumentType.snare,
            centroid: isDown ? 0.22 : 0.65,
            sustain: 0.15,
            isOnBeat: true,
            isDownbeat: isDown,
          ),
        );
      }
    }

    events.sort((a, b) => a.timeMs.compareTo(b.timeMs));

    // Dynamic energy-aware selection: verses breathe, drops unleash energy!
    final selected = <_ChartEvent>[];
    final minGap = mode.minGapMs;
    final gate = baseStrengthGate();
    for (final ev in events) {
      final sectionE = data.energyAt(ev.timeMs);
      final dynamicGate = (gate * (1.20 - sectionE * 0.44)).clamp(0.07, 0.72);
      if (ev.strength < dynamicGate && !ev.isDownbeat) continue;

      if (selected.isEmpty) {
        selected.add(ev);
      } else {
        final gap = ev.timeMs - selected.last.timeMs;
        if (gap >= minGap) {
          selected.add(ev);
        } else if (ev.strength > selected.last.strength + 0.09 ||
            (ev.isDownbeat && !selected.last.isDownbeat)) {
          selected[selected.length - 1] = ev;
        }
      }
    }

    if (selected.isEmpty && events.isNotEmpty) {
      selected.add(events.first);
    }

    // Instrument-driven lane choreography.
    final tiles = <GameTile>[];
    final laneBusyUntil = List<int>.filled(4, -1000);
    int lastLane = -1;
    int lastKickLane = 1;
    int lastSnareLane = 0;
    bool lastWasDouble = false;
    int nextId = 0;

    int pickLane(_ChartEvent ev, {int? avoidLane}) {
      final free = <int>[];
      for (int l = 0; l < 4; l++) {
        if (l == avoidLane) continue;
        if (ev.timeMs >= laneBusyUntil[l] + 65) free.add(l);
      }
      if (free.isEmpty) {
        int earliest = -1;
        for (int l = 0; l < 4; l++) {
          if (l == avoidLane) continue;
          if (earliest == -1 || laneBusyUntil[l] < laneBusyUntil[earliest]) {
            earliest = l;
          }
        }
        return earliest == -1 ? 0 : earliest;
      }

      final nonRepeat = free.where((l) => l != lastLane).toList();
      final pool = nonRepeat.isNotEmpty ? nonRepeat : free;

      switch (ev.instrument) {
        case InstrumentType.kick:
          final pref = lastKickLane == 1 ? 2 : 1;
          if (pool.contains(pref)) {
            lastKickLane = pref;
            return pref;
          }
          break;
        case InstrumentType.bass:
          final pref = ev.centroid < 0.4 ? 0 : 1;
          if (pool.contains(pref)) return pref;
          break;
        case InstrumentType.snare:
          final pref = lastSnareLane == 0 ? 3 : 0;
          if (pool.contains(pref)) {
            lastSnareLane = pref;
            return pref;
          }
          break;
        case InstrumentType.melody:
          final targetLane = (ev.centroid * 3.99).floor().clamp(0, 3);
          pool.sort(
            (a, b) => (a - targetLane).abs().compareTo((b - targetLane).abs()),
          );
          return pool.first;
        case InstrumentType.hihat:
          if (lastLane >= 0) {
            final edge = lastLane <= 1 ? 3 : 0;
            if (pool.contains(edge)) return edge;
          }
          break;
      }
      return pool[rng.nextInt(pool.length)];
    }

    for (int i = 0; i < selected.length; i++) {
      final ev = selected[i];
      final nextGap =
          i + 1 < selected.length ? selected[i + 1].timeMs - ev.timeMs : 950;
      final sectionE = data.energyAt(ev.timeMs);

      final isSustainedVocal =
          (ev.instrument == InstrumentType.melody ||
                  ev.instrument == InstrumentType.bass) &&
              ev.sustain >= 0.46;
      final inDropHit = data.dropIntensityAt(ev.timeMs, dropTimesMs) > 0.35;
      final canHold = mode.holdChance > 0 &&
          i >= 1 &&
          nextGap >= 480 &&
          (ev.timeMs + 420 < data.durationMs - 400) &&
          (isSustainedVocal
              ? rng.nextDouble() < mode.holdChance * 2.1
              : (nextGap >= 720 && rng.nextDouble() < mode.holdChance * 0.55));

      final holdDuration = canHold
          ? (mode.allowHoldPolyphony
                  ? min(1800, max(480, nextGap + 240))
                  : (nextGap - 110))
              .clamp(360, 1650)
          : 0;

      final lane = pickLane(ev);
      final isAccentTile = ev.isDownbeat || ev.strength >= 0.85 || inDropHit;
      tiles.add(
        GameTile(
          id: nextId++,
          lane: lane,
          targetTimeMs: ev.timeMs,
          durationMs: holdDuration,
          strength: ev.strength.clamp(0.18, 1.0),
          isLong: canHold,
          instrument: ev.instrument,
          isAccent: isAccentTile,
          noteIndex: i,
        ),
      );
      counts[ev.instrument] = (counts[ev.instrument] ?? 0) + 1;
      laneBusyUntil[lane] = ev.timeMs + holdDuration;

      final energyBoost = inDropHit ? 1.85 : (sectionE > 0.65 ? 1.45 : 0.72);
      final wantDouble = mode.doubleChance > 0 &&
          !canHold &&
          !lastWasDouble &&
          i >= 2 &&
          (ev.isDownbeat || inDropHit || ev.strength >= 0.60) &&
          rng.nextDouble() < mode.doubleChance * energyBoost;

      if (wantDouble) {
        final pairCandidates = <int>[];
        for (int l = 0; l < 4; l++) {
          if (l == lane) continue;
          if ((l - lane).abs() >= 2 && ev.timeMs >= laneBusyUntil[l] + 65) {
            pairCandidates.add(l);
          }
        }
        if (pairCandidates.isNotEmpty) {
          final secondLane =
              pairCandidates[rng.nextInt(pairCandidates.length)];
          final pairInst = ev.instrument == InstrumentType.kick
              ? InstrumentType.snare
              : InstrumentType.melody;
          tiles.add(
            GameTile(
              id: nextId++,
              lane: secondLane,
              targetTimeMs: ev.timeMs,
              durationMs: 0,
              strength: ev.strength.clamp(0.22, 1.0),
              isLong: false,
              instrument: pairInst,
              isAccent: ev.isDownbeat || inDropHit,
              noteIndex: i,
            ),
          );
          counts[pairInst] = (counts[pairInst] ?? 0) + 1;
          laneBusyUntil[secondLane] = ev.timeMs;
          lastWasDouble = true;
          lastLane = secondLane;
          continue;
        }
      }

      lastWasDouble = false;
      lastLane = lane;
    }

    return GeneratedChart(
      tiles: tiles,
      gridLines: gridLines,
      instrumentCounts: counts,
      dropTimesMs: dropTimesMs,
    );
  }
}

class _ChartEvent {
  final int timeMs;
  final double strength;
  final InstrumentType instrument;
  final double centroid;
  final double sustain;
  final bool isOnBeat;
  final bool isDownbeat;

  const _ChartEvent({
    required this.timeMs,
    required this.strength,
    required this.instrument,
    required this.centroid,
    required this.sustain,
    required this.isOnBeat,
    required this.isDownbeat,
  });
}
