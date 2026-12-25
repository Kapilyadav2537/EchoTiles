import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/app_theme.dart';
import '../models/game_models.dart';
import '../services/background_song_service.dart';
import '../services/haptics.dart';

/// Floating live mini-bar docked above the bottom navigation bar showing
/// background song downloads & MIR beat analysis progress so users can keep
/// browsing, searching, or playing other songs while tracks prepare.
class BackgroundJobBar extends StatelessWidget {
  final AppThemeData theme;
  final ValueChanged<SongItem> onOpenSong;

  const BackgroundJobBar({
    super.key,
    required this.theme,
    required this.onOpenSong,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ValueListenableBuilder<Map<String, SongJob>>(
      valueListenable: BackgroundSongService.instance.jobs,
      builder: (_, _, _) {
        final service = BackgroundSongService.instance;
        final job = service.bannerJob;
        if (job == null) return const SizedBox.shrink();

        final activeCount = service.activeJobCount;
        final extraQueued = activeCount > 1 ? activeCount - 1 : 0;
        final isReady = job.stage == SongJobStage.ready;
        final isFailed = job.stage == SongJobStage.failed;
        final accent = isFailed
            ? const Color(0xFFEF4444)
            : (isReady ? const Color(0xFF22C55E) : theme.playBg);

        return Material(
          color: theme.dialogBg,
          child: InkWell(
            onTap: () {
              Haptics.select();
              if (isReady) {
                service.dismissBanner(job.song.id);
              }
              onOpenSong(job.song);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (job.isActive)
                  LinearProgressIndicator(
                    value: job.stage == SongJobStage.analyzing ||
                            job.stage == SongJobStage.queued
                        ? null
                        : job.progress.clamp(0.02, 1.0),
                    minHeight: 2.5,
                    backgroundColor: theme.surfaceVariant,
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                  )
                else
                  Container(height: 2.0, color: accent),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 34,
                          height: 34,
                          child: job.song.thumbnailUrl != null
                              ? Image.network(
                                  job.song.thumbnailUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      _iconBox(accent, isReady, isFailed),
                                )
                              : _iconBox(accent, isReady, isFailed),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    job.song.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Fredoka',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      color: theme.textPrimary,
                                    ),
                                  ),
                                ),
                                if (extraQueued > 0) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '+$extraQueued',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                        color: accent,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              isReady ? l10n.bgReadyToPlay : job.statusLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isReady || isFailed
                                    ? accent
                                    : theme.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isReady)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          margin: const EdgeInsets.only(right: 4),
                          decoration: BoxDecoration(
                            color: accent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'PLAY',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      if (!job.isActive)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: theme.textMuted,
                          ),
                          onPressed: () {
                            Haptics.select();
                            service.dismissBanner(job.song.id);
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _iconBox(Color accent, bool isReady, bool isFailed) {
    return Container(
      color: accent.withValues(alpha: 0.18),
      child: Icon(
        isFailed
            ? Icons.error_outline_rounded
            : (isReady ? Icons.check_circle_rounded : Icons.downloading_rounded),
        color: accent,
        size: 18,
      ),
    );
  }
}
