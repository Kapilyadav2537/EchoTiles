import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/app_theme.dart';
import '../services/audio_service.dart';
import '../services/haptics.dart';
import '../services/storage_service.dart';
import '../services/usage_log_service.dart';

/// Computes a robust **median** audio/touch offset from signed tap errors
/// (in ms), discarding the first [warmupTaps] count-in taps when enough
/// samples are collected, rounded to the nearest `5 ms`, clamped to `-300..+300 ms`.
int computeCalibratedOffsetMs(
  List<int> signedSamplesMs, {
  int warmupTaps = 0,
}) {
  if (signedSamplesMs.isEmpty) return 0;
  final usable = (warmupTaps > 0 && signedSamplesMs.length > warmupTaps)
      ? signedSamplesMs.sublist(warmupTaps)
      : signedSamplesMs;
  final sorted = List<int>.from(usable)..sort();
  final mid = sorted.length ~/ 2;
  final median = sorted.length.isOdd
      ? sorted[mid].toDouble()
      : (sorted[mid - 1] + sorted[mid]) / 2.0;
  return ((median / 5.0).round() * 5).clamp(-300, 300);
}

/// Interactive Tap-to-Sync visual + haptic calibrator (120 BPM metronome).
/// Helps players dial in speaker, wired, or Bluetooth A2DP latency without guessing.
class CalibrationScreen extends StatefulWidget {
  final AppThemeData appTheme;

  const CalibrationScreen({
    super.key,
    required this.appTheme,
  });

  @override
  State<CalibrationScreen> createState() => _CalibrationScreenState();
}

class _CalibrationScreenState extends State<CalibrationScreen>
    with SingleTickerProviderStateMixin {
  static const int _warmupTaps = 2;
  static const int _targetTaps = 12; // 2 count-in + 10 measured median taps!
  static const double _beatMs = 500.0; // 120 BPM

  late Ticker _ticker;
  final Stopwatch _clock = Stopwatch();
  int _lastBeatIdx = -1;
  double _beatPulse = 0.0;
  double _tapFlash = 0.0;

  final List<int> _samplesMs = [];
  int? _lastTapMs;
  bool _done = false;
  int _computedOffset = 0;

  @override
  void initState() {
    super.initState();
    _clock.start();
    _ticker = createTicker(_onTick)..start();
  }

  void _onTick(Duration _) {
    final elapsedMs = _clock.elapsedMilliseconds.toDouble();
    final beatIdx = (elapsedMs / _beatMs).floor();
    if (beatIdx != _lastBeatIdx) {
      _lastBeatIdx = beatIdx;
      _beatPulse = 1.0;
      if (!_done) {
        AudioService.instance.playCalibrationClick();
        Haptics.light();
      }
    }
    setState(() {
      _beatPulse = max(0.0, _beatPulse - 0.08);
      _tapFlash = max(0.0, _tapFlash - 0.12);
    });
  }

  void _onTapPad() {
    if (_done) return;
    final elapsedMs = _clock.elapsedMilliseconds.toDouble();
    final nearestBeat = (elapsedMs / _beatMs).round() * _beatMs;
    final signedErr = (elapsedMs - nearestBeat).round();
    if (signedErr.abs() > 260) return;

    Haptics.medium();
    _tapFlash = 1.0;
    _lastTapMs = signedErr;
    _samplesMs.add(signedErr);

    if (_samplesMs.length >= _targetTaps) {
      _done = true;
      _computedOffset = computeCalibratedOffsetMs(
        _samplesMs,
        warmupTaps: _warmupTaps,
      );
    }
    setState(() {});
  }

  void _reset() {
    Haptics.select();
    setState(() {
      _samplesMs.clear();
      _lastTapMs = null;
      _done = false;
      _computedOffset = 0;
    });
  }

  Future<void> _save() async {
    Haptics.select();
    await StorageService.setAudioOffsetMs(_computedOffset);
    UsageLogService.instance.logCalibration(
      offsetMs: _computedOffset,
      tapsCount: _samplesMs.length,
    );
    if (!mounted) return;
    Navigator.of(context).pop(_computedOffset);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.appTheme;
    final l10n = AppLocalizations.of(context);
    final phase = ((_clock.elapsedMilliseconds % _beatMs.round()) / _beatMs);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: theme.textPrimary,
            size: 22,
          ),
          onPressed: () {
            Haptics.select();
            Navigator.of(context).pop();
          },
        ),
        title: Text(
          l10n.calibrationTitle,
          style: TextStyle(
            fontFamily: 'Fredoka',
            fontWeight: FontWeight.w900,
            letterSpacing: 1.4,
            color: theme.textPrimary,
          ),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.calibrationHint,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: theme.textSecondary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.bluetooth_audio_rounded,
                      size: 18,
                      color: Color(0xFFF59E0B),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.bluetoothWarning,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: theme.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              // Animated target ring converging every 500ms (120 BPM)
              Center(
                child: SizedBox(
                  width: 190,
                  height: 190,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 180 - phase * 116,
                        height: 180 - phase * 116,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.playBg.withValues(alpha: 0.25 + phase * 0.6),
                            width: 3,
                          ),
                        ),
                      ),
                      Container(
                        width: 64 + _beatPulse * 20,
                        height: 64 + _beatPulse * 20,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _tapFlash > 0.1
                              ? const Color(0xFF22C55E).withValues(alpha: 0.35)
                              : theme.playBg.withValues(alpha: 0.18 + _beatPulse * 0.35),
                          border: Border.all(
                            color: _tapFlash > 0.1
                                ? const Color(0xFF22C55E)
                                : theme.playBg,
                            width: 3,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            _done
                                ? '${_computedOffset >= 0 ? '+' : ''}${_computedOffset}ms'
                                : (_lastTapMs != null
                                    ? '${_lastTapMs! >= 0 ? '+' : ''}${_lastTapMs}ms'
                                    : '120'),
                            style: TextStyle(
                              fontFamily: 'Fredoka',
                              fontSize: _done ? 17 : 15,
                              fontWeight: FontWeight.w900,
                              color: theme.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                _done
                    ? l10n.calibrationSaved(
                        '${_computedOffset >= 0 ? '+' : ''}$_computedOffset',
                      )
                    : l10n.calibrationProgress(_samplesMs.length, _targetTaps),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _done ? const Color(0xFF22C55E) : theme.textMuted,
                ),
              ),
              const Spacer(),
              if (!_done)
                GestureDetector(
                  onTapDown: (_) => _onTapPad(),
                  child: Container(
                    height: 108,
                    decoration: BoxDecoration(
                      color: theme.playBg.withValues(alpha: 0.16 + _tapFlash * 0.2),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: theme.playBg, width: 2),
                    ),
                    child: Center(
                      child: Text(
                        l10n.calibrationTapPad,
                        style: TextStyle(
                          fontFamily: 'Fredoka',
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.4,
                          color: theme.playBg,
                        ),
                      ),
                    ),
                  ),
                )
              else ...[
                ElevatedButton(
                  onPressed: _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.playBg,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    l10n.calibrationSaveOffset,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: _reset,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    side: BorderSide(color: theme.border, width: 1.6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    l10n.calibrationRetry,
                    style: TextStyle(
                      color: theme.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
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
}
