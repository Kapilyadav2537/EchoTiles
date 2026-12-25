import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/app_theme.dart';
import '../models/game_models.dart';
import '../services/download_service.dart';
import '../services/haptics.dart';
import '../services/song_catalog.dart';
import '../services/storage_service.dart';
import '../services/ytmusic_service.dart';
import 'game_screen.dart';

class SearchScreen extends StatefulWidget {
  final AppThemeData appTheme;
  final VoidCallback? onLibraryChanged;

  const SearchScreen({
    super.key,
    required this.appTheme,
    this.onLibraryChanged,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const List<String> _genreChips = [
    'EDM',
    'Pop',
    'Hip-Hop',
    'Lo-Fi',
    'Classical Piano',
    'Anime',
    'Rock',
  ];

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  Timer? _debounce;

  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasSearched = false;
  String? _errorMessage;
  String _activeQuery = '';
  List<YtmSongResult> _results = const [];
  List<SongItem> _recentSongs = const [];
  List<String> _suggestions = const [];
  String? _continuation;
  Set<String> _savedIds = {};
  int _searchGeneration = 0;
  bool _showSuggestions = false;

  @override
  void initState() {
    super.initState();
    _refreshLists();
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (!_focusNode.hasFocus && _showSuggestions) {
      setState(() => _showSuggestions = false);
    }
  }

  void _refreshLists() {
    final ids = StorageService.getCustomSongs().map((s) => s.id).toSet();
    final recent = StorageService.getRecentSongs();
    if (mounted) {
      setState(() {
        _savedIds = ids;
        _recentSongs = recent;
      });
    } else {
      _savedIds = ids;
      _recentSongs = recent;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _suggestions = const [];
        _showSuggestions = false;
        _hasSearched = false;
        _activeQuery = '';
        _results = const [];
        _continuation = null;
        _errorMessage = null;
      });
      _refreshLists();
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 280), () async {
      final list = await YtMusicService.instance.getSearchSuggestions(trimmed);
      if (!mounted || _searchController.text.trim() != trimmed) return;
      setState(() {
        _suggestions = list;
        _showSuggestions = _focusNode.hasFocus && list.isNotEmpty;
      });
    });
  }

  Future<void> _runSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    final gen = ++_searchGeneration;
    setState(() {
      _isLoading = true;
      _hasSearched = true;
      _errorMessage = null;
      _activeQuery = trimmed;
      _showSuggestions = false;
      if (_searchController.text.trim() != trimmed) {
        _searchController.text = trimmed;
        _searchController.selection = TextSelection.fromPosition(
          TextPosition(offset: trimmed.length),
        );
      }
    });

    try {
      final response = await YtMusicService.instance.searchSongs(trimmed);
      if (!mounted || gen != _searchGeneration) return;
      setState(() {
        _results = response.items;
        _continuation = response.continuation;
        _isLoading = false;
      });
    } on YtmException catch (e) {
      if (!mounted || gen != _searchGeneration) return;
      setState(() {
        _errorMessage = e.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || gen != _searchGeneration) return;
      setState(() {
        _errorMessage = 'Could not reach YouTube Music.';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final token = _continuation;
    if (token == null || token.isEmpty || _isLoadingMore) return;

    final gen = _searchGeneration;
    setState(() => _isLoadingMore = true);
    try {
      final response = await YtMusicService.instance.searchSongs(
        _activeQuery,
        continuation: token,
      );
      if (!mounted || gen != _searchGeneration) return;
      final existing = _results.map((r) => r.videoId).toSet();
      final fresh =
          response.items.where((r) => existing.add(r.videoId)).toList();
      setState(() {
        _results = [..._results, ...fresh];
        _continuation = response.continuation;
        _isLoadingMore = false;
      });
    } catch (_) {
      if (!mounted || gen != _searchGeneration) return;
      setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _downloadSong(SongItem song) async {
    final l10n = AppLocalizations.of(context);
    Haptics.select();
    try {
      await DownloadService.instance.downloadSong(song);
      _refreshLists();
      widget.onLibraryChanged?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(milliseconds: 1600),
            behavior: SnackBarBehavior.floating,
            backgroundColor: widget.appTheme.dialogBg,
            content: Text(
              l10n.downloaded,
              style: TextStyle(
                color: widget.appTheme.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: const Color(0xFFEF4444),
            content: Text(
              l10n.downloadFailed,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
    }
  }

  Future<void> _toggleSave(SongItem song) async {
    final l10n = AppLocalizations.of(context);
    Haptics.select();
    final alreadySaved =
        _savedIds.contains(song.id) || SongCatalog.isSaved(song.id);
    if (alreadySaved) {
      await StorageService.removeCustomSong(song.id);
    } else {
      await StorageService.addCustomSong(song);
    }
    _refreshLists();
    widget.onLibraryChanged?.call();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
          backgroundColor: widget.appTheme.dialogBg,
          content: Text(
            alreadySaved ? l10n.removedFromLibrary : l10n.savedToLibrary,
            style: TextStyle(
              color: widget.appTheme.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
  }

  Future<void> _playSong(SongItem song) async {
    Haptics.select();
    _focusNode.unfocus();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GameScreen(song: song, appTheme: widget.appTheme),
      ),
    );
    _refreshLists();
    widget.onLibraryChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.appTheme;
    final l10n = AppLocalizations.of(context);

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.searchSongsTitle,
                  style: TextStyle(
                    fontFamily: 'Fredoka',
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.8,
                    color: theme.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchController,
                  focusNode: _focusNode,
                  textInputAction: TextInputAction.search,
                  onChanged: _onQueryChanged,
                  onSubmitted: (value) {
                    _focusNode.unfocus();
                    _runSearch(value);
                  },
                  style: TextStyle(
                    color: theme.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                  decoration: InputDecoration(
                    hintText: l10n.searchHint,
                    hintStyle: TextStyle(
                      color: theme.textMuted.withValues(alpha: 0.75),
                      fontWeight: FontWeight.w600,
                    ),
                    filled: true,
                    fillColor: theme.cardBg,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: theme.textMuted,
                    ),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              color: theme.textMuted,
                            ),
                            onPressed: () {
                              Haptics.select();
                              _searchController.clear();
                              _onQueryChanged('');
                            },
                          )
                        : null,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(color: theme.border, width: 1.5),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(color: theme.playBg, width: 2.0),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!_showSuggestions)
            SizedBox(
              height: 40,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                scrollDirection: Axis.horizontal,
                itemCount: _genreChips.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, idx) {
                  final chip = _genreChips[idx];
                  final selected = _hasSearched &&
                      _activeQuery.toLowerCase() == chip.toLowerCase();
                  return GestureDetector(
                    onTap: () {
                      Haptics.select();
                      _focusNode.unfocus();
                      _runSearch(chip);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? theme.playBg.withValues(alpha: 0.16)
                            : theme.cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected ? theme.playBg : theme.border,
                          width: 1.3,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          chip,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: selected ? theme.playBg : theme.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 10),
          Expanded(
            child: _showSuggestions
                ? _buildSuggestionsList(theme)
                : (_hasSearched
                    ? _buildResultsBody(theme, l10n)
                    : _buildRecentBody(theme, l10n)),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentBody(AppThemeData theme, AppLocalizations l10n) {
    if (_recentSongs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: theme.playBg.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.graphic_eq_rounded,
                  size: 34,
                  color: theme.playBg,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.searchSongsTitle,
                style: TextStyle(
                  fontFamily: 'Fredoka',
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: theme.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.searchPromptHint,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: theme.textMuted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 14, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${l10n.recentlyPlayed} (${_recentSongs.length}/${StorageService.maxRecentSongs})',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                  color: theme.textMuted,
                ),
              ),
              TextButton(
                onPressed: () async {
                  Haptics.select();
                  await DownloadService.instance.clearRecentCache();
                  _refreshLists();
                },
                child: Text(
                  l10n.clearRecent,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: theme.playBg,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            itemCount: _recentSongs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final song = _recentSongs[index];
              final isSaved = _savedIds.contains(song.id);
              return _buildSongCard(
                theme,
                l10n,
                song,
                isSaved: isSaved,
                showCacheBadge: true,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSuggestionsList(AppThemeData theme) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      itemCount: _suggestions.length,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        color: theme.border.withValues(alpha: 0.35),
      ),
      itemBuilder: (context, index) {
        final suggestion = _suggestions[index];
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: Icon(Icons.search_rounded, color: theme.textMuted, size: 20),
          title: Text(
            suggestion,
            style: TextStyle(
              color: theme.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          trailing: Icon(
            Icons.north_west_rounded,
            color: theme.textMuted,
            size: 18,
          ),
          onTap: () {
            Haptics.select();
            _focusNode.unfocus();
            _runSearch(suggestion);
          },
        );
      },
    );
  }

  Widget _buildResultsBody(AppThemeData theme, AppLocalizations l10n) {
    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(
          color: theme.playBg,
          strokeWidth: 3,
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wifi_off_rounded, size: 48, color: theme.textMuted),
              const SizedBox(height: 14),
              Text(
                l10n.searchErrorTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Fredoka',
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: theme.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: theme.textMuted,
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: () {
                  Haptics.select();
                  _runSearch(_activeQuery);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.playBg,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  l10n.retry,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.music_off_rounded, size: 48, color: theme.textMuted),
              const SizedBox(height: 14),
              Text(
                l10n.searchEmptyTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Fredoka',
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: theme.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.searchEmptyHint,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: theme.textMuted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final showLoadMore = _continuation != null && _continuation!.isNotEmpty;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      itemCount: _results.length + (showLoadMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == _results.length) {
          return Padding(
            padding: const EdgeInsets.only(top: 6),
            child: OutlinedButton(
              onPressed: _isLoadingMore ? null : _loadMore,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                side: BorderSide(color: theme.border, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _isLoadingMore
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: theme.playBg,
                        strokeWidth: 2.2,
                      ),
                    )
                  : Text(
                      l10n.loadMore,
                      style: TextStyle(
                        color: theme.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
          );
        }

        final item = _results[index];
        final song = item.toSongItem();
        final isSaved = _savedIds.contains(song.id);
        return _buildSongCard(
          theme,
          l10n,
          song,
          isSaved: isSaved,
          isExplicit: item.isExplicit,
        );
      },
    );
  }

  Widget _buildSongCard(
    AppThemeData theme,
    AppLocalizations l10n,
    SongItem song, {
    required bool isSaved,
    bool isExplicit = false,
    bool showCacheBadge = false,
  }) {
    final duration = song.formattedDuration;
    final subParts = <String>[
      song.artist,
      if (song.album != null && song.album!.isNotEmpty) song.album!,
    ];

    return GestureDetector(
      onTap: () => _playSong(song),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: theme.border, width: 1.4),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 54,
                height: 54,
                child: song.thumbnailUrl != null
                    ? Image.network(
                        song.thumbnailUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _thumbPlaceholder(theme),
                        loadingBuilder: (_, child, progress) =>
                            progress == null ? child : _thumbPlaceholder(theme),
                      )
                    : _thumbPlaceholder(theme),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Fredoka',
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: theme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subParts.join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.textMuted,
                    ),
                  ),
                  if (duration.isNotEmpty || isExplicit || showCacheBadge) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (isExplicit)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: theme.surfaceVariant,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'E',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                color: theme.textSecondary,
                              ),
                            ),
                          ),
                        if (duration.isNotEmpty)
                          Text(
                            duration,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: theme.playBg,
                            ),
                          ),
                        if (showCacheBadge && song.isOnline) ...[
                          const SizedBox(width: 8),
                          ValueListenableBuilder<Set<String>>(
                            valueListenable:
                                DownloadService.instance.downloadedIds,
                            builder: (_, dl, _) {
                              final isDl = dl.contains(song.videoId);
                              return ValueListenableBuilder<Set<String>>(
                                valueListenable:
                                    DownloadService.instance.recentCachedIds,
                                builder: (_, cached, _) {
                                  final isCached =
                                      !isDl && cached.contains(song.videoId);
                                  if (!isDl && !isCached) {
                                    return const SizedBox.shrink();
                                  }
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: (isDl
                                              ? theme.playBg
                                              : const Color(0xFFF59E0B))
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      isDl
                                          ? l10n.offlineBadge
                                          : l10n.cachedBadge,
                                      style: TextStyle(
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w900,
                                        color: isDl
                                            ? theme.playBg
                                            : const Color(0xFFF59E0B),
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (song.isOnline) ...[
              ValueListenableBuilder<Map<String, double>>(
                valueListenable: DownloadService.instance.progress,
                builder: (_, progMap, _) {
                  final vid = song.videoId!;
                  final prog = progMap[vid];
                  return ValueListenableBuilder<Set<String>>(
                    valueListenable: DownloadService.instance.downloadedIds,
                    builder: (_, downloaded, _) {
                      final isDl = downloaded.contains(vid);
                      if (prog != null) {
                        return Padding(
                          padding: const EdgeInsets.all(10),
                          child: SizedBox(
                            width: 19,
                            height: 19,
                            child: CircularProgressIndicator(
                              value: prog > 0 ? prog : null,
                              color: theme.playBg,
                              strokeWidth: 2.3,
                            ),
                          ),
                        );
                      }
                      return IconButton(
                        tooltip: isDl ? l10n.downloaded : l10n.downloadSong,
                        icon: Icon(
                          isDl
                              ? Icons.offline_pin_rounded
                              : Icons.download_rounded,
                          color: isDl ? theme.playBg : theme.textMuted,
                          size: 21,
                        ),
                        onPressed: isDl ? null : () => _downloadSong(song),
                      );
                    },
                  );
                },
              ),
              IconButton(
                tooltip: isSaved ? l10n.removedFromLibrary : l10n.saveToLibrary,
                icon: Icon(
                  isSaved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_add_outlined,
                  color: isSaved ? theme.playBg : theme.textMuted,
                  size: 21,
                ),
                onPressed: () => _toggleSave(song),
              ),
            ],
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: theme.playBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 25,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumbPlaceholder(AppThemeData theme) {
    return Container(
      color: theme.surfaceVariant,
      child: Center(
        child: Icon(
          Icons.music_note_rounded,
          color: theme.textMuted,
          size: 24,
        ),
      ),
    );
  }
}
