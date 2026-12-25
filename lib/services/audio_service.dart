import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

import 'storage_service.dart';

/// Unified audio engine:
/// - On Android with local/downloaded/extracted-asset files: uses our native
///   `NativeRhythmAudio` (`MediaCodec` + low-latency `AudioTrack`, `USAGE_GAME`)
///   for **sub-2ms hardware playback-head synchronization**.
/// - Everywhere else (remote fallback / Linux / tests): seamlessly uses `audioplayers`.
class AudioService {
  static final AudioService instance = AudioService._internal();

  AudioService._internal();

  static const MethodChannel _nativeChannel =
      MethodChannel('com.sidhant.echotiles/rhythm_audio');

  final AudioPlayer _musicPlayer = AudioPlayer();
  final StreamController<void> _completeController =
      StreamController<void>.broadcast();
  final StreamController<void> _focusLostController =
      StreamController<void>.broadcast();

  Duration? _currentDuration;
  String? _preparedPath;
  String? _preparedMimeType;
  PlayerState _playerState = PlayerState.stopped;
  bool _usingNative = false;
  bool _nativeInitialized = false;

  Duration? get currentDuration => _currentDuration;
  PlayerState get currentState => _playerState;
  bool get isUsingNativeClock => _usingNative;
  Stream<Duration> get onDurationChanged => _musicPlayer.onDurationChanged;
  Stream<Duration> get onPositionChanged => _musicPlayer.onPositionChanged;
  Stream<void> get onPlayerComplete => _completeController.stream;
  Stream<void> get onAudioFocusLost => _focusLostController.stream;
  Stream<PlayerState> get onPlayerStateChanged =>
      _musicPlayer.onPlayerStateChanged;
  Stream<String> get onLog => _musicPlayer.onLog;

  Future<void> init() async {
    await _musicPlayer.setPlayerMode(PlayerMode.mediaPlayer);
    await _musicPlayer.setReleaseMode(ReleaseMode.stop);
    await _musicPlayer.setVolume(1.0);
    await _musicPlayer.setPlaybackRate(1.0);
    _musicPlayer.onDurationChanged.listen((d) {
      _currentDuration = d;
    });
    _musicPlayer.onPlayerStateChanged.listen((state) {
      if (!_usingNative) {
        _playerState = state;
      }
    });
    _musicPlayer.onPlayerComplete.listen((_) {
      if (!_usingNative) {
        _completeController.add(null);
      }
    });

    if (Platform.isAndroid && !_nativeInitialized) {
      _nativeInitialized = true;
      _nativeChannel.setMethodCallHandler((call) async {
        if (call.method == 'onComplete' && _usingNative) {
          _playerState = PlayerState.completed;
          _completeController.add(null);
        } else if (call.method == 'onAudioFocusLost' && _usingNative) {
          _playerState = PlayerState.paused;
          _focusLostController.add(null);
        }
      });
    }
  }

  bool _canUseNativeFor(String audioPath) {
    if (!Platform.isAndroid) return false;
    if (audioPath.isEmpty) return false;
    if (audioPath.startsWith('http://') ||
        audioPath.startsWith('https://') ||
        audioPath.startsWith('assets/')) {
      return false;
    }
    return true;
  }

  Source _sourceFor(String audioPath, {String? mimeType}) {
    if (audioPath.startsWith('assets/')) {
      return AssetSource(audioPath.substring(7));
    } else if (audioPath.startsWith('content://') ||
        audioPath.startsWith('http://') ||
        audioPath.startsWith('https://')) {
      return UrlSource(audioPath, mimeType: mimeType);
    } else {
      return DeviceFileSource(audioPath);
    }
  }

  /// Queries the hardware DAC playback head position (in milliseconds).
  /// Returns sub-2ms accurate position when `isUsingNativeClock == true`.
  Future<double?> getPrecisePositionMs() async {
    if (_usingNative) {
      try {
        final pos = await _nativeChannel.invokeMethod<double>('getPositionMs');
        return pos;
      } catch (_) {
        return null;
      }
    }
    try {
      final d = await _musicPlayer.getCurrentPosition();
      return d?.inMilliseconds.toDouble();
    } catch (_) {
      return null;
    }
  }

  Future<Duration?> getDuration() async {
    if (_usingNative) {
      try {
        final ms = await _nativeChannel.invokeMethod<int>('getDurationMs');
        if (ms != null && ms > 0) {
          _currentDuration = Duration(milliseconds: ms);
        }
      } catch (_) {}
      return _currentDuration;
    }
    try {
      final d = await _musicPlayer.getDuration();
      if (d != null && d.inMilliseconds > 0) {
        _currentDuration = d;
      }
    } catch (_) {}
    return _currentDuration;
  }

  Future<Duration?> getCurrentPosition() async {
    if (_usingNative) {
      final ms = await getPrecisePositionMs();
      return ms != null ? Duration(milliseconds: ms.round()) : null;
    }
    try {
      return await _musicPlayer.getCurrentPosition();
    } catch (_) {
      return null;
    }
  }

  static Future<Duration?> getAudioDuration(
    String audioPath, {
    String? mimeType,
  }) async {
    final player = AudioPlayer();
    try {
      if (audioPath.startsWith('assets/')) {
        await player.setSource(AssetSource(audioPath.substring(7)));
      } else if (audioPath.startsWith('content://') ||
          audioPath.startsWith('http://') ||
          audioPath.startsWith('https://')) {
        await player.setSource(UrlSource(audioPath, mimeType: mimeType));
      } else {
        await player.setSource(DeviceFileSource(audioPath));
      }
      final duration = await player.getDuration();
      await player.dispose();
      return duration;
    } catch (_) {
      await player.dispose();
      return null;
    }
  }

  Future<bool> prepareSong(String audioPath, {String? mimeType}) async {
    await stopSong(clearPrepared: true);

    if (_canUseNativeFor(audioPath)) {
      try {
        final res = await _nativeChannel.invokeMapMethod<String, dynamic>(
          'prepare',
          {'path': audioPath},
        );
        if (res != null && res['ok'] == true) {
          _usingNative = true;
          _preparedPath = audioPath;
          _preparedMimeType = mimeType;
          _playerState = PlayerState.stopped;
          final ms = (res['durationMs'] as num?)?.toInt() ?? 0;
          if (ms > 0) {
            _currentDuration = Duration(milliseconds: ms);
          }
          return true;
        }
      } catch (_) {
        // Fall back smoothly to audioplayers.
      }
    }

    _usingNative = false;
    try {
      await _musicPlayer.setVolume(1.0);
      await _musicPlayer.setPlaybackRate(1.0);
      await _musicPlayer.setSource(_sourceFor(audioPath, mimeType: mimeType));
      _preparedPath = audioPath;
      _preparedMimeType = mimeType;
      final d = await _musicPlayer.getDuration();
      if (d != null && d.inMilliseconds > 0) {
        _currentDuration = d;
      }
      return true;
    } catch (_) {
      _preparedPath = null;
      _preparedMimeType = null;
      return false;
    }
  }

  Future<bool> playPreparedSong() async {
    if (!StorageService.getSoundEnabled()) return true;
    final path = _preparedPath;
    if (path == null) return false;

    if (_usingNative) {
      try {
        await _nativeChannel.invokeMethod('play');
        _playerState = PlayerState.playing;
        return true;
      } catch (_) {
        return false;
      }
    }

    try {
      await _musicPlayer.setVolume(1.0);
      await _musicPlayer.setPlaybackRate(1.0);
      await _musicPlayer.seek(Duration.zero);
      await _musicPlayer.resume();
      return true;
    } catch (_) {
      return playSong(path, mimeType: _preparedMimeType);
    }
  }

  Future<bool> playSong(String audioPath, {String? mimeType}) async {
    if (!StorageService.getSoundEnabled()) return true;
    final ok = await prepareSong(audioPath, mimeType: mimeType);
    if (!ok) return false;
    return playPreparedSong();
  }

  Future<void> pauseSong() async {
    if (_usingNative) {
      try {
        await _nativeChannel.invokeMethod('pause');
        _playerState = PlayerState.paused;
      } catch (_) {}
      return;
    }
    try {
      await _musicPlayer.pause();
    } catch (_) {}
  }

  Future<void> resumeSong() async {
    if (!StorageService.getSoundEnabled()) return;
    if (_usingNative) {
      try {
        await _nativeChannel.invokeMethod('resume');
        _playerState = PlayerState.playing;
      } catch (_) {}
      return;
    }
    try {
      await _musicPlayer.resume();
    } catch (_) {}
  }

  Future<void> stopSong({bool clearPrepared = false}) async {
    if (_usingNative) {
      try {
        await _nativeChannel.invokeMethod('stop');
      } catch (_) {}
      _playerState = PlayerState.stopped;
    } else {
      try {
        await _musicPlayer.stop();
      } catch (_) {}
    }
    if (clearPrepared) {
      _preparedPath = null;
      _preparedMimeType = null;
      _currentDuration = null;
      _usingNative = false;
    }
  }

  /// Plays a zero-priming-delay uncompressed PCM woodblock click on Android
  /// (`AudioTrack.MODE_STATIC`) for accurate audio/Bluetooth sync calibration.
  Future<void> playCalibrationClick() async {
    if (!Platform.isAndroid) return;
    try {
      await _nativeChannel.invokeMethod('playCalibrationClick');
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stopSong(clearPrepared: true);
    await _completeController.close();
    await _focusLostController.close();
    await _musicPlayer.dispose();
  }
}
