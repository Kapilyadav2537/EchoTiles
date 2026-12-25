import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../models/app_theme.dart';
import '../models/game_models.dart';
import '../services/audio_service.dart';
import '../services/background_song_service.dart';
import '../services/download_service.dart';
import '../services/haptics.dart';
import '../services/song_catalog.dart';
import '../services/storage_service.dart';
import '../widgets/background_job_bar.dart';
import 'game_screen.dart';
import 'how_to_play_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppThemeData appTheme;
  final ValueChanged<AppThemeId> onThemeChanged;
  final ValueChanged<Locale?> onLocaleChanged;

  const HomeScreen({
    super.key,
    required this.appTheme,
    required this.onThemeChanged,
    required this.onLocaleChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  List<SongItem> _songs = const [];
  List<SongItem> _recentSongs = const [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    setState(() {
      _songs = SongCatalog.getSongs();
      _recentSongs = StorageService.getRecentSongs();
    });
  }

  Future<void> _openUrl(String urlString) async {
    final uri = Uri.parse(urlString);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Future<void> _playSong(SongItem song) async {
    Haptics.select();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GameScreen(song: song, appTheme: widget.appTheme),
      ),
    );
    _loadData();
  }

  Future<void> _showAddSongDialog() async {
    final l10n = AppLocalizations.of(context);
    final titleController = TextEditingController();
    String? pickedFilePath;
    String? pickedFileName;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final theme = widget.appTheme;
            return AlertDialog(
              backgroundColor: theme.dialogBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              title: Text(
                l10n.addSong,
                style: TextStyle(
                  fontFamily: 'Fredoka',
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                  color: theme.textPrimary,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: InputDecoration(
                        labelText: l10n.songName,
                        hintText: l10n.songNameHint,
                        labelStyle: TextStyle(color: theme.textMuted),
                        hintStyle: TextStyle(
                          color: theme.textMuted.withValues(alpha: 0.6),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: theme.border,
                            width: 1.5,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: theme.playBg, width: 2),
                        ),
                      ),
                      style: TextStyle(
                        color: theme.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () async {
                        Haptics.select();
                        final file = await FilePicker.pickFile(
                          type: FileType.audio,
                        );
                        if (file != null) {
                          setDialogState(() {
                            pickedFilePath = file.path ?? file.uri.toString();
                            pickedFileName = file.name;
                            if (titleController.text.trim().isEmpty) {
                              final nameWithoutExt = file.name.contains('.')
                                  ? file.name.substring(
                                      0,
                                      file.name.lastIndexOf('.'),
                                    )
                                  : file.name;
                              titleController.text = nameWithoutExt;
                            }
                          });
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 12,
                        ),
                        side: BorderSide(
                          color: pickedFilePath != null
                              ? theme.playBg
                              : theme.border,
                          width: 1.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: Icon(
                        pickedFilePath != null
                            ? Icons.check_circle_rounded
                            : Icons.folder_open_rounded,
                        color: pickedFilePath != null
                            ? theme.playBg
                            : theme.textPrimary,
                        size: 20,
                      ),
                      label: Text(
                        pickedFileName ?? l10n.chooseAudio,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: pickedFilePath != null
                              ? theme.playBg
                              : theme.textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    l10n.cancel,
                    style: TextStyle(
                      color: theme.textMuted,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.playBg,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () async {
                    final title = titleController.text.trim();
                    if (title.isEmpty || pickedFilePath == null) return;
                    final dur = await AudioService.getAudioDuration(pickedFilePath!);
                    final notesCount = dur != null && dur.inSeconds > 0
                        ? (dur.inSeconds * 2.3).round().clamp(60, 5000)
                        : 160;
                    final song = SongItem(
                      id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
                      title: title,
                      artist: l10n.customArtist,
                      assetAudio: pickedFilePath!,
                      bpm: 120,
                      notesCount: notesCount,
                    );
                    await StorageService.addCustomSong(song);
                    BackgroundSongService.instance.preAnalyzeLocalSong(song);
                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadData();
                  },
                  child: Text(
                    l10n.add,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _downloadSong(SongItem song) {
    final l10n = AppLocalizations.of(context);
    Haptics.select();
    BackgroundSongService.instance
        .ensurePrepared(song, savePermanent: true)
        .then((_) {
      if (mounted) _loadData();
    }).catchError((_) {});
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
          backgroundColor: widget.appTheme.dialogBg,
          content: Text(
            l10n.queuedInBackground,
            style: TextStyle(
              color: widget.appTheme.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
  }

  Future<void> _resetSpeedLevel(SongItem song) async {
    Haptics.select();
    await StorageService.setSpeedLevel(song.id, 1);
    setState(() {});
  }

  Widget _buildRecentStrip(AppThemeData theme) {
    if (_recentSongs.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 8),
            child: Text(
              l10n.recentlyPlayed,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.3,
                color: theme.textMuted,
              ),
            ),
          ),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _recentSongs.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, idx) {
                final song = _recentSongs[idx];
                return GestureDetector(
                  onTap: () => _playSong(song),
                  child: Container(
                    width: 196,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: theme.border, width: 1.3),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 46,
                            height: 46,
                            child: song.thumbnailUrl != null
                                ? Image.network(
                                    song.thumbnailUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      color: theme.surfaceVariant,
                                      child: Icon(
                                        Icons.music_note_rounded,
                                        color: theme.textMuted,
                                        size: 20,
                                      ),
                                    ),
                                  )
                                : Container(
                                    color: theme.surfaceVariant,
                                    child: Icon(
                                      Icons.music_note_rounded,
                                      color: theme.textMuted,
                                      size: 20,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Fredoka',
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                  color: theme.textPrimary,
                                ),
                              ),
                              Text(
                                song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: theme.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOnlineSearchButton(AppThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 6),
      child: ElevatedButton.icon(
        onPressed: () {
          Haptics.select();
          setState(() => _currentIndex = 1);
        },
        style: ElevatedButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          backgroundColor: theme.playBg,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: const Icon(
          Icons.travel_explore_rounded,
          size: 22,
        ),
        label: Text(
          AppLocalizations.of(context).onlineSearch,
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 15,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }

  Widget _buildSongThumbnail(AppThemeData theme, SongItem song) {
    if (!song.isOnline) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 52,
          height: 52,
          child: song.thumbnailUrl != null
              ? Image.network(
                  song.thumbnailUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    color: theme.surfaceVariant,
                    child: Icon(
                      Icons.music_note_rounded,
                      color: theme.textMuted,
                    ),
                  ),
                )
              : Container(
                  color: theme.surfaceVariant,
                  child: Icon(
                    Icons.music_note_rounded,
                    color: theme.textMuted,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildAddSongButton(AppThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      child: OutlinedButton.icon(
        onPressed: _showAddSongDialog,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          side: BorderSide(
            color: theme.playBg,
            width: 1.8,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: Icon(
          Icons.add_rounded,
          color: theme.playBg,
          size: 24,
        ),
        label: Text(
          AppLocalizations.of(context).addYourSong,
          style: TextStyle(
            color: theme.playBg,
            fontWeight: FontWeight.w900,
            fontSize: 15,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }

  Widget _buildHowToPlayButton(AppThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: OutlinedButton.icon(
        onPressed: () {
          Haptics.select();
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => HowToPlayScreen(appTheme: widget.appTheme),
            ),
          );
        },
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(50),
          side: BorderSide(
            color: theme.border,
            width: 1.5,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: Icon(
          Icons.help_outline_rounded,
          color: theme.textSecondary,
          size: 20,
        ),
        label: Text(
          AppLocalizations.of(context).howToPlay,
          style: TextStyle(
            color: theme.textSecondary,
            fontWeight: FontWeight.w800,
            fontSize: 14,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(AppThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: theme.playBg.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.queue_music_rounded,
                      size: 40,
                      color: theme.playBg,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    AppLocalizations.of(context).noSongsYet,
                    style: TextStyle(
                      fontFamily: 'Fredoka',
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                      color: theme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    AppLocalizations.of(context).noSongsHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: theme.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _buildOnlineSearchButton(theme),
          _buildAddSongButton(theme),
          _buildHowToPlayButton(theme),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.appTheme;

    return Scaffold(
      backgroundColor: theme.background,
      appBar: _currentIndex == 0
          ? AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.star_rounded, size: 28),
                color: const Color(0xFFEAB308),
                onPressed: () {
                  Haptics.select();
                  _openUrl('https://github.com/sidhant947/EchoTiles');
                },
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.favorite_rounded, size: 26),
                  color: const Color(0xFFEF4444),
                  onPressed: () {
                    Haptics.select();
                    _openUrl('https://ko-fi.com/sidhant947');
                  },
                ),
              ],
            )
          : null,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BackgroundJobBar(
            theme: theme,
            onOpenSong: _playSong,
          ),
          Container(
            decoration: BoxDecoration(
              color: theme.cardBg,
              border: Border(top: BorderSide(color: theme.border, width: 1.5)),
            ),
            child: BottomNavigationBar(
              currentIndex: _currentIndex,
              type: BottomNavigationBarType.fixed,
              backgroundColor: theme.cardBg,
              elevation: 0,
              showSelectedLabels: false,
              showUnselectedLabels: false,
              selectedItemColor: theme.playBg,
              unselectedItemColor: theme.textMuted,
              onTap: (index) {
                Haptics.select();
                setState(() {
                  _currentIndex = index;
                });
                if (index == 0) {
                  _loadData();
                }
              },
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.home_rounded, size: 26),
                  label: '',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.search_rounded, size: 26),
                  label: '',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.settings_rounded, size: 26),
                  label: '',
                ),
              ],
            ),
          ),
        ],
      ),
      body: _currentIndex == 0
          ? SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16.0),
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'ECHO TILES',
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            style: TextStyle(
                              fontFamily: 'Fredoka',
                              fontSize: 36,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2.5,
                              color: theme.textPrimary,
                              shadows: const [
                                Shadow(
                                  offset: Offset(0, 4),
                                  blurRadius: 4,
                                  color: Colors.black12,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          AppLocalizations.of(context).tagline,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Fredoka',
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2.0,
                            color: theme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _songs.isEmpty
                        ? _buildEmptyState(theme)
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 8,
                            ),
                            itemCount: _songs.length + 1,
                            separatorBuilder: (_, _) => const SizedBox(height: 14),
                            itemBuilder: (context, index) {
                              if (index == _songs.length) {
                                return Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _buildRecentStrip(theme),
                                    _buildOnlineSearchButton(theme),
                                    _buildAddSongButton(theme),
                                    _buildHowToPlayButton(theme),
                                  ],
                                );
                              }
                              final song = _songs[index];
                              final mode = StorageService.getDifficulty(song.id);
                              final modeScore =
                                  StorageService.getModeHighScore(song.id, mode);
                              final modeStars =
                                  StorageService.getModeStars(song.id, mode);
                              final speedLevel = StorageService.getSpeedLevel(song.id);
                              final modeColor = Color(mode.colorValue);
                        return GestureDetector(
                          onTap: () => _playSong(song),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: theme.cardBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: theme.border,
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                _buildSongThumbnail(theme, song),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        song.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'Fredoka',
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900,
                                          color: theme.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        song.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: theme.textMuted,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: List.generate(3, (
                                              starIdx,
                                            ) {
                                              final active =
                                                  starIdx < modeStars;
                                              return Icon(
                                                active
                                                    ? Icons.star_rounded
                                                    : Icons
                                                          .star_outline_rounded,
                                                color: active
                                                    ? const Color(0xFFFFB800)
                                                    : theme.border,
                                                size: 15,
                                              );
                                            }),
                                          ),
                                          GestureDetector(
                                            onTap: () async {
                                              Haptics.select();
                                              final next =
                                                  SongDifficulty.fromIndex(
                                                    (mode.index + 1) %
                                                        SongDifficulty
                                                            .values
                                                            .length,
                                                  );
                                              await StorageService.setDifficulty(
                                                song.id,
                                                next,
                                              );
                                              if (mounted) setState(() {});
                                            },
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 7,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: modeColor.withValues(
                                                  alpha: 0.16,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: modeColor.withValues(
                                                    alpha: 0.75,
                                                  ),
                                                  width: 1,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    mode.label,
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: modeColor,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  ...SongDifficulty.values.map(
                                                    (m) {
                                                      final cleared =
                                                          StorageService
                                                              .getModeHighScore(
                                                                song.id,
                                                                m,
                                                              ) >
                                                          0;
                                                      return Container(
                                                        width: 4,
                                                        height: 4,
                                                        margin:
                                                            const EdgeInsets.only(
                                                              left: 1.5,
                                                            ),
                                                        decoration:
                                                            BoxDecoration(
                                                              shape: BoxShape
                                                                  .circle,
                                                              color: cleared
                                                                  ? Color(
                                                                      m.colorValue,
                                                                    )
                                                                  : theme
                                                                        .border,
                                                            ),
                                                      );
                                                    },
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          GestureDetector(
                                            onTap: speedLevel > 1
                                                ? () => _resetSpeedLevel(song)
                                                : null,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: speedLevel > 1
                                                    ? const Color(0xFFF59E0B)
                                                        .withValues(alpha: 0.2)
                                                    : theme.surfaceVariant,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                '${speedLevel}x',
                                                style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w900,
                                                  color: speedLevel > 1
                                                      ? const Color(0xFFF59E0B)
                                                      : theme.textMuted,
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (song.formattedDuration.isNotEmpty)
                                            Text(
                                              song.formattedDuration,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: theme.textMuted,
                                              ),
                                            ),
                                          if (modeScore > 0)
                                            Text(
                                              AppLocalizations.of(context)
                                                  .bestScoreShort(modeScore),
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                color: modeColor,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                if (song.isOnline)
                                  ValueListenableBuilder<Map<String, double>>(
                                    valueListenable:
                                        DownloadService.instance.progress,
                                    builder: (_, progMap, _) {
                                      final vid = song.videoId!;
                                      final prog = progMap[vid];
                                      return ValueListenableBuilder<
                                        Set<String>
                                      >(
                                        valueListenable: DownloadService
                                            .instance
                                            .downloadedIds,
                                        builder: (_, downloaded, _) {
                                          final isDl = downloaded.contains(vid);
                                          if (prog != null) {
                                            return Padding(
                                              padding: const EdgeInsets.all(10),
                                              child: SizedBox(
                                                width: 20,
                                                height: 20,
                                                child: CircularProgressIndicator(
                                                  value: prog > 0 ? prog : null,
                                                  color: theme.playBg,
                                                  strokeWidth: 2.4,
                                                ),
                                              ),
                                            );
                                          }
                                          return IconButton(
                                            tooltip: isDl
                                                ? AppLocalizations.of(
                                                    context,
                                                  ).downloaded
                                                : AppLocalizations.of(
                                                    context,
                                                  ).downloadSong,
                                            icon: Icon(
                                              isDl
                                                  ? Icons.offline_pin_rounded
                                                  : Icons.download_rounded,
                                              color: isDl
                                                  ? theme.playBg
                                                  : theme.textMuted,
                                              size: 21,
                                            ),
                                            onPressed: isDl
                                                ? null
                                                : () => _downloadSong(song),
                                          );
                                        },
                                      );
                                    },
                                  ),
                                if (song.id.startsWith('custom_') ||
                                    song.id.startsWith('ytm_'))
                                  IconButton(
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      color: theme.textMuted,
                                      size: 20,
                                    ),
                                    onPressed: () async {
                                      Haptics.select();
                                      if (song.videoId != null) {
                                        await DownloadService.instance
                                            .deleteDownload(
                                              song.videoId!,
                                              songId: song.id,
                                            );
                                      }
                                      await StorageService.removeCustomSong(
                                        song.id,
                                      );
                                      _loadData();
                                    },
                                  ),
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: theme.playBg,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Center(
                                    child: Icon(
                                      Icons.play_arrow_rounded,
                                      color: Colors.white,
                                      size: 28,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            )
          : _currentIndex == 1
              ? SearchScreen(
                  appTheme: widget.appTheme,
                  onLibraryChanged: _loadData,
                )
              : SettingsScreen(
                  appTheme: widget.appTheme,
                  onThemeChanged: widget.onThemeChanged,
                  onLocaleChanged: widget.onLocaleChanged,
                ),
    );
  }
}
