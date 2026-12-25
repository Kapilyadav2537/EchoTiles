import 'dart:io';

import 'package:echotiles/l10n/app_localizations.dart';
import 'package:echotiles/models/app_theme.dart';
import 'package:echotiles/models/game_models.dart';
import 'package:echotiles/screens/calibration_screen.dart';
import 'package:echotiles/screens/game_screen.dart';
import 'package:echotiles/screens/how_to_play_screen.dart';
import 'package:echotiles/services/background_song_service.dart';
import 'package:echotiles/services/beat_map_service.dart';
import 'package:echotiles/services/storage_service.dart';
import 'package:echotiles/services/usage_log_service.dart';
import 'package:echotiles/services/ytmusic_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('YtMusicService genuine-song filter', () {
    test('rejects playlists, mixes, edits, parodies, covers, clips, and non-ATV', () {
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'EDM HEAVY BASS MUSIC 2027 | LOVE HEARTBEAT | BEST BASS TECHNO DJ MIX (SUPER BASS BOOSTED)',
          durationSeconds: 2173,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isTrue,
      );
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'blinding lights (Best Part)',
          durationSeconds: 97,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isTrue,
      );
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'blinding lights',
          album: 'late night lofi study 2024 instrumental popular songs',
          durationSeconds: 139,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isTrue,
      );
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'Blinding Lights - Donald Trump',
          durationSeconds: 190,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isTrue,
      );
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'Ultimate Latino DJ Party Mix 2026 Reggaeton, EDM Dance Hits & Nonstop Club Anthems',
          durationSeconds: 9494,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isTrue,
      );
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'Blinding Lights (Slowed + Reverb)',
          durationSeconds: 225,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isTrue,
      );
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'Normal Title',
          durationSeconds: 200,
          musicVideoType: 'MUSIC_VIDEO_TYPE_UGC',
        ),
        isTrue,
      );
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'Short Clip',
          durationSeconds: 45,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isTrue,
      );
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'EDM DROP TRANCE MEGA',
          durationSeconds: 180,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isTrue,
      );
    });

    test('accepts genuine released single songs', () {
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'Blinding Lights',
          album: 'After Hours',
          artist: 'The Weeknd',
          durationSeconds: 202,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isFalse,
      );
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'Starboy (feat. Daft Punk)',
          album: 'Starboy',
          artist: 'The Weeknd',
          durationSeconds: 230,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isFalse,
      );
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'Tuesday (feat. Danelle Sandoval)',
          album: 'Tuesday',
          artist: 'Burak Yeter',
          durationSeconds: 242,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isFalse,
      );
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'Kesariya (From "Brahmastra")',
          album: 'Brahmastra',
          artist: 'Arijit Singh',
          durationSeconds: 268,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isFalse,
      );
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'Laung Gawacha',
          album: 'Bass Rani',
          artist: 'Nucleya',
          durationSeconds: 214,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isFalse,
      );
      // Regression guard: narrow parody rule must NOT reject words like "Trumpet".
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'Trumpet',
          album: 'Single',
          artist: 'Brass Artist',
          durationSeconds: 195,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isFalse,
      );
      expect(
        YtMusicService.isNonGenuineSong(
          title: 'Trumpets',
          album: 'Talk Dirty',
          artist: 'Jason Derulo',
          durationSeconds: 217,
          musicVideoType: 'MUSIC_VIDEO_TYPE_ATV',
        ),
        isFalse,
      );
    });
  });

  group('BeatMapService v4 modes & DJ drop detection', () {
    test('easy/normal/hard/insane progressively layer song instruments & density', () {
      final service = BeatMapService.instance;
      final map = service.generateGridBeatMap(
        songId: 'mode_track',
        durationMs: 90000,
        bpm: 128,
      );

      final easy = service.buildDetailedChart(map, SongDifficulty.easy);
      final normal = service.buildDetailedChart(map, SongDifficulty.normal);
      final hard = service.buildDetailedChart(map, SongDifficulty.hard);
      final insane = service.buildDetailedChart(map, SongDifficulty.insane);

      // EASY has zero holds and zero hi-hat clutter!
      expect(easy.tiles.where((t) => t.isLong), isEmpty);
      expect(easy.instrumentCounts[InstrumentType.hihat], 0);

      // Density grows strictly across modes.
      expect(normal.tiles.length, greaterThanOrEqualTo(easy.tiles.length));
      expect(hard.tiles.length, greaterThanOrEqualTo(normal.tiles.length));
      expect(insane.tiles.length, greaterThanOrEqualTo(hard.tiles.length));

      for (final chart in [easy, normal, hard, insane]) {
        final laneBusy = List<int>.filled(4, -1000);
        int prevTime = -1;
        for (final tile in chart.tiles) {
          expect(tile.lane, inInclusiveRange(0, 3));
          expect(tile.targetTimeMs, greaterThanOrEqualTo(prevTime));
          expect(tile.targetTimeMs, greaterThanOrEqualTo(laneBusy[tile.lane]));
          laneBusy[tile.lane] = tile.endTimeMs;
          prevTime = tile.targetTimeMs;
        }
      }
    });

    test('detects DJ drops & buildup tension directly from bass energy curve', () {
      // Quiet buildup for first half, sharp bass drop halfway through.
      final bassCurve = List<double>.generate(40, (i) => i < 16 ? 0.25 : 0.90);
      final map = BeatMapData(
        schemaVersion: BeatMapData.currentSchemaVersion,
        songId: 'drop_test',
        durationMs: 40000,
        bpm: 128,
        tempoConfidence: 0.9,
        isAnalyzed: true,
        beatsMs: const [500, 1000, 1500, 2000],
        onsetsMs: const [500, 1000, 1500, 2000],
        strengths: const [0.8, 0.8, 0.8, 0.8],
        bands: const [0, 1, 2, 0],
        centroids: const [0.2, 0.5, 0.8, 0.2],
        sustains: const [0.1, 0.1, 0.1, 0.1],
        energyCurve: bassCurve,
        lowEnergy: bassCurve,
        midEnergy: bassCurve,
        highEnergy: bassCurve,
      );

      final drops = map.computeDropTimesMs();
      expect(drops, isNotEmpty);
      final dropMs = drops.first;
      expect(dropMs, inInclusiveRange(15000, 18000));
      expect(map.buildupIntensityAt(dropMs - 600, drops), greaterThan(0.5));
      expect(map.dropIntensityAt(dropMs + 200, drops), greaterThan(0.8));
    });

    test('maps melody spectral centroid contour left-to-right and detects downbeats', () {
      final service = BeatMapService.instance;
      const map = BeatMapData(
        schemaVersion: BeatMapData.currentSchemaVersion,
        songId: 'contour_test',
        durationMs: 12000,
        bpm: 120,
        tempoConfidence: 0.9,
        downbeatPhase: 1,
        isAnalyzed: true,
        beatsMs: [500, 1000, 1500, 2000, 2500, 3000, 3500, 4000],
        onsetsMs: [500, 1000, 1500, 2000, 2500, 3000, 3500, 4000],
        strengths: [0.9, 0.9, 0.9, 0.9, 0.9, 0.9, 0.9, 0.9],
        bands: [2, 2, 2, 2, 0, 1, 3, 2],
        centroids: [0.05, 0.35, 0.65, 0.95, 0.1, 0.6, 0.9, 0.8],
        sustains: [0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1],
        energyCurve: [0.8, 0.8, 0.8, 0.8],
        lowEnergy: [0.2, 0.9, 0.3, 0.8],
        midEnergy: [0.5, 0.6, 0.7, 0.8],
        highEnergy: [0.1, 0.4, 0.9, 0.5],
      );

      final detailed = service.buildDetailedChart(map, SongDifficulty.hard);
      expect(detailed.gridLines.length, 8);
      expect(detailed.gridLines[1].isDownbeat, isTrue);
      expect(detailed.gridLines[5].isDownbeat, isTrue);
      expect(detailed.gridLines[0].isDownbeat, isFalse);

      // Smooth linear interpolation of live 3-band energy curves
      expect(map.lowEnergyAt(2000), closeTo(0.45, 0.25));
      expect(map.highEnergyAt(8000), closeTo(0.9, 0.25));

      final melodyLanes = detailed.tiles
          .where((t) =>
              t.targetTimeMs <= 2050 && t.instrument == InstrumentType.melody)
          .map((t) => t.lane)
          .toList();
      expect(melodyLanes, containsAllInOrder([0, 1, 2, 3]));
      expect(detailed.instrumentCounts[InstrumentType.kick], greaterThanOrEqualTo(1));
    });

    test('v5 BeatMapData round-trips JSON cleanly with 3-band energy streams', () {
      const original = BeatMapData(
        schemaVersion: BeatMapData.currentSchemaVersion,
        songId: 'json_v5',
        durationMs: 180000,
        bpm: 128.4,
        tempoConfidence: 0.87,
        downbeatPhase: 2,
        isAnalyzed: true,
        beatsMs: [400, 867, 1334],
        onsetsMs: [400, 633, 867],
        strengths: [0.95, 0.45, 0.82],
        bands: [0, 3, 1],
        centroids: [0.12, 0.88, 0.55],
        sustains: [0.1, 0.05, 0.62],
        energyCurve: [0.4, 0.8, 0.6],
        lowEnergy: [0.9, 0.5, 0.7],
        midEnergy: [0.3, 0.8, 0.5],
        highEnergy: [0.2, 0.6, 0.9],
      );
      final parsed = BeatMapData.fromJson(original.toJson());
      expect(parsed.schemaVersion, 5);
      expect(parsed.bpm, closeTo(128.4, 0.01));
      expect(parsed.downbeatPhase, 2);
      expect(parsed.lowEnergy, [0.9, 0.5, 0.7]);
      expect(parsed.midEnergy, [0.3, 0.8, 0.5]);
      expect(parsed.highEnergy, [0.2, 0.6, 0.9]);
    });
  });

  group('StorageService per-mode records', () {
    test('records independent scores, stars, accuracy & combo per mode', () async {
      SharedPreferences.setMockInitialValues({});
      await StorageService.init();

      expect(StorageService.getDifficulty('song_a'), SongDifficulty.normal);
      await StorageService.setDifficulty('song_a', SongDifficulty.insane);
      expect(StorageService.getDifficulty('song_a'), SongDifficulty.insane);

      final recEasy = await StorageService.setModeHighScore(
        'song_a',
        SongDifficulty.easy,
        4200,
      );
      final recInsane = await StorageService.setModeHighScore(
        'song_a',
        SongDifficulty.insane,
        9800,
      );
      final recEasyLower = await StorageService.setModeHighScore(
        'song_a',
        SongDifficulty.easy,
        3000,
      );

      expect(recEasy, isTrue);
      expect(recInsane, isTrue);
      expect(recEasyLower, isFalse);

      expect(StorageService.getModeHighScore('song_a', SongDifficulty.easy), 4200);
      expect(StorageService.getModeHighScore('song_a', SongDifficulty.hard), 0);
      expect(StorageService.getModeHighScore('song_a', SongDifficulty.insane), 9800);
      expect(StorageService.getHighScore('song_a'), 9800);

      await StorageService.setModeStars('song_a', SongDifficulty.easy, 3);
      await StorageService.setModeStars('song_a', SongDifficulty.insane, 1);
      await StorageService.setModeBestAccuracy('song_a', SongDifficulty.easy, 96);
      await StorageService.setModeBestCombo('song_a', SongDifficulty.insane, 74);

      expect(StorageService.getModeStars('song_a', SongDifficulty.easy), 3);
      expect(StorageService.getModeStars('song_a', SongDifficulty.insane), 1);
      expect(StorageService.getModeBestAccuracy('song_a', SongDifficulty.easy), 96);
      expect(StorageService.getModeBestCombo('song_a', SongDifficulty.insane), 74);

      await StorageService.resetHighScores();
      expect(StorageService.getModeHighScore('song_a', SongDifficulty.easy), 0);
      expect(StorageService.getModeHighScore('song_a', SongDifficulty.insane), 0);
    });
  });

  group('AppThemes and quirks', () {
    test('provides 8 themes each with a unique quirk', () {
      expect(AppThemes.all.length, 8);
      final quirks = AppThemes.all.map((t) => t.quirk).toSet();
      expect(quirks.length, 8);
    });

    test('migrates legacy theme names cleanly', () {
      expect(AppThemes.fromName('dark').id, AppThemeId.cyberpunk);
      expect(AppThemes.fromName('forest').id, AppThemeId.aurora);
      expect(AppThemes.fromName('ocean').id, AppThemeId.synthwave);
      expect(AppThemes.fromName('sunset').id, AppThemeId.crimson);
      expect(AppThemes.fromName('amoled').id, AppThemeId.amoled);
      expect(AppThemes.fromName('clean').id, AppThemeId.clean);
    });
  });

  group('SongItem serialization', () {
    test('preserves backward compatibility and online fields', () {
      final legacy = SongItem.fromJson({
        'id': 'custom_1',
        'title': 'Legacy',
        'artist': 'Custom',
        'assetAudio': '/tmp/song.mp3',
        'bpm': 120,
        'notesCount': 200,
      });
      expect(legacy.isOnline, isFalse);
      expect(legacy.videoId, isNull);

      final online = SongItem(
        id: 'ytm_abc123',
        title: 'Online Song',
        artist: 'Artist',
        assetAudio: '',
        bpm: 124,
        notesCount: 300,
        videoId: 'abc123',
        thumbnailUrl: 'https://example.com/art.jpg',
        durationSeconds: 202,
        album: 'Single',
      );
      final roundTrip = SongItem.fromJson(online.toJson());
      expect(roundTrip.isOnline, isTrue);
      expect(roundTrip.videoId, 'abc123');
      expect(roundTrip.formattedDuration, '3:22');
      expect(roundTrip.album, 'Single');
    });
  });

  group('BackgroundSongService job queue', () {
    test('tracks banner priority, active count, and dismissal cleanly', () {
      final bg = BackgroundSongService.instance;
      bg.resetForTesting();

      const songA = SongItem(
        id: 'bg_a',
        title: 'Song A',
        artist: 'Artist A',
        assetAudio: '/tmp/a.mp3',
        bpm: 120,
        notesCount: 100,
      );
      const songB = SongItem(
        id: 'bg_b',
        title: 'Song B',
        artist: 'Artist B',
        assetAudio: '/tmp/b.mp3',
        bpm: 128,
        notesCount: 120,
      );

      final now = DateTime.now();
      bg.jobs.value = {
        songA.id: SongJob(
          song: songA,
          stage: SongJobStage.ready,
          progress: 1.0,
          updatedAt: now,
        ),
        songB.id: SongJob(
          song: songB,
          stage: SongJobStage.downloading,
          progress: 0.42,
          updatedAt: now,
        ),
      };

      expect(bg.activeJobCount, 1);
      // Active download always takes priority over completed ready job!
      expect(bg.bannerJob?.song.id, songB.id);
      expect(bg.bannerJob?.statusLabel, 'Downloading 42%');

      // Dismissing a finished job clears it; active jobs stay protected.
      bg.dismissBanner(songA.id);
      expect(bg.jobFor(songA.id), isNull);
      bg.dismissBanner(songB.id);
      expect(bg.jobFor(songB.id), isNotNull);

      bg.resetForTesting();
      expect(bg.jobs.value, isEmpty);
    });
  });

  group('Range-header download contract & Studio Light contrast', () {
    test('mock HTTP server serves 206 byte ranges and rejects out-of-range with 416', () async {
      final prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      try {
        final payload = List<int>.generate(256, (i) => i % 256);
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        server.listen((req) {
          final range = req.headers.value('range');
          if (range == null) {
            req.response
              ..statusCode = HttpStatus.ok
              ..add(payload)
              ..close();
            return;
          }
          final m = RegExp(r'^bytes=(\d+)-(\d+)$').firstMatch(range);
          if (m == null) {
            req.response
              ..statusCode = HttpStatus.requestedRangeNotSatisfiable
              ..close();
            return;
          }
          final start = int.parse(m.group(1)!);
          final end = int.parse(m.group(2)!);
          if (start >= payload.length || end < start) {
            req.response
              ..statusCode = HttpStatus.requestedRangeNotSatisfiable
              ..close();
            return;
          }
          final clampedEnd = end < payload.length ? end : payload.length - 1;
          req.response
            ..statusCode = HttpStatus.partialContent
            ..headers.set(
              'content-range',
              'bytes $start-$clampedEnd/${payload.length}',
            )
            ..add(payload.sublist(start, clampedEnd + 1))
            ..close();
        });

        final client = HttpClient();
        addTearDown(() => client.close(force: true));
        final url = Uri.parse('http://127.0.0.1:${server.port}/audio.m4a');

        final req1 = await client.getUrl(url);
        req1.headers.set('Range', 'bytes=0-127');
        final r1 = await req1.close();
        expect(r1.statusCode, HttpStatus.partialContent);
        expect(r1.headers.value('content-range'), 'bytes 0-127/256');
        await r1.drain<void>();

        final req2 = await client.getUrl(url);
        req2.headers.set('Range', 'bytes=300-400');
        final r2 = await req2.close();
        expect(r2.statusCode, HttpStatus.requestedRangeNotSatisfiable);
        await r2.drain<void>();
      } finally {
        HttpOverrides.global = prevOverrides;
      }
    });

    testWidgets('HowToPlayScreen uses dark readable text on Studio Light theme',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.clean.toMaterialTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const HowToPlayScreen(appTheme: AppThemes.clean),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll ListView down to the Mistake card (lazily built below the fold).
      final missFinder = find.textContaining('Tapping empty spaces');
      await tester.scrollUntilVisible(missFinder, 300);
      await tester.pumpAndSettle();

      // Mistake body copy must NOT revert to white70/white on light theme.
      final missText = tester.widget<Text>(missFinder);
      expect(missText.style?.color, isNot(Colors.white));
      expect(missText.style?.color, isNot(Colors.white70));
      expect(
        missText.style?.color?.computeLuminance(),
        lessThan(0.35),
      );
    });

    test('computeCalibratedOffsetMs discards warmup taps, uses median, rounds to 5ms, and clamps', () {
      expect(computeCalibratedOffsetMs(const []), 0);
      // 2 warmup taps (+240, -180) discarded; median of [118, 120, 122, 124, 120, 119] = 120ms
      expect(
        computeCalibratedOffsetMs(
          const [240, -180, 118, 120, 122, 124, 120, 119],
          warmupTaps: 2,
        ),
        120,
      );
      // Single spike in measured taps does not skew median
      expect(
        computeCalibratedOffsetMs(const [10, 12, 14, 12, 290]),
        10,
      );
      // Clamps strictly to -300..+300ms for Bluetooth range
      expect(computeCalibratedOffsetMs(const [500, 500, 500, 500, 500]), 300);
      expect(computeCalibratedOffsetMs(const [-450, -450, -450, -450, -450]), -300);
    });

    testWidgets('CalibrationScreen renders cleanly on Studio Light theme',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.clean.toMaterialTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const CalibrationScreen(appTheme: AppThemes.clean),
        ),
      );
      await tester.pump();
      expect(find.text('TAP ON BEAT'), findsOneWidget);
      expect(find.textContaining('Bluetooth'), findsOneWidget);
    });

    testWidgets('GameScreen mounts without initState Localizations crash',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      await StorageService.init();
      const song = SongItem(
        id: 'mount_test',
        title: 'Test Track',
        artist: 'Tester',
        assetAudio: '',
        bpm: 120,
        notesCount: 100,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.cyberpunk.toMaterialTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const GameScreen(song: song, appTheme: AppThemes.cyberpunk),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    test('UsageLogService appends JSONL events locally, respects toggle, and clears', () async {
      SharedPreferences.setMockInitialValues({});
      await StorageService.init();
      final tmp = await Directory.systemTemp.createTemp('echotiles_log_test_');
      addTearDown(() async {
        UsageLogService.instance.setDirectoryForTesting(null);
        if (await tmp.exists()) await tmp.delete(recursive: true);
      });

      final logger = UsageLogService.instance;
      logger.setDirectoryForTesting(tmp);

      logger.logSongLoad(
        isOnline: true,
        cachedAudio: false,
        cachedBeatMap: false,
        totalMs: 1420,
        bpm: 124.2,
        notesCount: 310,
      );
      logger.logCalibration(offsetMs: 45, tapsCount: 12);
      await logger.flushForTesting();

      final stats = await logger.getStats();
      expect(stats.events, 2);
      expect(stats.bytes, greaterThan(0));

      // Respects disabled toggle.
      await StorageService.setUsageLogEnabled(false);
      logger.logCalibration(offsetMs: 90, tapsCount: 12);
      await logger.flushForTesting();
      expect((await logger.getStats()).events, 2);

      // Clear deletes log cleanly.
      await logger.clearLog();
      expect((await logger.getStats()).events, 0);
    });
  });
}
