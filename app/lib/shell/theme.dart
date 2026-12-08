// Design tokens — the single source of truth for the UI and future custom skins.
//
// Every screen reads colors, spacing, and typography exclusively from [Tokens].
// Scale: 8pt base grid.
import 'package:flutter/material.dart';

/// Cross-platform monospace font stack for logs and tabular diagnostics.
const List<String> monospaceFontFallback = [
  'JetBrains Mono',
  'Cascadia Code',
  'SF Mono',
  'Consolas',
  'Menlo',
  'monospace',
];

/// Token set for one theme/skin.
@immutable
class Tokens {
  final String mode;
  // Surfaces (cards are the brightest layer in both modes).
  final Color bg;
  final Color surface;
  final Color card;
  final Color overlay;
  final Color border;
  // Text.
  final Color text;
  final Color muted;
  final Color faint;
  // Accent + semantics.
  final Color accent;
  final Color accentText;
  final Color green;
  final Color yellow;
  final Color red;
  final Color orange;
  final Color purple;
  // Geometry.
  final double radiusSm;
  final double radiusMd;
  final double radiusLg;
  final double pad;
  final double gap;
  final double railWidth;
  // Type scale.
  final double fsTitle;
  final double fsSection;
  final double fsBody;
  final double fsSmall;
  final double fsTiny;

  const Tokens({
    required this.mode,
    required this.bg,
    required this.surface,
    required this.card,
    required this.overlay,
    required this.border,
    required this.text,
    required this.muted,
    required this.faint,
    required this.accent,
    required this.accentText,
    required this.green,
    required this.yellow,
    required this.red,
    required this.orange,
    required this.purple,
    this.radiusSm = 8,
    this.radiusMd = 12,
    this.radiusLg = 16,
    this.pad = 16,
    this.gap = 12,
    this.railWidth = 200,
    this.fsTitle = 22,
    this.fsSection = 15,
    this.fsBody = 13.5,
    this.fsSmall = 12,
    this.fsTiny = 11,
  });

  /// The dark set (theme.py `DARK`).
  factory Tokens.dark() => darkTokens;

  /// The light set (theme.py `LIGHT`).
  factory Tokens.light() => lightTokens;

  /// The set for [brightness].
  factory Tokens.of(Brightness brightness) =>
      brightness == Brightness.light ? lightTokens : darkTokens;

  Brightness get brightness =>
      mode == 'light' ? Brightness.light : Brightness.dark;

  bool get isDark => brightness == Brightness.dark;

  /// Returns a copy of this token set with the given fields replaced.
  /// Port of Python's `dataclasses.replace(tok, ...)`.
  Tokens copyWith({
    String? mode,
    Color? bg,
    Color? surface,
    Color? card,
    Color? overlay,
    Color? border,
    Color? text,
    Color? muted,
    Color? faint,
    Color? accent,
    Color? accentText,
    Color? green,
    Color? yellow,
    Color? red,
    Color? orange,
    Color? purple,
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? pad,
    double? gap,
    double? railWidth,
    double? fsTitle,
    double? fsSection,
    double? fsBody,
    double? fsSmall,
    double? fsTiny,
  }) =>
      Tokens(
        mode: mode ?? this.mode,
        bg: bg ?? this.bg,
        surface: surface ?? this.surface,
        card: card ?? this.card,
        overlay: overlay ?? this.overlay,
        border: border ?? this.border,
        text: text ?? this.text,
        muted: muted ?? this.muted,
        faint: faint ?? this.faint,
        accent: accent ?? this.accent,
        accentText: accentText ?? this.accentText,
        green: green ?? this.green,
        yellow: yellow ?? this.yellow,
        red: red ?? this.red,
        orange: orange ?? this.orange,
        purple: purple ?? this.purple,
        radiusSm: radiusSm ?? this.radiusSm,
        radiusMd: radiusMd ?? this.radiusMd,
        radiusLg: radiusLg ?? this.radiusLg,
        pad: pad ?? this.pad,
        gap: gap ?? this.gap,
        railWidth: railWidth ?? this.railWidth,
        fsTitle: fsTitle ?? this.fsTitle,
        fsSection: fsSection ?? this.fsSection,
        fsBody: fsBody ?? this.fsBody,
        fsSmall: fsSmall ?? this.fsSmall,
        fsTiny: fsTiny ?? this.fsTiny,
      );

  static ThemeData? _darkDefaultTheme;
  static ThemeData? _lightDefaultTheme;
  static final Map<(Tokens, String?), ThemeData> _themeCache = {};

  /// Returns a cached Material [ThemeData] for this token set so repeated
  /// builds preserve value/identity equality and avoid resetting [AnimatedTheme].
  ThemeData toThemeData({String? fontFamily}) {
    if (fontFamily == null) {
      if (identical(this, darkTokens)) {
        return _darkDefaultTheme ??= _buildThemeData(null);
      }
      if (identical(this, lightTokens)) {
        return _lightDefaultTheme ??= _buildThemeData(null);
      }
    }
    final key = (this, fontFamily);
    final cached = _themeCache[key];
    if (cached != null) return cached;
    if (_themeCache.length >= 16) {
      _themeCache.remove(_themeCache.keys.first);
    }
    return _themeCache[key] = _buildThemeData(fontFamily);
  }

  ThemeData _buildThemeData(String? fontFamily) {
    final scheme = ColorScheme(
      brightness: mode == 'light' ? Brightness.light : Brightness.dark,
      primary: accent,
      onPrimary: accentText,
      secondary: accent,
      onSecondary: accentText,
      error: red,
      onError: mode == 'light' ? const Color(0xFFFFFFFF) : const Color(0xFF0F1115),
      surface: surface,
      onSurface: text,
      surfaceContainerHighest: card,
      outline: border,
    );
    return ThemeData(
      fontFamily: fontFamily,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      cardColor: card,
      dividerColor: border,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: text,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: surface,
        indicatorColor: accent.withValues(alpha: 0.2),
        selectedIconTheme: IconThemeData(color: text),
        unselectedIconTheme: IconThemeData(color: muted),
        selectedLabelTextStyle:
            TextStyle(fontFamily: fontFamily, color: text, fontSize: fsSmall),
        unselectedLabelTextStyle:
            TextStyle(fontFamily: fontFamily, color: muted, fontSize: fsSmall),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: accent.withValues(alpha: 0.24),
        // Without these the selected icon falls back to the scheme's
        // near-black "on" color and disappears on the dark bar.
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? accent : muted)),
        labelTextStyle: WidgetStateProperty.resolveWith((s) {
          final selected = s.contains(WidgetState.selected);
          return TextStyle(
              fontFamily: fontFamily,
              fontSize: fsSmall,
              color: selected ? accent : muted,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400);
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: overlay,
        contentTextStyle: TextStyle(color: text),
      ),
      dialogTheme: DialogThemeData(backgroundColor: card),
      // Flat tonal cards, crisp inputs, modern rounded controls.
      dividerTheme: DividerThemeData(color: border, space: 1, thickness: 1),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        isDense: false,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
        labelStyle: TextStyle(fontFamily: fontFamily, color: muted, fontSize: fsBody),
        hintStyle: TextStyle(fontFamily: fontFamily, color: faint, fontSize: fsBody),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: accentText,
          disabledBackgroundColor: overlay,
          disabledForegroundColor: faint,
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          textStyle: TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w600),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: accentText,
          disabledBackgroundColor: overlay,
          disabledForegroundColor: faint,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          textStyle: TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          disabledForegroundColor: faint,
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          textStyle: TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((s) =>
              s.contains(WidgetState.selected)
                  ? accent.withValues(alpha: 0.18)
                  : Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith((s) =>
              s.contains(WidgetState.selected) ? text : muted),
          side: WidgetStatePropertyAll(BorderSide(color: border)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          textStyle: WidgetStatePropertyAll(
              TextStyle(fontFamily: fontFamily, fontSize: fsSmall, fontWeight: FontWeight.w500)),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? accentText : muted),
        trackColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? accent : overlay),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? accent : border),
      ),
      textTheme: TextTheme(
        headlineSmall: TextStyle(
            color: text, fontSize: fsTitle, fontWeight: FontWeight.w700, height: 1.25, letterSpacing: -0.3),
        titleMedium: TextStyle(
            color: text, fontSize: fsSection, fontWeight: FontWeight.w600, height: 1.3),
        bodyMedium: TextStyle(color: text, fontSize: fsBody, height: 1.4),
        bodySmall: TextStyle(color: muted, fontSize: fsSmall, height: 1.35),
        labelSmall: TextStyle(color: faint, fontSize: fsTiny, height: 1.3),
      ),
      useMaterial3: true,
    );
  }
}

/// Default dark palette.
const Tokens darkTokens = Tokens(
  mode: 'dark',
  bg: Color(0xFF0C0E13),
  surface: Color(0xFF13161D),
  card: Color(0xFF191D26),
  overlay: Color(0xFF242A36),
  border: Color(0xFF272E3B),
  text: Color(0xFFECEFF4),
  muted: Color(0xFFA6AEBE),
  faint: Color(0xFF7D8699),
  accent: Color(0xFF6EA0F7),
  accentText: Color(0xFF0B0E14),
  green: Color(0xFF5EC987),
  yellow: Color(0xFFEBC365),
  red: Color(0xFFF07080),
  orange: Color(0xFFF2A65A),
  purple: Color(0xFFB592F5),
);

/// Default light palette.
const Tokens lightTokens = Tokens(
  mode: 'light',
  bg: Color(0xFFF4F6FA),
  surface: Color(0xFFFAFBFD),
  card: Color(0xFFFFFFFF),
  overlay: Color(0xFFE7ECF4),
  border: Color(0xFFD8E0EC),
  text: Color(0xFF111827),
  muted: Color(0xFF4B5565),
  // faint / yellow / orange keep 4.5:1 (WCAG AA) on every light surface.
  faint: Color(0xFF5E6A7D),
  accent: Color(0xFF2559D9),
  accentText: Color(0xFFFFFFFF),
  green: Color(0xFF16794B),
  yellow: Color(0xFF8F5A07),
  red: Color(0xFFC82841),
  orange: Color(0xFFAD4A0A),
  purple: Color(0xFF7335CC),
);

/// Descriptor for one registered app skin (built-in or supporter-unlocked).
@immutable
class AppSkin {
  final String id;
  final Tokens tokens;
  final bool supporterOnly;

  const AppSkin({
    required this.id,
    required this.tokens,
    this.supporterOnly = false,
  });
}

/// Built-in skins; supporter skins can be appended here without touching views.
const List<AppSkin> builtInSkins = [
  AppSkin(id: 'dark', tokens: darkTokens),
  AppSkin(id: 'light', tokens: lightTokens),
];

/// Built-in theme presets keyed by skin id.
final Map<String, Tokens> themePresets = {
  for (final s in builtInSkins) s.id: s.tokens,
};

/// Resolves a skin id to its [Tokens], falling back to [darkTokens].
Tokens skinTokensFor(String? id) {
  final key = (id ?? 'dark').trim().toLowerCase();
  return themePresets[key] ?? darkTokens;
}

/// `'light'` only for exactly `"light"` (case-insensitive); else `'dark'`.
/// Port of `normalize_mode()`.
String normalizeMode(String? mode) =>
    (mode ?? 'dark').toLowerCase() == 'light' ? 'light' : 'dark';

/// Active token set for [mode]. Port of `tokens()`.
Tokens tokensFor(String? mode) =>
    normalizeMode(mode) == 'light' ? lightTokens : darkTokens;

/// Semantic color for absence/status states. Port of `status_color()`.
Color statusColor(String status, Tokens tok) {
  switch (status) {
    case 'ok':
      return tok.green;
    case 'warning':
      return tok.yellow;
    case 'critical':
      return tok.red;
    case 'late':
      return tok.orange;
    case 'cancelled':
      return tok.muted;
    case 'pending':
      return tok.yellow;
    case 'sent':
      return tok.green;
    case 'failed':
      return tok.red;
    default:
      return tok.muted;
  }
}
