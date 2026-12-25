import 'package:material_ui/material_ui.dart';
import '../l10n/app_localizations.dart';
import '../models/app_theme.dart';
import '../services/haptics.dart';
import '../services/storage_service.dart';
import '../services/usage_log_service.dart';
import 'calibration_screen.dart';

class SettingsScreen extends StatefulWidget {
  final AppThemeData appTheme;
  final ValueChanged<AppThemeId> onThemeChanged;
  final ValueChanged<Locale?> onLocaleChanged;

  const SettingsScreen({
    super.key,
    required this.appTheme,
    required this.onThemeChanged,
    required this.onLocaleChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late bool _hapticEnabled;
  late bool _allowMistakes;
  late bool _fastSpeed;
  late int _audioOffsetMs;
  late bool _usageLogEnabled;
  int _logBytes = 0;
  int _logEvents = 0;
  late AppThemeData _theme;
  late String? _localeCode;

  @override
  void initState() {
    super.initState();
    _hapticEnabled = StorageService.getHapticEnabled();
    _allowMistakes = StorageService.getAllowMistakes();
    _fastSpeed = StorageService.getFastSpeed();
    _audioOffsetMs = StorageService.getAudioOffsetMs();
    _usageLogEnabled = StorageService.getUsageLogEnabled();
    _theme = widget.appTheme;
    _localeCode = StorageService.getLocaleCode();
    _refreshLogStats();
  }

  Future<void> _refreshLogStats() async {
    final stats = await UsageLogService.instance.getStats();
    if (!mounted) return;
    setState(() {
      _logBytes = stats.bytes;
      _logEvents = stats.events;
    });
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.appTheme != widget.appTheme) {
      _theme = widget.appTheme;
    }
  }

  String _themeName(AppThemeId id, AppLocalizations l10n) {
    switch (id) {
      case AppThemeId.cyberpunk:
        return l10n.themeNameCyberpunk;
      case AppThemeId.synthwave:
        return l10n.themeNameSynthwave;
      case AppThemeId.retroArcade:
        return l10n.themeNameRetroArcade;
      case AppThemeId.aurora:
        return l10n.themeNameAurora;
      case AppThemeId.crimson:
        return l10n.themeNameCrimson;
      case AppThemeId.sakura:
        return l10n.themeNameSakura;
      case AppThemeId.amoled:
        return l10n.themeNameAmoled;
      case AppThemeId.clean:
        return l10n.themeNameClean;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = _theme;
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          l10n.settingsTitle,
          style: TextStyle(
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
            color: theme.appBarFg,
          ),
        ),
        centerTitle: true,
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                l10n.hapticsSection,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                  color: theme.textMuted,
                ),
              ),
            ),
            Material(
              color: theme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: theme.border, width: 1.8),
              ),
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                title: Text(
                  l10n.hapticFeedback,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: theme.textPrimary,
                  ),
                ),
                value: _hapticEnabled,
                activeThumbColor: theme.switchActiveColor,
                onChanged: (val) {
                  setState(() => _hapticEnabled = val);
                  StorageService.setHapticEnabled(val);
                },
              ),
            ),
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                l10n.gameplaySection,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                  color: theme.textMuted,
                ),
              ),
            ),
            Material(
              color: theme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: theme.border, width: 1.8),
              ),
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                title: Text(
                  l10n.allowMistakes,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: theme.textPrimary,
                  ),
                ),
                value: _allowMistakes,
                activeThumbColor: theme.switchActiveColor,
                onChanged: (val) {
                  setState(() => _allowMistakes = val);
                  StorageService.setAllowMistakes(val);
                },
              ),
            ),
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                l10n.speedSection,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                  color: theme.textMuted,
                ),
              ),
            ),
            Material(
              color: theme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: theme.border, width: 1.8),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _buildSpeedTile(
                    theme: theme,
                    title: l10n.speedNormal,
                    fastSpeed: false,
                  ),
                  Divider(height: 1, indent: 20, endIndent: 20, color: theme.border.withValues(alpha: 0.3)),
                  _buildSpeedTile(
                    theme: theme,
                    title: l10n.speedFast,
                    fastSpeed: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                l10n.syncSection,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                  color: theme.textMuted,
                ),
              ),
            ),
            Material(
              color: theme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: theme.border, width: 1.8),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          l10n.audioOffsetLabel,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: theme.textPrimary,
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            Haptics.select();
                            setState(() => _audioOffsetMs = 0);
                            StorageService.setAudioOffsetMs(0);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: theme.playBg.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${_audioOffsetMs >= 0 ? '+' : ''}${_audioOffsetMs}ms',
                              style: TextStyle(
                                color: theme.playBg,
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.audioOffsetHint,
                      style: TextStyle(
                        color: theme.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Slider(
                      value: _audioOffsetMs.toDouble(),
                      min: -300,
                      max: 300,
                      divisions: 120,
                      activeColor: theme.playBg,
                      inactiveColor: theme.surfaceVariant,
                      onChanged: (v) {
                        final rounded = v.round();
                        setState(() => _audioOffsetMs = rounded);
                        StorageService.setAudioOffsetMs(rounded);
                      },
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.bluetoothWarning,
                      style: TextStyle(
                        color: const Color(0xFFF59E0B),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        Haptics.select();
                        final updated = await Navigator.of(context).push<int>(
                          MaterialPageRoute(
                            builder: (_) => CalibrationScreen(appTheme: theme),
                          ),
                        );
                        if (updated != null && mounted) {
                          setState(() => _audioOffsetMs = updated);
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        side: BorderSide(color: theme.playBg, width: 1.4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: Icon(
                        Icons.touch_app_rounded,
                        size: 18,
                        color: theme.playBg,
                      ),
                      label: Text(
                        l10n.tapToCalibrate,
                        style: TextStyle(
                          color: theme.playBg,
                          fontWeight: FontWeight.w900,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                l10n.themeSection,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                  color: theme.textMuted,
                ),
              ),
            ),
            Material(
              color: theme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: theme.border, width: 1.8),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: AppThemes.all.map((t) {
                  final isSelected = t.id == theme.id;
                  final isLast = t.id == AppThemes.all.last.id;
                  return Column(
                    children: [
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 4,
                        ),
                        leading: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [t.tileColor, t.tileSecondaryColor],
                            ),
                            border: Border.all(
                              color: isSelected
                                  ? t.borderStrong
                                  : theme.border.withValues(alpha: 0.4),
                              width: 1.5,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              t.emoji,
                              style: const TextStyle(fontSize: 16),
                            ),
                          ),
                        ),
                        title: Text(
                          _themeName(t.id, l10n),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: theme.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          t.quirkLabel,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 11.5,
                            color: theme.textMuted,
                          ),
                        ),
                        trailing: isSelected
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: theme.switchActiveColor,
                                size: 24,
                              )
                            : null,
                        onTap: () {
                          Haptics.select();
                          StorageService.setThemeId(t.id.name);
                          setState(() {
                            _theme = t;
                          });
                          widget.onThemeChanged(t.id);
                        },
                      ),
                      if (!isLast)
                        Divider(
                          height: 1,
                          indent: 20,
                          endIndent: 20,
                          color: theme.border.withValues(alpha: 0.3),
                        ),
                    ],
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                l10n.languageSection,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                  color: theme.textMuted,
                ),
              ),
            ),
            Material(
              color: theme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: theme.border, width: 1.8),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _buildLanguageTile(
                    theme: theme,
                    title: l10n.systemDefault,
                    localeCode: null,
                  ),
                  Divider(height: 1, indent: 20, endIndent: 20, color: theme.border.withValues(alpha: 0.3)),
                  _buildLanguageTile(
                    theme: theme,
                    title: l10n.langEnglish,
                    localeCode: 'en',
                  ),
                  Divider(height: 1, indent: 20, endIndent: 20, color: theme.border.withValues(alpha: 0.3)),
                  _buildLanguageTile(
                    theme: theme,
                    title: l10n.langItalian,
                    localeCode: 'it',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                l10n.diagnosticsSection,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                  color: theme.textMuted,
                ),
              ),
            ),
            Material(
              color: theme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: theme.border, width: 1.8),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    title: Text(
                      l10n.usageLogToggle,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: theme.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      l10n.usageLogHint(
                        _logEvents,
                        (_logBytes / 1024).toStringAsFixed(1),
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.textMuted,
                      ),
                    ),
                    value: _usageLogEnabled,
                    activeThumbColor: theme.switchActiveColor,
                    onChanged: (val) {
                      setState(() => _usageLogEnabled = val);
                      StorageService.setUsageLogEnabled(val);
                    },
                  ),
                  if (_logEvents > 0) ...[
                    Divider(
                      height: 1,
                      indent: 20,
                      endIndent: 20,
                      color: theme.border.withValues(alpha: 0.3),
                    ),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                      leading: Icon(
                        Icons.delete_sweep_rounded,
                        color: theme.textMuted,
                        size: 20,
                      ),
                      title: Text(
                        l10n.clearUsageLog,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: theme.textSecondary,
                        ),
                      ),
                      onTap: () async {
                        Haptics.select();
                        await UsageLogService.instance.clearLog();
                        await _refreshLogStats();
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 32),
            OutlinedButton(
              onPressed: () {
                Haptics.select();
                _showResetDialog(context, theme, l10n);
              },
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                side: const BorderSide(color: Color(0xFFEF4444), width: 1.8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(
                l10n.resetHighScores,
                style: const TextStyle(
                  color: Color(0xFFEF4444),
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpeedTile({
    required AppThemeData theme,
    required String title,
    required bool fastSpeed,
  }) {
    final isSelected = _fastSpeed == fastSpeed;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 16,
          color: theme.textPrimary,
        ),
      ),
      trailing: isSelected
          ? Icon(Icons.check_circle_rounded, color: theme.switchActiveColor, size: 24)
          : null,
      onTap: () {
        Haptics.select();
        setState(() {
          _fastSpeed = fastSpeed;
        });
        StorageService.setFastSpeed(fastSpeed);
      },
    );
  }

  Widget _buildLanguageTile({
    required AppThemeData theme,
    required String title,
    required String? localeCode,
  }) {
    final isSelected = _localeCode == localeCode;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 16,
          color: theme.textPrimary,
        ),
      ),
      trailing: isSelected
          ? Icon(Icons.check_circle_rounded, color: theme.switchActiveColor, size: 24)
          : null,
      onTap: () {
        Haptics.select();
        setState(() {
          _localeCode = localeCode;
        });
        StorageService.setLocaleCode(localeCode);
        widget.onLocaleChanged(localeCode == null ? null : Locale(localeCode));
      },
    );
  }

  void _showResetDialog(BuildContext context, AppThemeData theme, AppLocalizations l10n) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: theme.dialogBg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text(
            l10n.resetScoresTitle,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: theme.textPrimary,
            ),
          ),
          content: Text(
            l10n.resetScoresMessage,
            style: TextStyle(color: theme.textSecondary, fontWeight: FontWeight.w600),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                l10n.cancel,
                style: TextStyle(color: theme.textMuted, fontWeight: FontWeight.w800),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                await StorageService.resetHighScores();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(l10n.reset, style: const TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        );
      },
    );
  }
}
