import 'package:material_ui/material_ui.dart';

enum AppThemeId {
  cyberpunk,
  synthwave,
  retroArcade,
  aurora,
  crimson,
  sakura,
  amoled,
  clean,
}

/// Unique live visual effect rendered inside the game canvas for each theme.
enum ThemeQuirk {
  neonScanlines,
  synthGrid,
  pixelArcade,
  auroraFlow,
  magmaEmbers,
  sakuraPetals,
  amoledRipples,
  studioClean,
}

class AppThemeData {
  final AppThemeId id;
  final String emoji;
  final String quirkLabel;
  final ThemeQuirk quirk;
  final Color background;
  final Color backgroundAccent;
  final Color surface;
  final Color surfaceVariant;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color appBarBg;
  final Color appBarFg;
  final Color playBg;
  final Color playBorder;
  final Color playShadow;
  final Color songsBg;
  final Color songsBorder;
  final Color songsShadow;
  final Color settingsBg;
  final Color settingsBorder;
  final Color settingsShadow;
  final Color tileColor;
  final Color tileSecondaryColor;
  final Color tileBorder;
  final Color tileHitColor;
  final Color tileTailColor;
  final Color particleColor;
  final Color cardBg;
  final Color dialogBg;
  final Color switchActiveColor;

  const AppThemeData({
    required this.id,
    required this.emoji,
    required this.quirkLabel,
    required this.quirk,
    required this.background,
    required this.backgroundAccent,
    required this.surface,
    required this.surfaceVariant,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.appBarBg,
    required this.appBarFg,
    required this.playBg,
    required this.playBorder,
    required this.playShadow,
    required this.songsBg,
    required this.songsBorder,
    required this.songsShadow,
    required this.settingsBg,
    required this.settingsBorder,
    required this.settingsShadow,
    required this.tileColor,
    required this.tileSecondaryColor,
    required this.tileBorder,
    required this.tileHitColor,
    required this.tileTailColor,
    required this.particleColor,
    required this.cardBg,
    required this.dialogBg,
    required this.switchActiveColor,
  });

  ThemeData toMaterialTheme() {
    final isDark = background.computeLuminance() < 0.35;
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Fredoka',
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme(
        brightness: isDark ? Brightness.dark : Brightness.light,
        primary: playBg,
        onPrimary: Colors.white,
        secondary: songsBg,
        onSecondary: Colors.white,
        surface: surface,
        onSurface: textPrimary,
        error: const Color(0xFFEF4444),
        onError: Colors.white,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: appBarFg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: appBarFg,
          fontFamily: 'Fredoka',
          fontWeight: FontWeight.w900,
          fontSize: 20,
          letterSpacing: 1.2,
        ),
      ),
      cardTheme: CardThemeData(color: cardBg),
    );
  }
}

class AppThemes {
  static const cyberpunk = AppThemeData(
    id: AppThemeId.cyberpunk,
    emoji: '⚡',
    quirkLabel: 'Neon glow & scanlines',
    quirk: ThemeQuirk.neonScanlines,
    background: Color(0xFF070614),
    backgroundAccent: Color(0xFF170B2D),
    surface: Color(0xFF100E24),
    surfaceVariant: Color(0xFF1C173B),
    border: Color(0xFF2D255C),
    borderStrong: Color(0xFF00F0FF),
    textPrimary: Color(0xFFF3F4FF),
    textSecondary: Color(0xFFC4B5FD),
    textMuted: Color(0xFF7C73A8),
    appBarBg: Color(0xFF070614),
    appBarFg: Color(0xFFF3F4FF),
    playBg: Color(0xFF00D4FF),
    playBorder: Color(0xFF0099CC),
    playShadow: Color(0xFF006688),
    songsBg: Color(0xFFFF2E97),
    songsBorder: Color(0xFFC7156F),
    songsShadow: Color(0xFF880D4A),
    settingsBg: Color(0xFF8B5CF6),
    settingsBorder: Color(0xFF6D28D9),
    settingsShadow: Color(0xFF4C1D95),
    tileColor: Color(0xFF00E5FF),
    tileSecondaryColor: Color(0xFFFF2E97),
    tileBorder: Color(0xFF9DF8FF),
    tileHitColor: Color(0xFFFF2E97),
    tileTailColor: Color(0xFF3B1D66),
    particleColor: Color(0xFF00F0FF),
    cardBg: Color(0xFF110E26),
    dialogBg: Color(0xFF141130),
    switchActiveColor: Color(0xFF00E5FF),
  );

  static const synthwave = AppThemeData(
    id: AppThemeId.synthwave,
    emoji: '🌆',
    quirkLabel: 'Scrolling horizon grid',
    quirk: ThemeQuirk.synthGrid,
    background: Color(0xFF140524),
    backgroundAccent: Color(0xFF360B3B),
    surface: Color(0xFF1F0A33),
    surfaceVariant: Color(0xFF32124D),
    border: Color(0xFF562375),
    borderStrong: Color(0xFFFF6B9D),
    textPrimary: Color(0xFFFFF0F7),
    textSecondary: Color(0xFFF9A8D4),
    textMuted: Color(0xFFC084FC),
    appBarBg: Color(0xFF140524),
    appBarFg: Color(0xFFFFF0F7),
    playBg: Color(0xFFFF5E7E),
    playBorder: Color(0xFFCC2B5E),
    playShadow: Color(0xFF7A183B),
    songsBg: Color(0xFFFFA931),
    songsBorder: Color(0xFFD97706),
    songsShadow: Color(0xFF92400E),
    settingsBg: Color(0xFFA855F7),
    settingsBorder: Color(0xFF7E22CE),
    settingsShadow: Color(0xFF581C87),
    tileColor: Color(0xFFFF6B6B),
    tileSecondaryColor: Color(0xFF9B5DE5),
    tileBorder: Color(0xFFFFD166),
    tileHitColor: Color(0xFFFFD166),
    tileTailColor: Color(0xFF6B21A8),
    particleColor: Color(0xFFFFB703),
    cardBg: Color(0xFF1E0930),
    dialogBg: Color(0xFF240B3B),
    switchActiveColor: Color(0xFFFF5E7E),
  );

  static const retroArcade = AppThemeData(
    id: AppThemeId.retroArcade,
    emoji: '🕹️',
    quirkLabel: 'Pixel blocks & CRT bursts',
    quirk: ThemeQuirk.pixelArcade,
    background: Color(0xFF0B1026),
    backgroundAccent: Color(0xFF132043),
    surface: Color(0xFF101836),
    surfaceVariant: Color(0xFF1C2B57),
    border: Color(0xFF2D4682),
    borderStrong: Color(0xFF39FF14),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFF93C5FD),
    textMuted: Color(0xFF64748B),
    appBarBg: Color(0xFF0B1026),
    appBarFg: Color(0xFFF8FAFC),
    playBg: Color(0xFF22E55E),
    playBorder: Color(0xFF15803D),
    playShadow: Color(0xFF0F5132),
    songsBg: Color(0xFFFACC15),
    songsBorder: Color(0xFFCA8A04),
    songsShadow: Color(0xFF854D0E),
    settingsBg: Color(0xFF38BDF8),
    settingsBorder: Color(0xFF0284C7),
    settingsShadow: Color(0xFF075985),
    tileColor: Color(0xFFFACC15),
    tileSecondaryColor: Color(0xFF22E55E),
    tileBorder: Color(0xFFFFFFFF),
    tileHitColor: Color(0xFF39FF14),
    tileTailColor: Color(0xFF1E40AF),
    particleColor: Color(0xFFFACC15),
    cardBg: Color(0xFF111B3D),
    dialogBg: Color(0xFF131F47),
    switchActiveColor: Color(0xFF22E55E),
  );

  static const aurora = AppThemeData(
    id: AppThemeId.aurora,
    emoji: '🌌',
    quirkLabel: 'Flowing aurora ribbons',
    quirk: ThemeQuirk.auroraFlow,
    background: Color(0xFF04141D),
    backgroundAccent: Color(0xFF0B2F3A),
    surface: Color(0xFF08202B),
    surfaceVariant: Color(0xFF103340),
    border: Color(0xFF1D5263),
    borderStrong: Color(0xFF2DD4BF),
    textPrimary: Color(0xFFECFDF5),
    textSecondary: Color(0xFF99F6E4),
    textMuted: Color(0xFF5EEAD4),
    appBarBg: Color(0xFF04141D),
    appBarFg: Color(0xFFECFDF5),
    playBg: Color(0xFF10B981),
    playBorder: Color(0xFF047857),
    playShadow: Color(0xFF064E3B),
    songsBg: Color(0xFF06B6D4),
    songsBorder: Color(0xFF0E7490),
    songsShadow: Color(0xFF155E75),
    settingsBg: Color(0xFF6366F1),
    settingsBorder: Color(0xFF4338CA),
    settingsShadow: Color(0xFF312E81),
    tileColor: Color(0xFF2DD4BF),
    tileSecondaryColor: Color(0xFF34D399),
    tileBorder: Color(0xFFCCFBF1),
    tileHitColor: Color(0xFFA7F3D0),
    tileTailColor: Color(0xFF0F766E),
    particleColor: Color(0xFF5EEAD4),
    cardBg: Color(0xFF09222E),
    dialogBg: Color(0xFF0C2A38),
    switchActiveColor: Color(0xFF2DD4BF),
  );

  static const crimson = AppThemeData(
    id: AppThemeId.crimson,
    emoji: '🔥',
    quirkLabel: 'Rising embers & heat pulse',
    quirk: ThemeQuirk.magmaEmbers,
    background: Color(0xFF140505),
    backgroundAccent: Color(0xFF330C06),
    surface: Color(0xFF210907),
    surfaceVariant: Color(0xFF36120B),
    border: Color(0xFF632114),
    borderStrong: Color(0xFFFF6B35),
    textPrimary: Color(0xFFFFF5EB),
    textSecondary: Color(0xFFFDBA74),
    textMuted: Color(0xFFEA8855),
    appBarBg: Color(0xFF140505),
    appBarFg: Color(0xFFFFF5EB),
    playBg: Color(0xFFFF5722),
    playBorder: Color(0xFFC62828),
    playShadow: Color(0xFF7F1D1D),
    songsBg: Color(0xFFF59E0B),
    songsBorder: Color(0xFFB45309),
    songsShadow: Color(0xFF78350F),
    settingsBg: Color(0xFFEF4444),
    settingsBorder: Color(0xFFB91C1C),
    settingsShadow: Color(0xFF7F1D1D),
    tileColor: Color(0xFFFF6B35),
    tileSecondaryColor: Color(0xFFEF4444),
    tileBorder: Color(0xFFFDE68A),
    tileHitColor: Color(0xFFFBBF24),
    tileTailColor: Color(0xFF9A3412),
    particleColor: Color(0xFFFF9F1C),
    cardBg: Color(0xFF210A07),
    dialogBg: Color(0xFF290C08),
    switchActiveColor: Color(0xFFFF6B35),
  );

  static const sakura = AppThemeData(
    id: AppThemeId.sakura,
    emoji: '🌸',
    quirkLabel: 'Drifting blossom petals',
    quirk: ThemeQuirk.sakuraPetals,
    background: Color(0xFF1D0F1C),
    backgroundAccent: Color(0xFF351933),
    surface: Color(0xFF281526),
    surfaceVariant: Color(0xFF3E223B),
    border: Color(0xFF6B3B66),
    borderStrong: Color(0xFFF9A8D4),
    textPrimary: Color(0xFFFFF1F5),
    textSecondary: Color(0xFFFBCFE8),
    textMuted: Color(0xFFD98CB3),
    appBarBg: Color(0xFF1D0F1C),
    appBarFg: Color(0xFFFFF1F5),
    playBg: Color(0xFFF472B6),
    playBorder: Color(0xFFDB2777),
    playShadow: Color(0xFF9D174D),
    songsBg: Color(0xFFFBBF24),
    songsBorder: Color(0xFFD97706),
    songsShadow: Color(0xFF92400E),
    settingsBg: Color(0xFFC084FC),
    settingsBorder: Color(0xFF9333EA),
    settingsShadow: Color(0xFF6B21A8),
    tileColor: Color(0xFFF9A8D4),
    tileSecondaryColor: Color(0xFFF472B6),
    tileBorder: Color(0xFFFFF1F5),
    tileHitColor: Color(0xFFFDE68A),
    tileTailColor: Color(0xFF831843),
    particleColor: Color(0xFFFBCFE8),
    cardBg: Color(0xFF2A1628),
    dialogBg: Color(0xFF331A30),
    switchActiveColor: Color(0xFFF472B6),
  );

  static const amoled = AppThemeData(
    id: AppThemeId.amoled,
    emoji: '🖤',
    quirkLabel: 'Prism shockwave ripples',
    quirk: ThemeQuirk.amoledRipples,
    background: Color(0xFF000000),
    backgroundAccent: Color(0xFF090B14),
    surface: Color(0xFF0A0A0D),
    surfaceVariant: Color(0xFF17171C),
    border: Color(0xFF27272E),
    borderStrong: Color(0xFF3B82F6),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFA1A1AA),
    textMuted: Color(0xFF71717A),
    appBarBg: Color(0xFF000000),
    appBarFg: Color(0xFFFFFFFF),
    playBg: Color(0xFF10B981),
    playBorder: Color(0xFF059669),
    playShadow: Color(0xFF047857),
    songsBg: Color(0xFF3B82F6),
    songsBorder: Color(0xFF2563EB),
    songsShadow: Color(0xFF1D4ED8),
    settingsBg: Color(0xFFA855F7),
    settingsBorder: Color(0xFF9333EA),
    settingsShadow: Color(0xFF7E22CE),
    tileColor: Color(0xFF3B82F6),
    tileSecondaryColor: Color(0xFF10B981),
    tileBorder: Color(0xFF93C5FD),
    tileHitColor: Color(0xFF10B981),
    tileTailColor: Color(0xFF1E3A8A),
    particleColor: Color(0xFF60A5FA),
    cardBg: Color(0xFF0C0C10),
    dialogBg: Color(0xFF111116),
    switchActiveColor: Color(0xFF10B981),
  );

  static const clean = AppThemeData(
    id: AppThemeId.clean,
    emoji: '🎹',
    quirkLabel: 'Piano-key studio depth',
    quirk: ThemeQuirk.studioClean,
    background: Color(0xFFF4F6FA),
    backgroundAccent: Color(0xFFE6ECF5),
    surface: Color(0xFFFFFFFF),
    surfaceVariant: Color(0xFFE2E8F0),
    border: Color(0xFFCBD5E1),
    borderStrong: Color(0xFF334155),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textMuted: Color(0xFF64748B),
    appBarBg: Color(0xFFF4F6FA),
    appBarFg: Color(0xFF0F172A),
    playBg: Color(0xFF0EA5E9),
    playBorder: Color(0xFF0284C7),
    playShadow: Color(0xFF0369A1),
    songsBg: Color(0xFF10B981),
    songsBorder: Color(0xFF047857),
    songsShadow: Color(0xFF065F46),
    settingsBg: Color(0xFF6366F1),
    settingsBorder: Color(0xFF4338CA),
    settingsShadow: Color(0xFF312E81),
    tileColor: Color(0xFF0F172A),
    tileSecondaryColor: Color(0xFF1E293B),
    tileBorder: Color(0xFF38BDF8),
    tileHitColor: Color(0xFF10B981),
    tileTailColor: Color(0xFF334155),
    particleColor: Color(0xFF0EA5E9),
    cardBg: Color(0xFFFFFFFF),
    dialogBg: Color(0xFFFFFFFF),
    switchActiveColor: Color(0xFF0EA5E9),
  );

  static const all = [
    cyberpunk,
    synthwave,
    retroArcade,
    aurora,
    crimson,
    sakura,
    amoled,
    clean,
  ];

  static AppThemeData fromId(AppThemeId id) {
    return all.firstWhere((t) => t.id == id, orElse: () => cyberpunk);
  }

  static AppThemeData fromName(String name) {
    switch (name) {
      case 'dark':
        return cyberpunk;
      case 'forest':
        return aurora;
      case 'ocean':
        return synthwave;
      case 'sunset':
        return crimson;
    }
    return all.firstWhere((t) => t.id.name == name, orElse: () => cyberpunk);
  }
}
