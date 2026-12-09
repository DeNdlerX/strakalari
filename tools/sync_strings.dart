// Generates `app/lib/l10n/strings.dart` from `app/lib/l10n/app_cs.arb` and
// `app/lib/l10n/app_en.arb`, keeping the ARB files as the single source of truth.
//
// Run from the repository root:
//   dart run tools/sync_strings.dart
import 'dart:convert';
import 'dart:io';

String _dartString(String value) {
  final escaped = value
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll(r'$', r'\$')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r')
      .replaceAll('\t', r'\t');
  return '"$escaped"';
}

Map<String, String> _readArb(String path) {
  final raw = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  final entries = <String, String>{};
  for (final e in raw.entries) {
    if (e.key.startsWith('@')) continue;
    entries[e.key] = '${e.value}';
  }
  return entries;
}

const Map<String, String> _mobileCs = {
  'ai_key_steps':
      'Zdarma a bez karty: otevřete Google AI Studio, klikněte na Create API key a klíč vložte sem. Ukládá se šifrovaně v tomto telefonu.',
  'auto_confirm_excuse':
      'Strakaláři budou při každé obnově automaticky odesílat omluvenky pod vaším účtem v Bakalářích bez ptaní.',
  'auto_confirm_lunch':
      'Strakaláři budou při každé obnově automaticky objednávat a odhlašovat obědy ve Stravě bez ptaní.',
  'auto_confirm_unorder_all':
      'Strakaláři budou při každé obnově automaticky odhlašovat všechny nadcházející objednané obědy ve Stravě bez ptaní, dokud si oběd nevyberete ručně.',
  'auto_confirm_pause_hint':
      'Vše kdykoli zastavíte přepínačem Pozastavit automatizaci v Aktivitě nebo Nastavení.',
  'session_busy':
      'Právě probíhá jiná obnova nebo odesílání. Zkuste to za chvíli.',
  'tut_tt_weeks_body':
      'Šipkami přecházíte mezi týdny, „Tento týden“ vás vrátí zpět. Nahoře přepnete tabulku a seznam; v nabídce ⋮ je stálý rozvrh bez změn. Jak tabulka a seznam vypadají, zvolíte v Nastavení → Vzhled.',
  'update_store_managed': 'Aktualizace instaluje obchod s aplikacemi.',
};

const Map<String, String> _mobileEn = {
  'ai_key_steps':
      'Free, no card required: open Google AI Studio, click Create API key, then paste and test it here. Stored encrypted on this phone.',
  'auto_confirm_excuse':
      'Strakaláři will automatically send excuses under your Bakaláři account on every refresh without asking.',
  'auto_confirm_lunch':
      'Strakaláři will automatically order and cancel lunches on Strava on every refresh without asking.',
  'auto_confirm_unorder_all':
      'Strakaláři will automatically cancel every upcoming ordered lunch on Strava on every refresh without asking, unless you pick a meal manually.',
  'auto_confirm_pause_hint':
      'You can stop everything at any time with Pause automation in Activity or Settings.',
  'session_busy': 'Another refresh or submit is running. Try again shortly.',
  'tut_tt_weeks_body':
      'Use the arrows to move between weeks; “This week” jumps back. Switch table/list at the top; the ⋮ menu has the stable timetable without changes. Pick how the table and list look in Settings → Appearance.',
  'update_store_managed': 'Updates are managed by the app store.',
};

void main() {
  final cs = _readArb('app/lib/l10n/app_cs.arb');
  final en = _readArb('app/lib/l10n/app_en.arb');

  final csKeys = cs.keys.toList()..sort();
  final enKeys = en.keys.toList()..sort();
  if (csKeys.length != enKeys.length ||
      !csKeys.toSet().containsAll(enKeys)) {
    final onlyCs = csKeys.toSet().difference(enKeys.toSet());
    final onlyEn = enKeys.toSet().difference(csKeys.toSet());
    stderr.writeln('ARB key mismatch! onlyCs=$onlyCs onlyEn=$onlyEn');
    exit(1);
  }

  final buf = StringBuffer()
    ..writeln('// GENERATED from app/lib/l10n/app_cs.arb and app_en.arb.')
    ..writeln('// Edit the ARB files and run `dart run tools/sync_strings.dart`.')
    ..writeln('// Desktop wording is the default; mobile overrides swap desktop-specific copy.')
    ..writeln()
    ..writeln("import '../features/common/format.dart' show gFormat;")
    ..writeln()
    ..writeln('/// Context-free localized string lookup for UI widgets, controllers, and background isolates.')
    ..writeln('class Strings {')
    ..writeln("  /// Active language code (`cs` or `en`); anything else falls back to Czech.")
    ..writeln("  static String lang = 'cs';")
    ..writeln()
    ..writeln('  /// True on Android/iOS so desktop-specific wording uses phone copy.')
    ..writeln('  static bool isMobile = false;')
    ..writeln()
    ..writeln('  static const Map<String, String> _cs = {');

  for (final k in csKeys) {
    buf.writeln('    ${_dartString(k)}: ${_dartString(cs[k]!)},');
  }
  buf
    ..writeln('  };')
    ..writeln()
    ..writeln('  static const Map<String, String> _en = {');

  for (final k in enKeys) {
    buf.writeln('    ${_dartString(k)}: ${_dartString(en[k]!)},');
  }
  buf
    ..writeln('  };')
    ..writeln()
    ..writeln('  static const Map<String, String> _mobileCs = {');

  for (final e in _mobileCs.entries) {
    buf.writeln('    ${_dartString(e.key)}: ${_dartString(e.value)},');
  }
  buf
    ..writeln('  };')
    ..writeln()
    ..writeln('  static const Map<String, String> _mobileEn = {');

  for (final e in _mobileEn.entries) {
    buf.writeln('    ${_dartString(e.key)}: ${_dartString(e.value)},');
  }
  buf
    ..writeln('  };')
    ..writeln()
    ..writeln("  static Map<String, String> get _active => lang == 'en' ? _en : _cs;")
    ..writeln()
    ..writeln("  static Map<String, String> get _activeMobile => lang == 'en' ? _mobileEn : _mobileCs;")
    ..writeln()
    ..writeln('  /// Translated text for [key], falling back to Czech and then [key].')
    ..writeln('  static String get(String key) {')
    ..writeln('    if (isMobile) {')
    ..writeln('      final m = _activeMobile[key];')
    ..writeln('      if (m != null && m.isNotEmpty) return m;')
    ..writeln('    }')
    ..writeln('    return _active[key] ?? _cs[key] ?? _en[key] ?? key;')
    ..writeln('  }')
    ..writeln()
    ..writeln('  /// Formats `{name}` and `{name:g}` placeholders in the localized string for [key].')
    ..writeln('  static String format(String key, [Map<String, Object?> args = const {}]) {')
    ..writeln(r"    return get(key).replaceAllMapped(RegExp(r'\{(\w+)(?::([^}]*))?\}'), (m) {")
    ..writeln('      final name = m.group(1)!;')
    ..writeln('      final spec = m.group(2);')
    ..writeln('      if (!args.containsKey(name)) return m.group(0)!;')
    ..writeln('      final value = args[name];')
    ..writeln("      if (spec == null) return '\${value ?? ''}';")
    ..writeln("      if (spec == 'g' && value is num) return gFormat(value);")
    ..writeln('      throw FormatException(')
    ..writeln('          \'Unsupported format spec "{\x24name:\x24spec}" in string "\x24key"\');')
    ..writeln('    });')
    ..writeln('  }')
    ..writeln()
    ..writeln('  /// Whether [key] exists in the string tables.')
    ..writeln('  static bool hasKey(String key) =>')
    ..writeln('      _cs.containsKey(key) ||')
    ..writeln('      _en.containsKey(key) ||')
    ..writeln('      _mobileCs.containsKey(key) ||')
    ..writeln('      _mobileEn.containsKey(key);')
    ..writeln()
    ..writeln('  /// All known string keys.')
    ..writeln('  static Set<String> get allKeys => {')
    ..writeln('        ..._cs.keys,')
    ..writeln('        ..._en.keys,')
    ..writeln('        ..._mobileCs.keys,')
    ..writeln('        ..._mobileEn.keys,')
    ..writeln('      };')
    ..writeln('}');

  File('app/lib/l10n/strings.dart').writeAsStringSync(buf.toString());
  stdout.writeln('Synced ${csKeys.length} keys to app/lib/l10n/strings.dart');
}
