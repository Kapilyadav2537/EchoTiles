import 'dart:async';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/app_theme.dart';
import '../models/game_models.dart';
import '../services/audio_service.dart';
import '../services/background_song_service.dart';
import '../services/beat_map_service.dart';
import '../services/download_service.dart';
import '../services/haptics.dart';
import '../services/storage_service.dart';
import '../services/usage_log_service.dart';
import '../services/ytmusic_service.dart';

class _FrameNotifier extends ChangeNotifier {
  void tick() => notifyListeners();
}

class _Particle {
  double x;
  double y;
  double vx;
  double vy;
  double size;
  double life;
  double maxLife;
  Color color;
  double rotation;
  double vRot;
  bool isRing;
  bool isSquare;

  _Particle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.size,
    required this.maxLife,
    required this.color,
    this.rotation = 0,
    this.vRot = 0,
    this.isRing = false,
    this.isSquare = false,
  }) : life = maxLife;
}

class _AmbientPiece {
  double x;
  double y;
  double speed;
  double drift;
  double size;
  double phase;

  _AmbientPiece({
    required this.x,
    required this.y,
    required this.speed,
    required this.drift,
    required this.size,
    required this.phase,
  });
}

class GameScreen extends StatefulWidget {
  final SongItem song;
  final AppThemeData appTheme;

  const GameScreen({
    super.key,
    required this.song,
    required this.appTheme,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const double _targetLineFactor = 0.80;
  static const double _tapTileHeightFactor = 0.135;

  final _FrameNotifier _frameNotifier = _FrameNotifier();
  final ValueNotifier<int> _scoreNotifier = ValueNotifier(0);
  final ValueNotifier<int> _comboNotifier = ValueNotifier(0);
  final ValueNotifier<double> _progressNotifier = ValueNotifier(0.0);
  final ValueNotifier<int> _countdownNotifier = ValueNotifier(0);
  final ValueNotifier<double> _prepareProgressNotifier = ValueNotifier(0.0);
  final ValueNotifier<String> _prepareStatusNotifier = ValueNotifier('');

  late Ticker _ticker;
  final Stopwatch _monotonic = Stopwatch();
  int _lastTickUs = 0;

  GameStatus _status = GameStatus.ready;
  late SongDifficulty _mode;
  late int _speedLevel;
  int? _newSpeedLevel;
  bool _isNewModeRecord = false;
  int _audioOffsetMs = 0;
  bool _allowMistakes = false;
  bool _fastSpeed = false;

  double _leadTimeMs = 1500.0;
  double _estimatedSongTimeMs = 0.0;
  double _lastReportedPosMs = 0.0;
  bool _audioStartedAdvancing = false;
  bool _pollingNativePos = false;
  int _nativePollCounter = 0;
  double _songDurationMs = 180000.0;
  double _beatPulse = 0.0;
  double _liveLow = 0.0;
  double _liveMid = 0.0;
  double _liveHigh = 0.0;
  double _liveEnergy = 0.0;
  double _liveBuildup = 0.0;
  double _liveDrop = 0.0;
  double _dropFlash = 0.0;
  int _nextDropIdx = 0;
  double _ambientTime = 0.0;
  double _shakeIntensity = 0.0;
  int _nextDownbeatIdx = 0;
  bool _feverActive = false;
  bool _overdriveActive = false;

  final List<GameTile> _chart = [];
  final List<BeatGridLine> _gridLines = [];
  List<int> _dropTimesMs = [];
  Map<InstrumentType, int> _instrumentCounts = {};
  final List<HitFeedback> _feedbacks = [];
  final List<_Particle> _particles = [];
  final List<_AmbientPiece> _ambient = [];
  final List<double> _laneFlash = List<double>.filled(4, 0.0);
  final Map<int, int> _activePointerTiles = {};
  final List<int> _signedOffsetsMs = [];

  bool _beatMapAnalyzed = false;
  double _detectedBpm = 120.0;
  int _score = 0;
  int _combo = 0;
  int _maxCombo = 0;
  int _perfectCount = 0;
  int _greatCount = 0;
  int _goodCount = 0;
  int _missCount = 0;
  int _failedLane = -1;

  bool _songAudioFinished = false;
  bool _isPreparing = true;
  bool _didStartPrepare = false;
  String? _prepareError;
  String? _localAudioPath;
  YtmStreamInfo? _resolvedStream;
  BeatMapData? _beatMap;
  int _loadGeneration = 0;
  Timer? _countdownTimer;
  VoidCallback? _bgJobListener;

  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<void>? _completeSub;
  StreamSubscription<void>? _focusLostSub;
  StreamSubscription<PlayerState>? _stateSub;

  Size _screenSize = Size.zero;
  final Random _rng = Random();

  bool get _hasAudio =>
      widget.song.assetAudio.isNotEmpty ||
      (_localAudioPath != null && _localAudioPath!.isNotEmpty) ||
      widget.song.isOnline;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _allowMistakes = StorageService.getAllowMistakes();
    _fastSpeed = StorageService.getFastSpeed();
    _audioOffsetMs = StorageService.getAudioOffsetMs();
    _mode = StorageService.getDifficulty(widget.song.id);
    _speedLevel = StorageService.getSpeedLevel(widget.song.id);
    _detectedBpm = widget.song.bpm;
    if (widget.song.durationSeconds != null &&
        widget.song.durationSeconds! > 0) {
      _songDurationMs = widget.song.durationSeconds! * 1000.0;
    }

    _seedAmbientPieces();
    _recomputeLeadTime();
    _ticker = createTicker(_onTick);
    _monotonic.start();
    _listenAudio();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didStartPrepare) {
      _didStartPrepare = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _prepareGame();
        }
      });
    }
  }

  void _seedAmbientPieces() {
    _ambient.clear();
    final quirk = widget.appTheme.quirk;
    final count = (quirk == ThemeQuirk.sakuraPetals ||
            quirk == ThemeQuirk.magmaEmbers)
        ? 18
        : (quirk == ThemeQuirk.auroraFlow ? 10 : 0);
    for (int i = 0; i < count; i++) {
      _ambient.add(
        _AmbientPiece(
          x: _rng.nextDouble(),
          y: _rng.nextDouble(),
          speed: 0.04 + _rng.nextDouble() * 0.09,
          drift: (_rng.nextDouble() - 0.5) * 0.05,
          size: 4.0 + _rng.nextDouble() * 7.0,
          phase: _rng.nextDouble() * pi * 2,
        ),
      );
    }
  }

  void _recomputeLeadTime() {
    // Active mode sets base travel speed; mastery laps (2x+) ramp speed smoothly!
    final baseLead = _mode.baseLeadTimeMs * (_fastSpeed ? 0.85 : 1.0);
    _leadTimeMs = (baseLead / (1.0 + (_speedLevel - 1) * 0.25)).clamp(260.0, 1900.0);
  }

  void _listenAudio() {
    _durationSub = AudioService.instance.onDurationChanged.listen((dur) {
      if (dur.inMilliseconds > 500 && mounted) {
        _songDurationMs = dur.inMilliseconds.toDouble();
      }
    });

    // Fallback position stream when NOT using native hardware AudioTrack clock.
    _positionSub = AudioService.instance.onPositionChanged.listen((pos) {
      if (AudioService.instance.isUsingNativeClock) return;
      if (_status != GameStatus.playing) return;
      _syncClockToReportedMs(pos.inMilliseconds.toDouble(), isNative: false);
    });

    _completeSub = AudioService.instance.onPlayerComplete.listen((_) {
      if (mounted && _status == GameStatus.playing) {
        _songAudioFinished = true;
        _progressNotifier.value = 1.0;
      }
    });

    // Auto-pause cleanly when Android interrupts audio (phone call, alarm, Spotify).
    _focusLostSub = AudioService.instance.onAudioFocusLost.listen((_) {
      if (mounted &&
          (_status == GameStatus.playing || _status == GameStatus.countdown)) {
        _pauseGame();
      }
    });

    _stateSub = AudioService.instance.onPlayerStateChanged.listen((_) {});
  }

  void _syncClockToReportedMs(double reportedMs, {required bool isNative}) {
    if (reportedMs <= 0) return;

    if (!_audioStartedAdvancing) {
      _audioStartedAdvancing = true;
      _estimatedSongTimeMs = reportedMs;
      _lastReportedPosMs = reportedMs;
      return;
    }

    if ((reportedMs - _lastReportedPosMs).abs() < 0.25) return;
    _lastReportedPosMs = reportedMs;

    final drift = reportedMs - _estimatedSongTimeMs;
    final hardSnapThreshold = isNative ? 28.0 : 75.0;
    // Gentle drift lerp avoids visible tile micro-jumps on normal clock jitter.
    final lerpGain = isNative ? 0.18 : 0.22;
    if (drift.abs() > hardSnapThreshold) {
      _estimatedSongTimeMs = reportedMs;
    } else if (drift.abs() > 2.5) {
      _estimatedSongTimeMs += drift * lerpGain;
    }

    if (_songDurationMs > 5000) {
      final prog = (_estimatedSongTimeMs / _songDurationMs).clamp(0.0, 1.0);
      if ((prog - _progressNotifier.value).abs() >= 0.002) {
        _progressNotifier.value = prog;
      }
      if (prog >= 0.996) {
        _songAudioFinished = true;
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Auto-pause active gameplay when switching to another app, while leaving
    // BackgroundSongService downloads & beat analysis running uninterrupted!
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) &&
        (_status == GameStatus.playing || _status == GameStatus.countdown)) {
      _pauseGame();
    }
  }

  void _detachBgJobListener() {
    final listener = _bgJobListener;
    if (listener != null) {
      BackgroundSongService.instance.jobs.removeListener(listener);
      _bgJobListener = null;
    }
  }

  Future<void> _prepareGame({bool forceStreamRefresh = false}) async {
    final gen = ++_loadGeneration;
    final loadSw = Stopwatch()..start();
    final wasAudioCached = widget.song.isOnline
        ? (DownloadService.instance.isDownloaded(widget.song.videoId) ||
            DownloadService.instance.isRecentCached(widget.song.videoId))
        : true;
    final wasBeatCached =
        await BeatMapService.instance.hasValidCache(widget.song.id);
    if (!mounted || gen != _loadGeneration) return;
    _detachBgJobListener();
    _songDurationMs = (widget.song.durationSeconds != null &&
            widget.song.durationSeconds! > 0)
        ? widget.song.durationSeconds! * 1000.0
        : 180000.0;
    setState(() {
      _isPreparing = true;
      _prepareError = null;
      _status = GameStatus.ready;
    });
    _prepareProgressNotifier.value = 0.05;
    _prepareStatusNotifier.value = mounted
        ? AppLocalizations.of(context).preparingAudio
        : 'PREPARING AUDIO...';

    try {
      String? localPath;
      String? playPath;
      String? mimeType;
      int? durationSec = widget.song.durationSeconds;

      // Capture localized labels before async callbacks so popping back to Home
      // never looks up a deactivated BuildContext.
      final fetchingLabel = mounted
          ? AppLocalizations.of(context).fetchingSong
          : 'FETCHING SONG FOR BEAT SYNC...';
      final analyzingLabel = mounted
          ? AppLocalizations.of(context).analyzingBeats
          : 'ANALYZING BEATS & INSTRUMENTS...';

      // Mirror live progress from the app-wide BackgroundSongService so
      // leaving this screen keeps downloading & analyzing uninterrupted!
      void listener() {
        if (!mounted || gen != _loadGeneration) return;
        final job = BackgroundSongService.instance.jobFor(widget.song.id);
        if (job == null) return;
        _prepareProgressNotifier.value = job.progress.clamp(0.05, 0.96);
        if (job.stage == SongJobStage.downloading) {
          _prepareStatusNotifier.value =
              '$fetchingLabel ${(job.progress * 100).round()}%';
        } else if (job.stage == SongJobStage.analyzing) {
          _prepareStatusNotifier.value = analyzingLabel;
        }
      }

      _bgJobListener = listener;
      BackgroundSongService.instance.jobs.addListener(listener);

      // 1. Run download + MIR v5 beat analysis through the app-wide queue
      //    so switching back or browsing never cancels progress!
      //    (Do not fall back to MediaPlayer UrlSource — YouTube CDN drops it with -1005.)
      localPath = await BackgroundSongService.instance.ensurePrepared(
        widget.song,
        savePermanent: false,
        forceRefresh: forceStreamRefresh,
      );
      _detachBgJobListener();
      if (!mounted || gen != _loadGeneration) return;

      if (localPath == null || localPath.isEmpty) {
        throw const YtmException('Could not download this song.');
      }
      playPath = localPath;
      mimeType = localPath.endsWith('.webm') ? 'audio/webm' : 'audio/mp4';

      _localAudioPath = localPath;
      if (durationSec != null && durationSec > 0) {
        _songDurationMs = durationSec * 1000.0;
      }

      final hasCachedMap = await BeatMapService.instance.hasValidCache(
        widget.song.id,
      );
      if (!mounted || gen != _loadGeneration) return;
      _prepareProgressNotifier.value = hasCachedMap ? 0.92 : 0.85;
      _prepareStatusNotifier.value = hasCachedMap
          ? AppLocalizations.of(context).loadingCachedBeats
          : AppLocalizations.of(context).analyzingBeats;

      // Both prepare() and cached getBeatMap() run instantaneously on separate
      // Kotlin threads — reuse in-memory beat map so MIR never runs twice!
      final prepareFuture = AudioService.instance.prepareSong(
        playPath,
        mimeType: mimeType,
      );
      final cachedMem = BeatMapService.instance.getMemoryBeatMap(widget.song.id);
      final beatMapFuture = cachedMem != null
          ? Future.value(cachedMem)
          : BeatMapService.instance.getBeatMap(
              widget.song,
              localAudioPath: localPath,
              fallbackDurationMs: _songDurationMs.round(),
            );

      final results = await Future.wait([prepareFuture, beatMapFuture]);
      if (!mounted || gen != _loadGeneration) return;

      final prepared = results[0] as bool;
      final beatMap = results[1] as BeatMapData;

      if (!prepared && _hasAudio) {
        throw const YtmException('Audio player could not open this track.');
      }

      final playerDur = await AudioService.instance.getDuration();
      if (!mounted || gen != _loadGeneration) return;
      if (playerDur != null && playerDur.inMilliseconds > 500) {
        _songDurationMs = playerDur.inMilliseconds.toDouble();
      } else if (beatMap.durationMs > 500) {
        _songDurationMs = beatMap.durationMs.toDouble();
      }

      _beatMap = beatMap;
      _beatMapAnalyzed = beatMap.isAnalyzed;
      _detectedBpm = beatMap.bpm;
      _prepareProgressNotifier.value = 1.0;

      _rebuildChart();
      _resetRunState();

      setState(() {
        _isPreparing = false;
        _prepareError = null;
      });
      UsageLogService.instance.logSongLoad(
        isOnline: widget.song.isOnline,
        cachedAudio: wasAudioCached,
        cachedBeatMap: wasBeatCached,
        totalMs: loadSw.elapsedMilliseconds,
        bpm: _detectedBpm,
        notesCount: _chart.length,
        dropsCount: _dropTimesMs.length,
      );

      _lastTickUs = _monotonic.elapsedMicroseconds;
      if (!_ticker.isActive) {
        _ticker.start();
      }
    } on YtmException catch (e) {
      _detachBgJobListener();
      UsageLogService.instance.logSongLoad(
        isOnline: widget.song.isOnline,
        cachedAudio: wasAudioCached,
        cachedBeatMap: wasBeatCached,
        totalMs: loadSw.elapsedMilliseconds,
        error: e.message,
      );
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _isPreparing = false;
        _prepareError = e.message;
      });
    } catch (e) {
      _detachBgJobListener();
      UsageLogService.instance.logSongLoad(
        isOnline: widget.song.isOnline,
        cachedAudio: wasAudioCached,
        cachedBeatMap: wasBeatCached,
        totalMs: loadSw.elapsedMilliseconds,
        error: e.toString(),
      );
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _isPreparing = false;
        _prepareError = 'Could not prepare this song.';
      });
    }
  }

  void _rebuildChart() {
    _chart.clear();
    _gridLines.clear();
    _dropTimesMs = [];
    final map = _beatMap;
    if (map == null) return;
    final generated = BeatMapService.instance.buildDetailedChart(map, _mode);
    _chart.addAll(generated.tiles);
    _gridLines.addAll(generated.gridLines);
    _dropTimesMs = generated.dropTimesMs;
    _instrumentCounts = generated.instrumentCounts;
  }

  void _resetRunState() {
    _recomputeLeadTime();
    _status = GameStatus.ready;
    _newSpeedLevel = null;
    _isNewModeRecord = false;
    _score = 0;
    _combo = 0;
    _maxCombo = 0;
    _feverActive = false;
    _overdriveActive = false;
    _perfectCount = 0;
    _greatCount = 0;
    _goodCount = 0;
    _missCount = 0;
    _failedLane = -1;
    _songAudioFinished = false;
    _audioStartedAdvancing = false;
    _pollingNativePos = false;
    _nativePollCounter = 0;
    _estimatedSongTimeMs = 0.0;
    _lastReportedPosMs = 0.0;
    _beatPulse = 0.0;
    _liveLow = 0.0;
    _liveMid = 0.0;
    _liveHigh = 0.0;
    _liveEnergy = 0.0;
    _liveBuildup = 0.0;
    _liveDrop = 0.0;
    _dropFlash = 0.0;
    _nextDropIdx = 0;
    _shakeIntensity = 0.0;
    _nextDownbeatIdx = 0;
    _signedOffsetsMs.clear();

    _scoreNotifier.value = 0;
    _comboNotifier.value = 0;
    _progressNotifier.value = 0.0;
    _countdownNotifier.value = 0;

    _feedbacks.clear();
    _particles.clear();
    _activePointerTiles.clear();
    for (int i = 0; i < 4; i++) {
      _laneFlash[i] = 0.0;
    }

    for (final tile in _chart) {
      tile.isHit = false;
      tile.isHolding = false;
      tile.isMissed = false;
      tile.holdProgress = 0.0;
      tile.holdTickCount = 0;
      _updateTilePosition(tile, 0.0);
    }
    _frameNotifier.tick();
  }

  void _updateTilePosition(GameTile tile, double songTimeMs) {
    final headProgress =
        1.0 - ((tile.targetTimeMs - songTimeMs) / _leadTimeMs);
    tile.y = headProgress * _targetLineFactor;
    if (tile.isLong && tile.durationMs > 0) {
      final tailProgress =
          1.0 - ((tile.endTimeMs - songTimeMs) / _leadTimeMs);
      tile.tailY = tailProgress * _targetLineFactor;
    } else {
      tile.tailY = tile.y - _tapTileHeightFactor;
    }
  }

  void _onTick(Duration _) {
    final nowUs = _monotonic.elapsedMicroseconds;
    double dt = (nowUs - _lastTickUs) / 1000000.0;
    _lastTickUs = nowUs;
    if (dt <= 0) return;
    if (dt > 0.05) dt = 0.05;

    _ambientTime += dt;
    _beatPulse = max(0.0, _beatPulse - dt * 3.6);
    _dropFlash = max(0.0, _dropFlash - dt * 2.2);
    _shakeIntensity = max(0.0, _shakeIntensity - dt * 28.0);

    for (int i = 0; i < 4; i++) {
      if (_laneFlash[i] > 0) {
        _laneFlash[i] = max(0.0, _laneFlash[i] - dt * 5.6);
      }
    }

    for (final p in _ambient) {
      if (widget.appTheme.quirk == ThemeQuirk.magmaEmbers) {
        p.y -= p.speed * dt;
        p.x += sin(_ambientTime * 1.8 + p.phase) * 0.015 * dt;
        if (p.y < -0.05) {
          p.y = 1.05;
          p.x = _rng.nextDouble();
        }
      } else {
        p.y += p.speed * dt;
        p.x += (p.drift + sin(_ambientTime * 1.3 + p.phase) * 0.025) * dt;
        if (p.y > 1.05) {
          p.y = -0.05;
          p.x = _rng.nextDouble();
        }
        if (p.x < -0.05) p.x = 1.05;
        if (p.x > 1.05) p.x = -0.05;
      }
    }

    for (final pt in _particles) {
      pt.life -= dt;
      if (pt.isRing) {
        pt.size += 280.0 * dt;
      } else {
        pt.x += pt.vx * dt;
        pt.y += pt.vy * dt;
        pt.vy += 420.0 * dt;
        pt.rotation += pt.vRot * dt;
      }
    }
    _particles.removeWhere((p) => p.life <= 0);
    _feedbacks.removeWhere((f) => nowUs - f.timestampUs > 560000);

    if (_status == GameStatus.playing) {
      // Poll native DAC clock every 4 frames (~15 IPC/s at 60 Hz, ~30/s at 120 Hz)
      // — smooth drift tracking with half the UI-thread MethodChannel overhead.
      if (AudioService.instance.isUsingNativeClock && !_pollingNativePos) {
        _nativePollCounter++;
        if (_nativePollCounter >= 4) {
          _nativePollCounter = 0;
          _pollingNativePos = true;
          AudioService.instance.getPrecisePositionMs().then((posMs) {
            _pollingNativePos = false;
            if (posMs != null && mounted && _status == GameStatus.playing) {
              _syncClockToReportedMs(posMs, isNative: true);
            }
          });
        }
      }

      if (_audioStartedAdvancing || !_hasAudio) {
        _estimatedSongTimeMs += dt * 1000.0;
      }

      final effectiveTimeMs = _estimatedSongTimeMs - _audioOffsetMs;

      // Sample real-time 3-band spectral energy + DJ buildup/drop tension straight from the song!
      final bm = _beatMap;
      if (bm != null) {
        final targetLow = bm.lowEnergyAt(effectiveTimeMs);
        final targetMid = bm.midEnergyAt(effectiveTimeMs);
        final targetHigh = bm.highEnergyAt(effectiveTimeMs);
        final targetE = bm.energyAt(effectiveTimeMs);
        final alpha = min(1.0, dt * 18.0);
        _liveLow += (targetLow - _liveLow) * alpha;
        _liveMid += (targetMid - _liveMid) * alpha;
        _liveHigh += (targetHigh - _liveHigh) * alpha;
        _liveEnergy += (targetE - _liveEnergy) * alpha;
        _liveBuildup = bm.buildupIntensityAt(effectiveTimeMs, _dropTimesMs);
        _liveDrop = bm.dropIntensityAt(effectiveTimeMs, _dropTimesMs);
      }

      // Fire full-screen shockwave blast the exact instant a DJ drop lands!
      while (_nextDropIdx < _dropTimesMs.length &&
          _dropTimesMs[_nextDropIdx] <= effectiveTimeMs) {
        _dropFlash = 1.0;
        _beatPulse = 1.0;
        _shakeIntensity = max(_shakeIntensity, 4.5);
        Haptics.heavy();
        final sw = _screenSize.width > 0 ? _screenSize.width : 400.0;
        final sh = _screenSize.height > 0 ? _screenSize.height : 800.0;
        _particles.add(
          _Particle(
            x: sw / 2,
            y: sh * _targetLineFactor,
            vx: 0,
            vy: 0,
            size: 28,
            maxLife: 0.60,
            color: const Color(0xFFFFD166),
            isRing: true,
          ),
        );
        _nextDropIdx++;
      }

      // Subtle automatic beat pulse on real tracked downbeats!
      while (_nextDownbeatIdx < _gridLines.length &&
          _gridLines[_nextDownbeatIdx].timeMs <= effectiveTimeMs) {
        if (_gridLines[_nextDownbeatIdx].isDownbeat) {
          _beatPulse = max(_beatPulse, 0.72 + _liveDrop * 0.28);
        } else {
          _beatPulse = max(_beatPulse, 0.30 + _liveDrop * 0.22);
        }
        _nextDownbeatIdx++;
      }

      bool allSettled = true;
      for (final tile in _chart) {
        _updateTilePosition(tile, effectiveTimeMs);

        if (tile.isHolding && tile.isLong) {
          final progress = ((effectiveTimeMs - tile.targetTimeMs) /
                  max(1, tile.durationMs))
              .clamp(0.0, 1.0);
          tile.holdProgress = progress;
          final tick = (progress * 8).floor();
          if (tick > tile.holdTickCount) {
            final gained = tick - tile.holdTickCount;
            tile.holdTickCount = tick;
            final comboMult = _overdriveActive ? 2.0 : (_feverActive ? 1.5 : 1.0);
            _score +=
                (22 * gained * _mode.scoreMultiplier * comboMult).round();
            _combo += gained;
            if (_combo > _maxCombo) _maxCombo = _combo;
            _feverActive = _combo >= 30;
            _overdriveActive = _combo >= 60;
            _scoreNotifier.value = _score;
            _comboNotifier.value = _combo;
            Haptics.light();
          }
          if (progress >= 1.0) {
            tile.isHolding = false;
            tile.isHit = true;
            final comboMult = _overdriveActive ? 2.0 : (_feverActive ? 1.5 : 1.0);
            _score += (120 * _mode.scoreMultiplier * comboMult).round();
            _scoreNotifier.value = _score;
            _beatPulse = 1.0;
            Haptics.medium();
            final sw = _screenSize.width > 0 ? _screenSize.width : 400.0;
            final sh = _screenSize.height > 0 ? _screenSize.height : 800.0;
            _spawnHitParticles(
              (tile.lane + 0.5) * (sw / 4),
              sh * _targetLineFactor,
              widget.appTheme.tileHitColor,
              intensity: 1.25,
            );
          }
        }

        if (!tile.isHit && !tile.isHolding && !tile.isMissed) {
          allSettled = false;
          if (effectiveTimeMs >
              tile.targetTimeMs + _mode.hitWindowMs + 40) {
            tile.isMissed = true;
            _missCount++;
            final sw = _screenSize.width > 0 ? _screenSize.width : 400.0;
            final sh = _screenSize.height > 0 ? _screenSize.height : 800.0;
            _triggerMistake(
              tile.lane,
              Offset((tile.lane + 0.5) * (sw / 4), sh * _targetLineFactor),
            );
            if (!_allowMistakes && _status == GameStatus.gameOver) {
              _frameNotifier.tick();
              return;
            }
          }
        }
      }

      if (_songDurationMs > 500) {
        final prog = (_estimatedSongTimeMs / _songDurationMs).clamp(0.0, 1.0);
        if ((prog - _progressNotifier.value).abs() >= 0.002) {
          _progressNotifier.value = prog;
        }
      }

      final chartDone = _chart.isNotEmpty && allSettled;
      final audioDone = _hasAudio ? _songAudioFinished : chartDone;
      if (chartDone && (audioDone || effectiveTimeMs >= _songDurationMs - 350)) {
        _triggerVictory();
      } else if (_songAudioFinished && allSettled) {
        _triggerVictory();
      }
    }

    _frameNotifier.tick();
  }

  Future<void> _beginPlayback() async {
    if (!mounted || _status != GameStatus.ready || _isPreparing) return;

    _resetRunState();
    _lastTickUs = _monotonic.elapsedMicroseconds;
    _status = GameStatus.playing;
    unawaited(DownloadService.instance.markSongPlayed(widget.song));

    if (_hasAudio) {
      final ok = await AudioService.instance.playPreparedSong();
      if (!mounted) return;
      if (!ok) {
        _status = GameStatus.ready;
        await _prepareGame(forceStreamRefresh: true);
        return;
      }
    }

    if (!_ticker.isActive) {
      _ticker.start();
    }
    setState(() {});
  }

  Future<void> _selectMode(SongDifficulty mode) async {
    if (_mode == mode) return;
    Haptics.select();
    await StorageService.setDifficulty(widget.song.id, mode);
    setState(() {
      _mode = mode;
      _rebuildChart();
      _resetRunState();
    });
  }

  void _pauseGame() {
    if (_status != GameStatus.playing && _status != GameStatus.countdown) return;
    _countdownTimer?.cancel();
    _countdownNotifier.value = 0;
    AudioService.instance.pauseSong();
    setState(() => _status = GameStatus.paused);
  }

  void _resumeWithCountdown() {
    if (_status != GameStatus.paused) return;
    setState(() => _status = GameStatus.countdown);
    _countdownNotifier.value = 3;
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(milliseconds: 360), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final next = _countdownNotifier.value - 1;
      if (next <= 0) {
        t.cancel();
        _countdownNotifier.value = 0;
        _lastTickUs = _monotonic.elapsedMicroseconds;
        setState(() => _status = GameStatus.playing);
        AudioService.instance.resumeSong();
      } else {
        _countdownNotifier.value = next;
        Haptics.select();
      }
    });
  }

  void _triggerMistake(int lane, [Offset? mistapOffset]) {
    _shakeIntensity = 6.0;
    _feverActive = false;
    _overdriveActive = false;
    if (!_allowMistakes) {
      _triggerGameOver(lane, mistapOffset);
      return;
    }
    _combo = 0;
    _comboNotifier.value = 0;
    Haptics.heavy();
    if (mistapOffset != null) {
      _feedbacks.add(
        HitFeedback(
          quality: HitQuality.miss,
          x: mistapOffset.dx,
          y: mistapOffset.dy,
          timestampUs: _monotonic.elapsedMicroseconds,
        ),
      );
    }
    _frameNotifier.tick();
  }

  int _computeAccuracyPercent() {
    final judged = _perfectCount + _greatCount + _goodCount + _missCount;
    if (judged == 0) return 100;
    final weighted =
        _perfectCount * 1.0 + _greatCount * 0.78 + _goodCount * 0.5;
    return ((weighted / judged) * 100).round().clamp(0, 100);
  }

  int? _suggestedCalibrationDeltaMs() {
    if (_signedOffsetsMs.length < 12) return null;
    final avg = _signedOffsetsMs.reduce((a, b) => a + b) / _signedOffsetsMs.length;
    if (avg.abs() < 18.0) return null;
    return (avg / 5.0).round() * 5;
  }

  int _calculateStars({required bool isWin}) {
    final acc = _computeAccuracyPercent();
    if (isWin) {
      if (acc >= 90) return 3;
      if (acc >= 70) return 2;
      return 1;
    }
    final prog = _progressNotifier.value;
    if (prog >= 0.75) return 2;
    if (prog >= 0.40) return 1;
    return 0;
  }

  String _gradeFor(int accuracy) {
    if (accuracy >= 96) return 'S+';
    if (accuracy >= 90) return 'S';
    if (accuracy >= 80) return 'A';
    if (accuracy >= 65) return 'B';
    return 'C';
  }

  void _triggerGameOver(int lane, [Offset? mistapOffset]) {
    _status = GameStatus.gameOver;
    _failedLane = lane;
    AudioService.instance.stopSong();
    Haptics.heavy();
    if (mistapOffset != null) {
      _feedbacks.add(
        HitFeedback(
          quality: HitQuality.miss,
          x: mistapOffset.dx,
          y: mistapOffset.dy,
          timestampUs: _monotonic.elapsedMicroseconds,
        ),
      );
    }
    final acc = _computeAccuracyPercent();
    final avgOff = _signedOffsetsMs.isEmpty
        ? null
        : _signedOffsetsMs.reduce((a, b) => a + b) / _signedOffsetsMs.length;
    UsageLogService.instance.logPlaySession(
      mode: _mode.id,
      speedLevel: _speedLevel,
      score: _score,
      accuracy: acc,
      maxCombo: _maxCombo,
      perfect: _perfectCount,
      great: _greatCount,
      good: _goodCount,
      miss: _missCount,
      isWin: false,
      allowMistakes: _allowMistakes,
      audioOffsetMs: _audioOffsetMs,
      nativeClock: AudioService.instance.isUsingNativeClock,
      avgSignedOffsetMs: avgOff,
    );
    StorageService.setModeHighScore(widget.song.id, _mode, _score).then((isRec) {
      if (mounted && isRec) setState(() => _isNewModeRecord = true);
    });
    StorageService.setModeBestCombo(widget.song.id, _mode, _maxCombo);
    StorageService.setModeBestAccuracy(widget.song.id, _mode, acc);
    StorageService.setModeStars(
      widget.song.id,
      _mode,
      _calculateStars(isWin: false),
    );
    setState(() {});
  }

  void _triggerVictory() {
    if (_status == GameStatus.victory) return;
    _status = GameStatus.victory;
    AudioService.instance.stopSong();
    Haptics.medium();

    final acc = _computeAccuracyPercent();
    final avgOff = _signedOffsetsMs.isEmpty
        ? null
        : _signedOffsetsMs.reduce((a, b) => a + b) / _signedOffsetsMs.length;
    UsageLogService.instance.logPlaySession(
      mode: _mode.id,
      speedLevel: _speedLevel,
      score: _score,
      accuracy: acc,
      maxCombo: _maxCombo,
      perfect: _perfectCount,
      great: _greatCount,
      good: _goodCount,
      miss: _missCount,
      isWin: true,
      allowMistakes: _allowMistakes,
      audioOffsetMs: _audioOffsetMs,
      nativeClock: AudioService.instance.isUsingNativeClock,
      avgSignedOffsetMs: avgOff,
    );
    StorageService.setModeHighScore(widget.song.id, _mode, _score).then((isRec) {
      if (mounted && isRec) setState(() => _isNewModeRecord = true);
    });
    StorageService.setModeStars(
      widget.song.id,
      _mode,
      _calculateStars(isWin: true),
    );
    StorageService.setModeBestCombo(widget.song.id, _mode, _maxCombo);
    StorageService.setModeBestAccuracy(widget.song.id, _mode, acc);

    StorageService.incrementSpeedLevel(widget.song.id).then((nextSpeed) {
      if (mounted) {
        setState(() {
          _newSpeedLevel = nextSpeed;
        });
      }
    });
    setState(() {});
  }

  void _spawnHitParticles(
    double x,
    double y,
    Color baseColor, {
    double intensity = 1.0,
  }) {
    final quirk = widget.appTheme.quirk;
    if (quirk == ThemeQuirk.amoledRipples || quirk == ThemeQuirk.neonScanlines) {
      _particles.add(
        _Particle(
          x: x,
          y: y,
          vx: 0,
          vy: 0,
          size: 16,
          maxLife: 0.34,
          color: baseColor,
          isRing: true,
        ),
      );
    }

    final count = quirk == ThemeQuirk.studioClean ? 6 : 11;
    final scaledCount = (count * intensity).round();
    for (int i = 0; i < scaledCount; i++) {
      final angle = _rng.nextDouble() * pi * 2;
      final speed = (95 + _rng.nextDouble() * 195) * intensity;
      _particles.add(
        _Particle(
          x: x,
          y: y,
          vx: cos(angle) * speed,
          vy: sin(angle) * speed - 90,
          size: 3.5 + _rng.nextDouble() * 4.5,
          maxLife: 0.28 + _rng.nextDouble() * 0.24,
          color: i.isEven ? baseColor : widget.appTheme.tileBorder,
          rotation: _rng.nextDouble() * pi,
          vRot: (_rng.nextDouble() - 0.5) * 9,
          isSquare: quirk == ThemeQuirk.pixelArcade,
        ),
      );
    }
  }

  void _onPointerDown(PointerDownEvent event, Size screenSize) {
    if (_status != GameStatus.playing) return;

    final laneWidth = screenSize.width / 4;
    final tapX = event.localPosition.dx;
    final tapY = event.localPosition.dy;
    final tapLane = (tapX / laneWidth).floor().clamp(0, 3);
    final tapYFraction = tapY / screenSize.height;

    _laneFlash[tapLane] = 1.0;

    final effectiveTimeMs = _estimatedSongTimeMs - _audioOffsetMs;

    GameTile? hitTile;
    double bestTimeErr = double.infinity;

    for (final t in _chart) {
      if (t.isHit || t.isHolding || t.isMissed) continue;
      if (t.lane != tapLane) continue;

      final timeErr = (effectiveTimeMs - t.targetTimeMs).abs();
      final withinTiming = timeErr <= _mode.hitWindowMs;

      final tileTop = t.isLong ? t.tailY : (t.y - _tapTileHeightFactor);
      final withinVisual =
          tapYFraction >= (tileTop - 0.04) && tapYFraction <= (t.y + 0.05);

      if (withinTiming || withinVisual) {
        if (timeErr < bestTimeErr) {
          bestTimeErr = timeErr;
          hitTile = t;
        }
      }
    }

    if (hitTile == null) {
      _missCount++;
      _triggerMistake(tapLane, Offset(tapX, tapY));
      return;
    }

    final signedErr = effectiveTimeMs - hitTile.targetTimeMs;
    final absErr = signedErr.abs();
    if (absErr <= 220) {
      _signedOffsetsMs.add(signedErr.round());
    }

    HitQuality quality;
    int basePts;
    String? timingHint;
    int? offsetHint;

    if (absErr <= _mode.perfectWindowMs) {
      quality = HitQuality.perfect;
      basePts = 100;
      _perfectCount++;
    } else if (absErr <= _mode.greatWindowMs) {
      quality = HitQuality.great;
      basePts = 80;
      _greatCount++;
      timingHint = signedErr < 0
          ? AppLocalizations.of(context).hintEarly
          : AppLocalizations.of(context).hintLate;
      offsetHint = signedErr.round();
    } else {
      quality = HitQuality.good;
      basePts = 55;
      _goodCount++;
      timingHint = signedErr < 0
          ? AppLocalizations.of(context).hintEarly
          : AppLocalizations.of(context).hintLate;
      offsetHint = signedErr.round();
    }

    _combo++;
    if (_combo > _maxCombo) _maxCombo = _combo;
    final justEnteredFever = !_feverActive && _combo >= 30;
    final justEnteredOverdrive = !_overdriveActive && _combo >= 60;
    _feverActive = _combo >= 30;
    _overdriveActive = _combo >= 60;
    final comboMult = _overdriveActive ? 2.0 : (_feverActive ? 1.5 : 1.0);

    _score += ((basePts + min(80, _combo * 2)) *
            _mode.scoreMultiplier *
            comboMult)
        .round();
    _scoreNotifier.value = _score;
    _comboNotifier.value = _combo;
    _beatPulse = hitTile.instrument == InstrumentType.kick || hitTile.isAccent
        ? 1.0
        : 0.72;

    if (hitTile.isLong) {
      hitTile.isHolding = true;
      hitTile.holdProgress = 0.0;
      hitTile.holdTickCount = 0;
      _activePointerTiles[event.pointer] = hitTile.id;
    } else {
      hitTile.isHit = true;
    }

    // Instrument-matched tactile haptics + milestone shockwave rings every 50 combo!
    if (_combo > 0 && _combo % 50 == 0) {
      final sw = _screenSize.width > 0 ? _screenSize.width : 400.0;
      final sh = _screenSize.height > 0 ? _screenSize.height : 800.0;
      _particles.add(
        _Particle(
          x: sw / 2,
          y: sh * _targetLineFactor,
          vx: 0,
          vy: 0,
          size: 24,
          maxLife: 0.52,
          color: _overdriveActive
              ? const Color(0xFFFF2E97)
              : const Color(0xFFFFD166),
          isRing: true,
        ),
      );
      _shakeIntensity = max(_shakeIntensity, 3.2);
    }
    if (hitTile.instrument == InstrumentType.kick ||
        justEnteredFever ||
        justEnteredOverdrive) {
      Haptics.heavy();
    } else if (hitTile.instrument == InstrumentType.snare ||
        (_combo > 0 && _combo % 50 == 0)) {
      Haptics.medium();
    } else {
      Haptics.light();
    }

    final feedbackColor = quality == HitQuality.perfect
        ? const Color(0xFFFFD166)
        : (quality == HitQuality.great
            ? widget.appTheme.playBg
            : widget.appTheme.particleColor);
    _spawnHitParticles(
      tapX,
      tapY,
      feedbackColor,
      intensity: (quality == HitQuality.perfect ? 1.2 : 0.85) *
          (hitTile.isAccent ? 1.25 : 1.0),
    );

    _feedbacks.add(
      HitFeedback(
        quality: quality,
        x: tapX,
        y: tapY,
        timestampUs: _monotonic.elapsedMicroseconds,
        timingHint: timingHint,
        offsetMs: offsetHint,
      ),
    );
    _frameNotifier.tick();
  }

  void _onPointerMove(PointerMoveEvent event, Size screenSize) {
    final tileId = _activePointerTiles[event.pointer];
    if (tileId == null) return;
    for (final tile in _chart) {
      if (tile.id == tileId && tile.isHolding) {
        final laneWidth = screenSize.width / 4;
        final currentLane =
            (event.localPosition.dx / laneWidth).floor().clamp(0, 3);
        if (currentLane != tile.lane) {
          tile.isHolding = false;
          tile.isHit = true;
          _activePointerTiles.remove(event.pointer);
        }
        break;
      }
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    final tileId = _activePointerTiles.remove(event.pointer);
    if (tileId == null) return;
    for (final tile in _chart) {
      if (tile.id == tileId && tile.isHolding) {
        tile.isHolding = false;
        tile.isHit = true;
        if (tile.holdProgress >= 0.78) {
          final comboMult = _overdriveActive ? 2.0 : (_feverActive ? 1.5 : 1.0);
          _score += (90 * _mode.scoreMultiplier * comboMult).round();
          _scoreNotifier.value = _score;
          Haptics.medium();
        }
        break;
      }
    }
  }

  void _onPointerCancel(PointerCancelEvent event) {
    final tileId = _activePointerTiles.remove(event.pointer);
    if (tileId == null) return;
    for (final tile in _chart) {
      if (tile.id == tileId && tile.isHolding) {
        tile.isHolding = false;
        tile.isHit = true;
        break;
      }
    }
  }

  Future<void> _replay({bool bumpSpeed = false}) async {
    Haptics.select();
    if (bumpSpeed && _newSpeedLevel != null) {
      _speedLevel = _newSpeedLevel!;
    } else {
      _speedLevel = StorageService.getSpeedLevel(widget.song.id);
    }
    _resetRunState();
    setState(() {});
    if (_localAudioPath == null &&
        widget.song.isOnline &&
        (_resolvedStream == null || _resolvedStream!.isExpired)) {
      await _prepareGame(forceStreamRefresh: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _loadGeneration++;
    _detachBgJobListener();
    _countdownTimer?.cancel();
    _ticker.dispose();
    _monotonic.stop();
    _durationSub?.cancel();
    _positionSub?.cancel();
    _completeSub?.cancel();
    _focusLostSub?.cancel();
    _stateSub?.cancel();
    _frameNotifier.dispose();
    _scoreNotifier.dispose();
    _comboNotifier.dispose();
    _progressNotifier.dispose();
    _countdownNotifier.dispose();
    _prepareProgressNotifier.dispose();
    _prepareStatusNotifier.dispose();
    AudioService.instance.stopSong(clearPrepared: true);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.appTheme;
    final l10n = AppLocalizations.of(context);
    final qualityLabels = {
      HitQuality.perfect: l10n.qualityPerfect,
      HitQuality.great: l10n.qualityGreat,
      HitQuality.good: l10n.qualityGood,
      HitQuality.miss: l10n.qualityMiss,
    };

    return Scaffold(
      backgroundColor: theme.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, constraints.maxHeight);
                _screenSize = size;
                return RepaintBoundary(
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (e) => _onPointerDown(e, size),
                    onPointerMove: (e) => _onPointerMove(e, size),
                    onPointerUp: _onPointerUp,
                    onPointerCancel: _onPointerCancel,
                    child: CustomPaint(
                      size: size,
                      painter: _GameTilesPainter(
                        repaint: _frameNotifier,
                        tiles: _chart,
                        gridLines: _gridLines,
                        feedbacks: _feedbacks,
                        particles: _particles,
                        ambient: _ambient,
                        laneFlash: _laneFlash,
                        appTheme: theme,
                        failedLane: _failedLane,
                        targetLineFactor: _targetLineFactor,
                        tapTileHeightFactor: _tapTileHeightFactor,
                        leadTimeMs: () => _leadTimeMs,
                        songTimeMs: () => _estimatedSongTimeMs - _audioOffsetMs,
                        ambientTime: () => _ambientTime,
                        beatPulse: () => _beatPulse,
                        liveLow: () => _liveLow,
                        liveMid: () => _liveMid,
                        liveHigh: () => _liveHigh,
                        liveEnergy: () => _liveEnergy,
                        liveBuildup: () => _liveBuildup,
                        liveDrop: () => _liveDrop,
                        dropFlash: () => _dropFlash,
                        shakeIntensity: () => _shakeIntensity,
                        isFever: () => _feverActive,
                        isOverdrive: () => _overdriveActive,
                        monotonicUs: () => _monotonic.elapsedMicroseconds,
                        qualityLabels: qualityLabels,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Razor-thin top progress line (no blur!)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: ValueListenableBuilder<double>(
                valueListenable: _progressNotifier,
                builder: (_, val, _) => LinearProgressIndicator(
                  value: val,
                  minHeight: 3.5,
                  backgroundColor: Colors.transparent,
                  valueColor: AlwaysStoppedAnimation<Color>(theme.playBg),
                ),
              ),
            ),
          ),

          // Minimal floating transparent HUD
          Positioned(
            top: 10,
            left: 8,
            right: 8,
            child: SafeArea(
              bottom: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: theme.textPrimary,
                      size: 22,
                      shadows: const [
                        Shadow(color: Colors.black54, blurRadius: 8),
                      ],
                    ),
                    onPressed: () {
                      Haptics.select();
                      Navigator.of(context).pop();
                    },
                  ),
                  IgnorePointer(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ValueListenableBuilder<int>(
                          valueListenable: _scoreNotifier,
                          builder: (_, score, _) => Text(
                            '$score',
                            style: TextStyle(
                              fontFamily: 'Fredoka',
                              fontSize: 34,
                              height: 1.0,
                              fontWeight: FontWeight.w900,
                              color: theme.textPrimary,
                              shadows: const [
                                Shadow(color: Colors.black54, blurRadius: 10),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Color(_mode.colorValue)
                                    .withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Color(_mode.colorValue)
                                      .withValues(alpha: 0.8),
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                '${_mode.label} • ${_speedLevel}x',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.6,
                                  color: theme.textPrimary,
                                ),
                              ),
                            ),
                            if (_beatMapAnalyzed) ...[
                              const SizedBox(width: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.playBg.withValues(alpha: 0.30),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${_detectedBpm.round()} BPM',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.5,
                                    color: theme.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        ValueListenableBuilder<int>(
                          valueListenable: _comboNotifier,
                          builder: (_, combo, _) {
                            if (combo < 2) return const SizedBox.shrink();
                            return Text(
                              _overdriveActive
                                  ? '⚡ ${l10n.comboLabel(combo)} • ${l10n.overdriveLabel}'
                                  : (_feverActive
                                      ? '🔥 ${l10n.comboLabel(combo)} • 1.5x'
                                      : l10n.comboLabel(combo)),
                              style: TextStyle(
                                color: _overdriveActive
                                    ? const Color(0xFFFF2E97)
                                    : (_feverActive
                                        ? const Color(0xFFFFD166)
                                        : theme.tileHitColor),
                                fontSize: _overdriveActive ? 14 : 13,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                                shadows: const [
                                  Shadow(color: Colors.black54, blurRadius: 8),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      _status == GameStatus.paused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                      color: theme.textPrimary,
                      size: 28,
                      shadows: const [
                        Shadow(color: Colors.black54, blurRadius: 8),
                      ],
                    ),
                    onPressed: () {
                      Haptics.select();
                      if (_status == GameStatus.playing ||
                          _status == GameStatus.countdown) {
                        _pauseGame();
                      } else if (_status == GameStatus.paused) {
                        _resumeWithCountdown();
                      }
                    },
                  ),
                ],
              ),
            ),
          ),

          // Sleek READY launch panel (eliminates START-tile teleport completely!)
          if (_status == GameStatus.ready && _prepareError == null)
            _buildReadyCard(theme, l10n),

          if (_status == GameStatus.countdown)
            IgnorePointer(
              child: Center(
                child: ValueListenableBuilder<int>(
                  valueListenable: _countdownNotifier,
                  builder: (_, val, _) => Text(
                    '$val',
                    style: TextStyle(
                      fontFamily: 'Fredoka',
                      fontSize: 96,
                      fontWeight: FontWeight.w900,
                      color: theme.playBg,
                      shadows: const [
                        Shadow(color: Colors.black54, blurRadius: 20),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          if (_status == GameStatus.ready && _prepareError != null)
            _buildStreamErrorOverlay(theme, l10n),
          if (_status == GameStatus.paused) _buildPauseOverlay(theme, l10n),
          if (_status == GameStatus.gameOver)
            _buildEndOverlay(theme, l10n, isWin: false),
          if (_status == GameStatus.victory)
            _buildEndOverlay(theme, l10n, isWin: true),
        ],
      ),
    );
  }

  Widget _buildReadyCard(AppThemeData theme, AppLocalizations l10n) {
    return Positioned(
      left: 18,
      right: 18,
      bottom: 24,
      child: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: theme.dialogBg.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: theme.border, width: 1.6),
            boxShadow: const [
              BoxShadow(
                color: Colors.black45,
                blurRadius: 20,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Fredoka',
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            color: theme.textPrimary,
                          ),
                        ),
                        Text(
                          widget.song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: theme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_beatMapAnalyzed && !_isPreparing)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.playBg.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: theme.playBg, width: 1),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.graphic_eq_rounded,
                            color: theme.playBg,
                            size: 13,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            l10n.beatSyncedBadge,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: theme.playBg,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_isPreparing) ...[
                ValueListenableBuilder<double>(
                  valueListenable: _prepareProgressNotifier,
                  builder: (_, p, _) => ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: p,
                      minHeight: 7,
                      backgroundColor: theme.surfaceVariant,
                      valueColor: AlwaysStoppedAnimation<Color>(theme.playBg),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ValueListenableBuilder<String>(
                  valueListenable: _prepareStatusNotifier,
                  builder: (_, s, _) => Text(
                    s,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                      color: theme.textMuted,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    Haptics.select();
                    // Detach UI while letting BackgroundSongService finish downloading & analyzing!
                    Navigator.of(context).pop();
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    side: BorderSide(color: theme.playBg.withValues(alpha: 0.7), width: 1.3),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: Icon(
                    Icons.open_in_new_rounded,
                    size: 16,
                    color: theme.playBg,
                  ),
                  label: Text(
                    l10n.runInBackground,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                      color: theme.playBg,
                    ),
                  ),
                ),
              ] else ...[
                // Instrument & stats summary
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _infoChip(theme, '${_detectedBpm.round()} BPM', theme.playBg),
                    _infoChip(
                      theme,
                      l10n.notesCountLabel(_chart.length),
                      theme.textSecondary,
                    ),
                    _infoChip(
                      theme,
                      l10n.speedBadgeLabel(_speedLevel),
                      const Color(0xFFF59E0B),
                    ),
                    if ((_instrumentCounts[InstrumentType.kick] ?? 0) > 0)
                      _infoChip(
                        theme,
                        'KICK ${_instrumentCounts[InstrumentType.kick]}',
                        const Color(0xFFFF6B35),
                      ),
                    if ((_instrumentCounts[InstrumentType.snare] ?? 0) > 0)
                      _infoChip(
                        theme,
                        'SNARE ${_instrumentCounts[InstrumentType.snare]}',
                        const Color(0xFFFACC15),
                      ),
                    if ((_instrumentCounts[InstrumentType.melody] ?? 0) > 0)
                      _infoChip(
                        theme,
                        'MELODY ${_instrumentCounts[InstrumentType.melody]}',
                        theme.tileColor,
                      ),
                    if (_dropTimesMs.isNotEmpty)
                      _infoChip(
                        theme,
                        l10n.dropsCount(_dropTimesMs.length),
                        const Color(0xFFFF2E97),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                // All 4 classic modes unlocked! Each tracks its own personal best & stars.
                Row(
                  children: SongDifficulty.values.map((m) {
                    final active = m == _mode;
                    final col = Color(m.colorValue);
                    final modeBest =
                        StorageService.getModeHighScore(widget.song.id, m);
                    final modeStars =
                        StorageService.getModeStars(widget.song.id, m);
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2.5),
                        child: GestureDetector(
                          onTap: () => _selectMode(m),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 2,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? col.withValues(alpha: 0.26)
                                  : theme.surfaceVariant,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: active ? col : theme.border,
                                width: active ? 1.8 : 1.1,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  m.label,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    color: active ? col : theme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: List.generate(3, (i) {
                                    return Icon(
                                      i < modeStars
                                          ? Icons.star_rounded
                                          : Icons.star_outline_rounded,
                                      size: 9.5,
                                      color: i < modeStars
                                          ? const Color(0xFFFFB800)
                                          : theme.textMuted.withValues(alpha: 0.45),
                                    );
                                  }),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  modeBest > 0 ? '$modeBest' : '—',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                    color: modeBest > 0
                                        ? (active ? theme.textPrimary : theme.textMuted)
                                        : theme.textMuted.withValues(alpha: 0.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 7),
                Text(
                  '${_mode.layerDescription}  •  ${_mode.scoreMultiplier}x pts',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(_mode.colorValue),
                  ),
                ),
                const SizedBox(height: 10),
                _buildSelectedModeBestBanner(theme, l10n),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () {
                    Haptics.select();
                    _beginPlayback();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.playBg,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(52),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 26),
                  label: Text(
                    '${l10n.start}  •  ${_speedLevel}x',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedModeBestBanner(
    AppThemeData theme,
    AppLocalizations l10n,
  ) {
    final modeColor = Color(_mode.colorValue);
    final bestScore = StorageService.getModeHighScore(widget.song.id, _mode);
    final bestStars = StorageService.getModeStars(widget.song.id, _mode);
    final bestAcc = StorageService.getModeBestAccuracy(widget.song.id, _mode);
    final bestCombo = StorageService.getModeBestCombo(widget.song.id, _mode);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: modeColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: modeColor.withValues(alpha: 0.55),
          width: 1.3,
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.emoji_events_rounded, color: modeColor, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.modeBestBanner(_mode.label),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.9,
                    color: modeColor,
                  ),
                ),
                Text(
                  bestScore > 0 ? '$bestScore' : l10n.noRecordYet,
                  style: TextStyle(
                    fontFamily: 'Fredoka',
                    fontSize: bestScore > 0 ? 20 : 13.5,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                    color: bestScore > 0 ? theme.textPrimary : theme.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (bestScore > 0)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(3, (i) {
                    final active = i < bestStars;
                    return Icon(
                      active ? Icons.star_rounded : Icons.star_outline_rounded,
                      size: 14,
                      color: active ? const Color(0xFFFFB800) : theme.border,
                    );
                  }),
                ),
                const SizedBox(height: 2),
                Text(
                  '$bestAcc% • ${bestCombo}x',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: theme.textSecondary,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _infoChip(AppThemeData theme, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
          color: color,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _buildStreamErrorOverlay(AppThemeData theme, AppLocalizations l10n) {
    return Container(
      color: Colors.black.withValues(alpha: 0.72),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 32),
          padding: const EdgeInsets.all(26),
          decoration: BoxDecoration(
            color: theme.dialogBg,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: theme.border, width: 1.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 42,
                color: Color(0xFFEF4444),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.streamErrorTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Fredoka',
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: theme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _prepareError ?? l10n.streamErrorHint,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: theme.textMuted,
                ),
              ),
              const SizedBox(height: 22),
              ElevatedButton(
                onPressed: () {
                  Haptics.select();
                  _prepareGame(forceStreamRefresh: true);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.playBg,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(50),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  l10n.retry,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  side: BorderSide(color: theme.border, width: 2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  l10n.home,
                  style: TextStyle(
                    color: theme.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPauseOverlay(AppThemeData theme, AppLocalizations l10n) {
    return Container(
      color: Colors.black.withValues(alpha: 0.65),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 32),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: theme.dialogBg,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: theme.border, width: 1.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.paused,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                  color: theme.textPrimary,
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () {
                  Haptics.select();
                  _resumeWithCountdown();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.playBg,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(54),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  l10n.resume,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  side: BorderSide(color: theme.border, width: 2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  l10n.home,
                  style: TextStyle(
                    color: theme.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEndOverlay(
    AppThemeData theme,
    AppLocalizations l10n, {
    required bool isWin,
  }) {
    final stars = _calculateStars(isWin: isWin);
    final acc = _computeAccuracyPercent();
    final grade = _gradeFor(acc);
    final modeHighScore = max(
      _score,
      StorageService.getModeHighScore(widget.song.id, _mode),
    );
    final modeBestAcc = max(
      acc,
      StorageService.getModeBestAccuracy(widget.song.id, _mode),
    );
    final nextSpeed = _newSpeedLevel ?? (_speedLevel + 1);
    final suggestedDelta = _suggestedCalibrationDeltaMs();

    return Container(
      color: Colors.black.withValues(alpha: 0.78),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 24),
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: theme.dialogBg,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: isWin ? theme.playBg : const Color(0xFFEF4444),
              width: 1.8,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isWin ? l10n.songCompleted : l10n.outOfRhythm,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: isWin ? theme.playBg : const Color(0xFFEF4444),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.playBg.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: theme.playBg, width: 1.5),
                    ),
                    child: Text(
                      grade,
                      style: TextStyle(
                        fontFamily: 'Fredoka',
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: theme.playBg,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Row(
                    children: List.generate(3, (i) {
                      final active = i < stars;
                      return Icon(
                        active
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: active ? const Color(0xFFFFB800) : theme.border,
                        size: 34,
                      );
                    }),
                  ),
                ],
              ),
              if (isWin || _isNewModeRecord) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  alignment: WrapAlignment.center,
                  children: [
                    if (_isNewModeRecord)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Color(_mode.colorValue).withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Color(_mode.colorValue),
                            width: 1.2,
                          ),
                        ),
                        child: Text(
                          l10n.newModeRecord(_mode.label),
                          style: TextStyle(
                            color: Color(_mode.colorValue),
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    if (isWin)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          l10n.speedUpNotice(_speedLevel, nextSpeed),
                          style: const TextStyle(
                            color: Color(0xFFF59E0B),
                            fontWeight: FontWeight.w900,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: theme.surfaceVariant,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    _statRow(theme, '${l10n.score} (${_mode.label})', '$_score'),
                    const SizedBox(height: 4),
                    _statRow(
                      theme,
                      '${_mode.label} ${l10n.bestScore}',
                      '$modeHighScore',
                    ),
                    const SizedBox(height: 4),
                    _statRow(theme, l10n.accuracy, '$acc% (BEST $modeBestAcc%)'),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _miniStat('P', _perfectCount, const Color(0xFFFFD166)),
                        _miniStat('GR', _greatCount, theme.playBg),
                        _miniStat('GD', _goodCount, theme.particleColor),
                        _miniStat('M', _missCount, const Color(0xFFEF4444)),
                      ],
                    ),
                  ],
                ),
              ),
              if (suggestedDelta != null) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final newOffset =
                        (_audioOffsetMs + suggestedDelta).clamp(-300, 300);
                    await StorageService.setAudioOffsetMs(newOffset);
                    if (!mounted) return;
                    setState(() {
                      _audioOffsetMs = newOffset;
                      _signedOffsetsMs.clear();
                    });
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          duration: const Duration(milliseconds: 1400),
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: theme.dialogBg,
                          content: Text(
                            'Sync offset set to ${newOffset >= 0 ? '+' : ''}${newOffset}ms',
                            style: TextStyle(
                              color: theme.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      );
                  },
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: theme.playBg, width: 1.2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: Icon(Icons.tune_rounded, size: 16, color: theme.playBg),
                  label: Text(
                    l10n.autoSyncLabel(
                      '${suggestedDelta >= 0 ? '+' : ''}$suggestedDelta',
                    ),
                    style: TextStyle(
                      color: theme.playBg,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: () => _replay(bumpSpeed: isWin),
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      isWin ? theme.playBg : const Color(0xFFEF4444),
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(50),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  isWin
                      ? '${l10n.playAgain} (${nextSpeed}x)'
                      : l10n.tryAgain,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (isWin && _speedLevel >= 1)
                TextButton(
                  onPressed: () async {
                    Haptics.select();
                    await StorageService.setSpeedLevel(widget.song.id, 1);
                    await _replay(bumpSpeed: false);
                  },
                  child: Text(
                    l10n.resetSpeedTo1x,
                    style: TextStyle(
                      color: theme.textMuted,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  side: BorderSide(color: theme.border, width: 2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  l10n.home,
                  style: TextStyle(
                    color: theme.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statRow(AppThemeData theme, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: theme.textMuted,
            fontWeight: FontWeight.w800,
            fontSize: 13,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: theme.textPrimary,
            fontWeight: FontWeight.w900,
            fontSize: 16,
          ),
        ),
      ],
    );
  }

  Widget _miniStat(String tag, int count, Color color) {
    return Column(
      children: [
        Text(
          '$count',
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w900,
            fontSize: 15,
          ),
        ),
        Text(
          tag,
          style: TextStyle(
            color: color.withValues(alpha: 0.75),
            fontWeight: FontWeight.w800,
            fontSize: 10,
          ),
        ),
      ],
    );
  }
}

class _GameTilesPainter extends CustomPainter {
  final List<GameTile> tiles;
  final List<BeatGridLine> gridLines;
  final List<HitFeedback> feedbacks;
  final List<_Particle> particles;
  final List<_AmbientPiece> ambient;
  final List<double> laneFlash;
  final AppThemeData appTheme;
  final int failedLane;
  final double targetLineFactor;
  final double tapTileHeightFactor;
  final double Function() leadTimeMs;
  final double Function() songTimeMs;
  final double Function() ambientTime;
  final double Function() beatPulse;
  final double Function() liveLow;
  final double Function() liveMid;
  final double Function() liveHigh;
  final double Function() liveEnergy;
  final double Function() liveBuildup;
  final double Function() liveDrop;
  final double Function() dropFlash;
  final double Function() shakeIntensity;
  final bool Function() isFever;
  final bool Function() isOverdrive;
  final int Function() monotonicUs;
  final Map<HitQuality, String> qualityLabels;

  final Paint _bgPaint = Paint();
  final Paint _linePaint = Paint();
  final Paint _fillPaint = Paint();
  final Paint _borderPaint = Paint()..style = PaintingStyle.stroke;

  _GameTilesPainter({
    required Listenable repaint,
    required this.tiles,
    required this.gridLines,
    required this.feedbacks,
    required this.particles,
    required this.ambient,
    required this.laneFlash,
    required this.appTheme,
    required this.failedLane,
    required this.targetLineFactor,
    required this.tapTileHeightFactor,
    required this.leadTimeMs,
    required this.songTimeMs,
    required this.ambientTime,
    required this.beatPulse,
    required this.liveLow,
    required this.liveMid,
    required this.liveHigh,
    required this.liveEnergy,
    required this.liveBuildup,
    required this.liveDrop,
    required this.dropFlash,
    required this.shakeIntensity,
    required this.isFever,
    required this.isOverdrive,
    required this.monotonicUs,
    required this.qualityLabels,
  }) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final laneWidth = size.width / 4;
    final targetLineY = size.height * targetLineFactor;
    final t = ambientTime();
    final pulse = beatPulse();
    final low = liveLow();
    final mid = liveMid();
    final high = liveHigh();
    final energy = liveEnergy();
    final buildup = liveBuildup();
    final dropInt = liveDrop();
    final flash = dropFlash();
    final isDrop = energy > 0.68 || dropInt > 0.25;
    final quirk = appTheme.quirk;
    final shake = shakeIntensity();
    final fever = isFever();
    final overdrive = isOverdrive();

    canvas.save();
    if (shake > 0.2) {
      canvas.translate(
        sin(t * 75.0) * shake,
        cos(t * 62.0) * shake * 0.6,
      );
    }

    // 1. Background gradient
    _bgPaint.shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [appTheme.background, appTheme.backgroundAccent],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, _bgPaint);
    _bgPaint.shader = null;

    // 2. Theme Quirk background layers
    _paintThemeBackground(canvas, size, targetLineY, t, pulse, quirk);

    // 2b. LIVE 3-Band Spectral Energy Equalizer Bars & Reverb Bloom!
    if (low > 0.02 || mid > 0.02 || high > 0.02) {
      // Sub-bass reverb bloom pulsing outward behind the judgment line
      final bloomAlpha = (low * 0.22 + (isDrop ? 0.10 : 0.0)).clamp(0.0, 0.36);
      final bloomRect = Rect.fromCenter(
        center: Offset(size.width / 2, targetLineY),
        width: size.width * (0.95 + low * 0.2),
        height: 90 + low * 170 + pulse * 60,
      );
      _bgPaint.shader = RadialGradient(
        colors: [
          (fever ? const Color(0xFFFFD166) : appTheme.playBg)
              .withValues(alpha: bloomAlpha),
          Colors.transparent,
        ],
      ).createShader(bloomRect);
      canvas.drawRect(bloomRect, _bgPaint);
      _bgPaint.shader = null;

      // Vertical live edge spectrum bars (12 mirrored bars reacting to bass/mid/high!)
      const barCount = 12;
      final barSpacing = size.height / (barCount + 2);
      for (int i = 0; i < barCount; i++) {
        final frac = i / (barCount - 1);
        final bandE = frac < 0.35
            ? low
            : (frac < 0.72 ? mid : high);
        final wave = 0.72 + 0.28 * sin(t * 9.0 + i * 1.15);
        final barLen = (4.0 + bandE * wave * 28.0) * (isDrop ? 1.3 : 1.0);
        final y = size.height - (i + 1.5) * barSpacing;
        final barColor = frac < 0.35
            ? appTheme.playBg
            : (frac < 0.72 ? appTheme.tileColor : appTheme.particleColor);
        _fillPaint.color = barColor.withValues(alpha: 0.22 + bandE * 0.45);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, y - 3, barLen, 6),
            const Radius.circular(3),
          ),
          _fillPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(size.width - barLen, y - 3, barLen, 6),
            const Radius.circular(3),
          ),
          _fillPaint,
        );
      }

      // High-frequency sparkle shimmer across target line on crisp hi-hats
      if (high > 0.55) {
        _linePaint
          ..color = Colors.white.withValues(alpha: (high - 0.5) * 0.65)
          ..strokeWidth = 1.6;
        canvas.drawLine(
          Offset(0, targetLineY - 2),
          Offset(size.width, targetLineY - 2),
          _linePaint,
        );
      }
    }

    // 3. Fever / Overdrive / DJ Build-Up & Drop Energy Rails!
    if (buildup > 0.08) {
      // Anticipation riser sweeping UP both side rails before a DJ drop hits!
      final riseH = size.height * (0.18 + buildup * 0.82);
      final alpha = 0.14 + buildup * 0.34;
      final riserColor = const Color(0xFFFFD166).withValues(alpha: alpha);
      final leftRiser = Rect.fromLTWH(0, size.height - riseH, 10 + buildup * 10, riseH);
      final rightRiser = Rect.fromLTWH(
        size.width - (10 + buildup * 10),
        size.height - riseH,
        10 + buildup * 10,
        riseH,
      );
      _bgPaint.shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [riserColor, Colors.transparent],
      ).createShader(leftRiser);
      canvas.drawRect(leftRiser, _bgPaint);
      canvas.drawRect(rightRiser, _bgPaint);
      _bgPaint.shader = null;
    }

    if (flash > 0.02) {
      // Crisp full-width energy flash the exact moment a DJ drop lands!
      _fillPaint.color = const Color(0xFFFFD166).withValues(alpha: flash * 0.16);
      canvas.drawRect(Offset.zero & size, _fillPaint);
    }

    if (fever || overdrive || dropInt > 0.3) {
      final auraColor = overdrive
          ? const Color(0xFFFF2E97)
          : const Color(0xFFFFD166);
      final alpha = (overdrive ? 0.20 : 0.14) + pulse * 0.15 + dropInt * 0.08;
      final left = Rect.fromLTWH(0, 0, size.width * 0.18, size.height);
      _bgPaint.shader = LinearGradient(
        colors: [auraColor.withValues(alpha: alpha), Colors.transparent],
      ).createShader(left);
      canvas.drawRect(left, _bgPaint);
      final right = Rect.fromLTWH(size.width * 0.82, 0, size.width * 0.18, size.height);
      _bgPaint.shader = LinearGradient(
        begin: Alignment.centerRight,
        end: Alignment.centerLeft,
        colors: [auraColor.withValues(alpha: alpha), Colors.transparent],
      ).createShader(right);
      canvas.drawRect(right, _bgPaint);
      _bgPaint.shader = null;
    }

    // 4. Studio Clean alternating lanes + dividers
    if (quirk == ThemeQuirk.studioClean) {
      for (int i = 0; i < 4; i++) {
        if (i.isEven) {
          _fillPaint.color = Colors.black.withValues(alpha: 0.03);
          canvas.drawRect(
            Rect.fromLTWH(i * laneWidth, 0, laneWidth, size.height),
            _fillPaint,
          );
        }
      }
    }

    _linePaint
      ..color = appTheme.border.withValues(alpha: 0.35)
      ..strokeWidth = 1.2;
    for (int i = 1; i < 4; i++) {
      final x = i * laneWidth;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), _linePaint);
    }

    // 5. Scrolling Beat & Bar Measure Guide Lines synced to tracked beats!
    final lead = leadTimeMs();
    final curTime = songTimeMs();
    for (final line in gridLines) {
      final dt = line.timeMs - curTime;
      if (dt < -lead * 0.3 || dt > lead * 1.15) continue;
      final yFrac = (1.0 - (dt / lead)) * targetLineFactor;
      final yPx = yFrac * size.height;
      if (yPx < 0 || yPx > size.height) continue;
      _linePaint
        ..color = line.isDownbeat
            ? appTheme.textPrimary.withValues(alpha: 0.24)
            : appTheme.border.withValues(alpha: 0.20)
        ..strokeWidth = line.isDownbeat ? 1.8 : 0.9;
      canvas.drawLine(Offset(0, yPx), Offset(size.width, yPx), _linePaint);
    }

    // 6. Instant touch lane flash
    for (int i = 0; i < 4; i++) {
      final flash = laneFlash[i];
      if (flash > 0.01) {
        final rect = Rect.fromLTWH(i * laneWidth, 0, laneWidth, size.height);
        _bgPaint.shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            appTheme.particleColor.withValues(alpha: flash * 0.30),
            appTheme.particleColor.withValues(alpha: 0.0),
          ],
        ).createShader(rect);
        canvas.drawRect(rect, _bgPaint);
        _bgPaint.shader = null;
      }
    }

    // 7. Beat-reactive Judgment Line
    if (quirk != ThemeQuirk.studioClean) {
      _linePaint
        ..color = (fever ? const Color(0xFFFFD166) : appTheme.playBg)
            .withValues(alpha: 0.22 + pulse * 0.38)
        ..strokeWidth = 10 + pulse * 9;
      canvas.drawLine(
        Offset(0, targetLineY),
        Offset(size.width, targetLineY),
        _linePaint,
      );
    }
    _linePaint
      ..color = (fever ? const Color(0xFFFFD166) : appTheme.playBg)
          .withValues(alpha: 0.85 + pulse * 0.15)
      ..strokeWidth = 2.8 + pulse * 1.4;
    canvas.drawLine(
      Offset(0, targetLineY),
      Offset(size.width, targetLineY),
      _linePaint,
    );

    if (failedLane >= 0) {
      _fillPaint.color = const Color(0xFFEF4444).withValues(alpha: 0.35);
      canvas.drawRect(
        Rect.fromLTWH(failedLane * laneWidth, 0, laneWidth, size.height),
        _fillPaint,
      );
    }

    // 8. Instrument-styled Tiles
    final cornerRadius =
        quirk == ThemeQuirk.pixelArcade ? Radius.zero : const Radius.circular(10);

    for (final tile in tiles) {
      if (tile.isHit && !tile.isHolding) continue;

      final tileBottomPx = tile.y * size.height;
      final tileTopPx = tile.isLong
          ? tile.tailY * size.height
          : (tile.y - tapTileHeightFactor) * size.height;

      if (tileBottomPx < -40 || tileTopPx > size.height + 40) continue;

      // Bass-reactive DJ energy pump: strong & kick tiles subtly swell on bass hits!
      final pumpPx = (tile.instrument == InstrumentType.kick || tile.isAccent)
          ? (low * 2.2 + (isDrop ? 1.4 : 0.0)) * tile.strength
          : (mid * 0.9 * tile.strength);
      final tileX = tile.lane * laneWidth + 3.0 - pumpPx * 0.5;
      final tileW = laneWidth - 6.0 + pumpPx;
      final tileH = max(14.0, tileBottomPx - tileTopPx) + pumpPx * 0.6;
      final rect = Rect.fromLTWH(tileX, tileTopPx - pumpPx * 0.3, tileW, tileH);
      final rrect = RRect.fromRectAndRadius(rect, cornerRadius);

      if (tile.isLong) {
        _fillPaint.color = appTheme.tileTailColor.withValues(alpha: 0.80);
        canvas.drawRRect(rrect, _fillPaint);

        if (tile.isHolding) {
          final progressH = tileH * tile.holdProgress;
          final filledRect = Rect.fromLTWH(
            tileX,
            tileBottomPx - progressH,
            tileW,
            progressH,
          );
          _fillPaint.color = appTheme.tileHitColor.withValues(alpha: 0.92);
          canvas.drawRRect(
            RRect.fromRectAndRadius(filledRect, cornerRadius),
            _fillPaint,
          );
          final contactY = tileBottomPx - progressH;
          _linePaint
            ..color = Colors.white
            ..strokeWidth = 3.2;
          canvas.drawLine(
            Offset(tileX + 2, contactY),
            Offset(tileX + tileW - 2, contactY),
            _linePaint,
          );
        }

        _borderPaint
          ..color = tile.isHolding ? appTheme.tileHitColor : appTheme.tileBorder
          ..strokeWidth = 2.0;
        canvas.drawRRect(rrect, _borderPaint);

        final cx = tileX + tileW / 2;
        final radius = min(15.0, (tileW - 14) / 2);
        final headCenter = Offset(cx, tileBottomPx - radius - 8);
        final lineTop = tileTopPx + 10;
        final lineBottom = headCenter.dy - radius;
        if (lineBottom > lineTop) {
          _linePaint
            ..color = Colors.white.withValues(alpha: tile.isHolding ? 0.95 : 0.78)
            ..strokeWidth = 3.5;
          canvas.drawLine(Offset(cx, lineTop), Offset(cx, lineBottom), _linePaint);
          _fillPaint.color = Colors.white.withValues(alpha: 0.92);
          canvas.drawCircle(Offset(cx, lineTop), 4.0, _fillPaint);
        }
        _fillPaint.color = tile.isHolding ? appTheme.tileHitColor : Colors.white;
        canvas.drawCircle(headCenter, radius, _fillPaint);
        _fillPaint.color = tile.isHolding ? Colors.white : appTheme.tileColor;
        canvas.drawCircle(headCenter, radius * 0.45, _fillPaint);
        // High-contrast top release cap improves hold-note readability at fast speeds.
        _linePaint
          ..color = appTheme.tileBorder.withValues(alpha: tile.isHolding ? 0.95 : 0.72)
          ..strokeWidth = 3.0;
        canvas.drawLine(
          Offset(tileX + 6, tileTopPx + 3),
          Offset(tileX + tileW - 6, tileTopPx + 3),
          _linePaint,
        );
      } else {
        // Instrument-driven glow & colors
        Color topColor = appTheme.tileColor;
        Color botColor = appTheme.tileSecondaryColor;
        if (tile.instrument == InstrumentType.kick) {
          topColor = appTheme.playBg;
          botColor = appTheme.tileColor;
        } else if (tile.instrument == InstrumentType.bass) {
          topColor = appTheme.settingsBg;
          botColor = appTheme.tileSecondaryColor;
        } else if (tile.instrument == InstrumentType.snare) {
          topColor = appTheme.tileHitColor;
          botColor = appTheme.tileSecondaryColor;
        } else if (tile.instrument == InstrumentType.hihat) {
          topColor = appTheme.particleColor;
          botColor = appTheme.tileColor;
        }

        // Reverb energy halo expands when the song hits a chorus/drop or strong beat!
        if (tile.isAccent || isDrop || quirk == ThemeQuirk.neonScanlines) {
          final haloPad = (tile.isAccent ? 4.5 : 2.5) + (isDrop ? mid * 4.0 : 0.0);
          final haloAlpha = (tile.isAccent ? 0.30 : 0.16) + (isDrop ? 0.14 : 0.0);
          _fillPaint.color = topColor.withValues(alpha: haloAlpha.clamp(0.0, 0.55));
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect.inflate(haloPad), cornerRadius),
            _fillPaint,
          );
        } else if (quirk == ThemeQuirk.studioClean) {
          _fillPaint.color = Colors.black.withValues(alpha: 0.14);
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect.shift(const Offset(0, 4)), cornerRadius),
            _fillPaint,
          );
        }

        _bgPaint.shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [topColor, botColor],
        ).createShader(rect);
        canvas.drawRRect(rrect, _bgPaint);
        _bgPaint.shader = null;

        // Crisp subtle instrument glyphs inside tiles so players read the groove!
        final cx = tileX + tileW / 2;
        final cy = tileTopPx + tileH / 2;
        if (tile.instrument == InstrumentType.kick) {
          _linePaint
            ..color = Colors.white.withValues(alpha: 0.65)
            ..strokeWidth = 3.0;
          canvas.drawLine(
            Offset(tileX + 10, tileBottomPx - 10),
            Offset(tileX + tileW - 10, tileBottomPx - 10),
            _linePaint,
          );
        } else if (tile.instrument == InstrumentType.snare) {
          _fillPaint.color = Colors.white.withValues(alpha: 0.50);
          final d = Path()
            ..moveTo(cx, cy - 7)
            ..lineTo(cx + 7, cy)
            ..lineTo(cx, cy + 7)
            ..lineTo(cx - 7, cy)
            ..close();
          canvas.drawPath(d, _fillPaint);
        } else if (tile.instrument == InstrumentType.hihat) {
          _fillPaint.color = Colors.white.withValues(alpha: 0.60);
          canvas.drawCircle(Offset(cx, cy), 4.0, _fillPaint);
        }

        _borderPaint
          ..color = tile.isAccent
              ? Colors.white.withValues(alpha: 0.92)
              : appTheme.tileBorder.withValues(alpha: 0.78)
          ..strokeWidth = tile.isAccent ? 2.4 : 1.6;
        canvas.drawRRect(rrect, _borderPaint);
      }
    }

    // 9. Particles & shockwave rings
    for (final pt in particles) {
      final alpha = (pt.life / pt.maxLife).clamp(0.0, 1.0);
      if (pt.isRing) {
        _borderPaint
          ..color = pt.color.withValues(alpha: alpha * 0.85)
          ..strokeWidth = 3.0 * alpha + 1.0;
        canvas.drawCircle(Offset(pt.x, pt.y), pt.size, _borderPaint);
      } else if (pt.isSquare) {
        _fillPaint.color = pt.color.withValues(alpha: alpha);
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(pt.x, pt.y),
            width: pt.size * 1.4,
            height: pt.size * 1.4,
          ),
          _fillPaint,
        );
      } else {
        _fillPaint.color = pt.color.withValues(alpha: alpha);
        canvas.save();
        canvas.translate(pt.x, pt.y);
        canvas.rotate(pt.rotation);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: pt.size * 1.6,
            height: pt.size * 0.9,
          ),
          _fillPaint,
        );
        canvas.restore();
      }
    }

    // 10. Hit feedback + signed ms timing offset
    final nowUs = monotonicUs();
    for (final fb in feedbacks) {
      final progress = ((nowUs - fb.timestampUs) / 560000.0).clamp(0.0, 1.0);
      final alpha = (1.0 - progress).clamp(0.0, 1.0);
      final floatOffset = progress * 42.0;

      Color color;
      switch (fb.quality) {
        case HitQuality.perfect:
          color = const Color(0xFFFFD166);
          break;
        case HitQuality.great:
          color = appTheme.playBg;
          break;
        case HitQuality.good:
          color = appTheme.particleColor;
          break;
        case HitQuality.miss:
          color = const Color(0xFFEF4444);
          break;
      }

      final tp = TextPainter(
        text: TextSpan(
          text: qualityLabels[fb.quality] ?? '',
          style: TextStyle(
            color: color.withValues(alpha: alpha),
            fontSize: 19,
            fontWeight: FontWeight.w900,
            fontFamily: 'Fredoka',
            letterSpacing: 1.0,
            shadows: [
              Shadow(
                color: Colors.black.withValues(alpha: alpha * 0.5),
                blurRadius: 6,
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(fb.x - tp.width / 2, fb.y - floatOffset - tp.height / 2),
      );

      if (fb.timingHint != null) {
        final msPart = fb.offsetMs != null
            ? ' ${fb.offsetMs! >= 0 ? '+' : ''}${fb.offsetMs}ms'
            : '';
        final hintTp = TextPainter(
          text: TextSpan(
            text: '${fb.timingHint}$msPart',
            style: TextStyle(
              color: appTheme.textPrimary.withValues(alpha: alpha * 0.90),
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              shadows: [
                Shadow(
                  color: appTheme.background.withValues(alpha: alpha * 0.65),
                  blurRadius: 4,
                ),
              ],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        hintTp.paint(
          canvas,
          Offset(fb.x - hintTp.width / 2, fb.y - floatOffset + tp.height * 0.52),
        );
      }
    }

    canvas.restore();
  }

  void _paintThemeBackground(
    Canvas canvas,
    Size size,
    double targetLineY,
    double t,
    double pulse,
    ThemeQuirk quirk,
  ) {
    switch (quirk) {
      case ThemeQuirk.neonScanlines:
      case ThemeQuirk.pixelArcade:
        _linePaint
          ..color = appTheme.border.withValues(
            alpha: quirk == ThemeQuirk.pixelArcade ? 0.14 : 0.10,
          )
          ..strokeWidth = 1.0;
        for (double y = 0; y < size.height; y += 10.0) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), _linePaint);
        }
        break;
      case ThemeQuirk.synthGrid:
        _linePaint
          ..color = appTheme.borderStrong.withValues(alpha: 0.16 + pulse * 0.12)
          ..strokeWidth = 1.1;
        final scroll = (t * 140) % 60;
        for (double y = scroll; y < size.height; y += 60) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), _linePaint);
        }
        final glowRect = Rect.fromCenter(
          center: Offset(size.width / 2, targetLineY),
          width: size.width,
          height: 160 + pulse * 60,
        );
        _bgPaint.shader = RadialGradient(
          colors: [
            appTheme.playBg.withValues(alpha: 0.18 + pulse * 0.12),
            Colors.transparent,
          ],
        ).createShader(glowRect);
        canvas.drawRect(glowRect, _bgPaint);
        _bgPaint.shader = null;
        break;
      case ThemeQuirk.auroraFlow:
        for (int i = 0; i < 3; i++) {
          final path = Path();
          final yBase = size.height * (0.22 + i * 0.24);
          path.moveTo(0, yBase);
          for (double x = 0; x <= size.width; x += 28) {
            final wave = sin(x * 0.012 + t * (0.8 + i * 0.25) + i * 2.0) * 38;
            path.lineTo(x, yBase + wave);
          }
          _borderPaint
            ..color = (i.isEven ? appTheme.tileColor : appTheme.playBg)
                .withValues(alpha: 0.10 + pulse * 0.06)
            ..strokeWidth = 42;
          canvas.drawPath(path, _borderPaint);
        }
        break;
      case ThemeQuirk.magmaEmbers:
        final sideAlpha = 0.10 + pulse * 0.18;
        final leftRect = Rect.fromLTWH(0, 0, size.width * 0.18, size.height);
        _bgPaint.shader = LinearGradient(
          colors: [appTheme.playBg.withValues(alpha: sideAlpha), Colors.transparent],
        ).createShader(leftRect);
        canvas.drawRect(leftRect, _bgPaint);
        final rightRect =
            Rect.fromLTWH(size.width * 0.82, 0, size.width * 0.18, size.height);
        _bgPaint.shader = LinearGradient(
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
          colors: [appTheme.playBg.withValues(alpha: sideAlpha), Colors.transparent],
        ).createShader(rightRect);
        canvas.drawRect(rightRect, _bgPaint);
        _bgPaint.shader = null;
        for (final p in ambient) {
          _fillPaint.color =
              appTheme.particleColor.withValues(alpha: 0.30 + pulse * 0.2);
          canvas.drawCircle(
            Offset(p.x * size.width, p.y * size.height),
            p.size * 0.55,
            _fillPaint,
          );
        }
        break;
      case ThemeQuirk.sakuraPetals:
        for (final p in ambient) {
          _fillPaint.color = appTheme.particleColor.withValues(alpha: 0.22);
          canvas.save();
          canvas.translate(p.x * size.width, p.y * size.height);
          canvas.rotate(t * 0.9 + p.phase);
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset.zero,
              width: p.size * 1.4,
              height: p.size * 0.75,
            ),
            _fillPaint,
          );
          canvas.restore();
        }
        break;
      case ThemeQuirk.amoledRipples:
      case ThemeQuirk.studioClean:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _GameTilesPainter oldDelegate) => false;
}
