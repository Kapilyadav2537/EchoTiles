enum GameStatus { ready, playing, paused, countdown, gameOver, victory }

enum HitQuality { perfect, great, good, miss }

enum InstrumentType {
  kick,
  snare,
  melody,
  hihat,
  bass;

  static InstrumentType fromBand(int band) {
    switch (band) {
      case 0:
        return InstrumentType.kick;
      case 1:
        return InstrumentType.snare;
      case 3:
        return InstrumentType.hihat;
      case 4:
        return InstrumentType.bass;
      default:
        return InstrumentType.melody;
    }
  }
}

class BeatGridLine {
  final int timeMs;
  final bool isDownbeat;

  const BeatGridLine({
    required this.timeMs,
    required this.isDownbeat,
  });
}

/// All-unlocked difficulty modes for every song.
/// Each mode tracks its OWN high score, stars, best accuracy, and best combo,
/// and layers in richer musical quirks (kick/snare/bass/melody/hi-hat + drops).
enum SongDifficulty {
  easy,
  normal,
  hard,
  insane;

  String get id => name;

  String get label {
    switch (this) {
      case SongDifficulty.easy:
        return 'EASY';
      case SongDifficulty.normal:
        return 'NORMAL';
      case SongDifficulty.hard:
        return 'HARD';
      case SongDifficulty.insane:
        return 'INSANE';
    }
  }

  /// Short human description of the DJ / musical layers active in this mode.
  String get layerDescription {
    switch (this) {
      case SongDifficulty.easy:
        return 'Kick beats & lead melody groove';
      case SongDifficulty.normal:
        return '+ Snares, basslines & vocal holds';
      case SongDifficulty.hard:
        return '+ Hi-hats, pitch runs & drop chords';
      case SongDifficulty.insane:
        return 'Full DJ overdrive, bursts & polyphony';
    }
  }

  /// Natural minimum spacing between note groups.
  int get minGapMs {
    switch (this) {
      case SongDifficulty.easy:
        return 410;
      case SongDifficulty.normal:
        return 280;
      case SongDifficulty.hard:
        return 185;
      case SongDifficulty.insane:
        return 115;
    }
  }

  /// Base travel time from top to judgment line (further scaled by speedLevel).
  double get baseLeadTimeMs {
    switch (this) {
      case SongDifficulty.easy:
        return 1520;
      case SongDifficulty.normal:
        return 1260;
      case SongDifficulty.hard:
        return 1040;
      case SongDifficulty.insane:
        return 860;
    }
  }

  double get doubleChance {
    switch (this) {
      case SongDifficulty.easy:
        return 0.0; // Pure single-tap groove
      case SongDifficulty.normal:
        return 0.14; // Downbeat anchors only
      case SongDifficulty.hard:
        return 0.36; // Kick+Snare & drop chords
      case SongDifficulty.insane:
        return 0.56; // Full DJ chord drops
    }
  }

  double get holdChance {
    switch (this) {
      case SongDifficulty.easy:
        return 0.0; // Crisp rhythmic taps
      case SongDifficulty.normal:
        return 0.24; // Vocal/melody sustains
      case SongDifficulty.hard:
        return 0.20;
      case SongDifficulty.insane:
        return 0.18;
    }
  }

  bool get allowHoldPolyphony => this == SongDifficulty.insane;

  double get scoreMultiplier {
    switch (this) {
      case SongDifficulty.easy:
        return 1.0;
      case SongDifficulty.normal:
        return 1.35;
      case SongDifficulty.hard:
        return 1.75;
      case SongDifficulty.insane:
        return 2.3;
    }
  }

  int get perfectWindowMs {
    switch (this) {
      case SongDifficulty.easy:
        return 65;
      case SongDifficulty.normal:
        return 52;
      case SongDifficulty.hard:
        return 42;
      case SongDifficulty.insane:
        return 34;
    }
  }

  int get greatWindowMs {
    switch (this) {
      case SongDifficulty.easy:
        return 125;
      case SongDifficulty.normal:
        return 102;
      case SongDifficulty.hard:
        return 82;
      case SongDifficulty.insane:
        return 66;
    }
  }

  int get hitWindowMs {
    switch (this) {
      case SongDifficulty.easy:
        return 205;
      case SongDifficulty.normal:
        return 172;
      case SongDifficulty.hard:
        return 145;
      case SongDifficulty.insane:
        return 122;
    }
  }

  int get colorValue {
    switch (this) {
      case SongDifficulty.easy:
        return 0xFF22C55E;
      case SongDifficulty.normal:
        return 0xFF38BDF8;
      case SongDifficulty.hard:
        return 0xFFF59E0B;
      case SongDifficulty.insane:
        return 0xFFFF2E97;
    }
  }

  static SongDifficulty fromIndex(int idx) {
    return values[idx.clamp(0, values.length - 1)];
  }
}

class SongItem {
  final String id;
  final String title;
  final String artist;
  final String assetAudio;
  final double bpm;
  final int notesCount;
  final int highScore;
  final int stars;
  final String? videoId;
  final String? thumbnailUrl;
  final int? durationSeconds;
  final String? album;

  const SongItem({
    required this.id,
    required this.title,
    required this.artist,
    required this.assetAudio,
    required this.bpm,
    required this.notesCount,
    this.highScore = 0,
    this.stars = 0,
    this.videoId,
    this.thumbnailUrl,
    this.durationSeconds,
    this.album,
  });

  bool get isOnline => videoId != null && videoId!.isNotEmpty;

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

  SongItem copyWith({
    String? assetAudio,
    double? bpm,
    int? notesCount,
    int? highScore,
    int? stars,
    String? videoId,
    String? thumbnailUrl,
    int? durationSeconds,
    String? album,
  }) {
    return SongItem(
      id: id,
      title: title,
      artist: artist,
      assetAudio: assetAudio ?? this.assetAudio,
      bpm: bpm ?? this.bpm,
      notesCount: notesCount ?? this.notesCount,
      highScore: highScore ?? this.highScore,
      stars: stars ?? this.stars,
      videoId: videoId ?? this.videoId,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      album: album ?? this.album,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'assetAudio': assetAudio,
      'bpm': bpm,
      'notesCount': notesCount,
      'highScore': highScore,
      'stars': stars,
      if (videoId != null) 'videoId': videoId,
      if (thumbnailUrl != null) 'thumbnailUrl': thumbnailUrl,
      if (durationSeconds != null) 'durationSeconds': durationSeconds,
      if (album != null) 'album': album,
    };
  }

  factory SongItem.fromJson(Map<String, dynamic> json) {
    return SongItem(
      id: json['id'] as String,
      title: json['title'] as String,
      artist: json['artist'] as String? ?? 'Custom',
      assetAudio: json['assetAudio'] as String? ?? '',
      bpm: (json['bpm'] as num?)?.toDouble() ?? 120.0,
      notesCount: (json['notesCount'] as num?)?.toInt() ?? 160,
      highScore: (json['highScore'] as num?)?.toInt() ?? 0,
      stars: (json['stars'] as num?)?.toInt() ?? 0,
      videoId: json['videoId'] as String?,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt(),
      album: json['album'] as String?,
    );
  }
}

class GameTile {
  final int id;
  final int lane;
  final int targetTimeMs;
  final int durationMs;
  final double strength;
  final bool isLong;
  final InstrumentType instrument;
  final bool isAccent;
  double y;
  double tailY;
  bool isHit;
  bool isHolding;
  double holdProgress;
  bool isMissed;
  int holdTickCount;
  final int noteIndex;

  GameTile({
    required this.id,
    required this.lane,
    required this.targetTimeMs,
    this.durationMs = 0,
    this.strength = 0.7,
    this.isLong = false,
    this.instrument = InstrumentType.melody,
    this.isAccent = false,
    this.y = 0.0,
    this.tailY = 0.0,
    this.isHit = false,
    this.isHolding = false,
    this.holdProgress = 0.0,
    this.isMissed = false,
    this.holdTickCount = 0,
    this.noteIndex = 0,
  });

  int get endTimeMs => targetTimeMs + durationMs;
}

class HitFeedback {
  final HitQuality quality;
  final double x;
  final double y;
  final int timestampUs;
  final String? timingHint;
  final int? offsetMs;

  const HitFeedback({
    required this.quality,
    required this.x,
    required this.y,
    required this.timestampUs,
    this.timingHint,
    this.offsetMs,
  });
}
