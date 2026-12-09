import 'package:app/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:strakalari_core/strakalari_core.dart' as core;

import 'package:app/features/planner/plan_reserve.dart' show daysText;
import 'package:app/features/settings/settings_controller.dart';
import 'package:app/features/settings/morning_brief_card.dart';
import 'package:app/features/settings/wakeup_card.dart';
import 'package:app/features/common/app_tokens.dart';
import 'package:app/features/common/open_url.dart';
import 'package:app/platform/scheduler_jobs.dart' show checkIntervalMinutes;
import 'package:app/shell/router.dart'
    show barChoices, barTabsFrom, defaultBarTabs, maxBarTabs;
import 'package:app/widgets/account_switcher.dart'
    show
        accountInitial,
        formatAccountSubtitle,
        showDeleteAccountDialog,
        showRenameAccountDialog;
import 'package:app/widgets/app_widgets.dart' as w;
import 'package:app/widgets/marks_bands_card.dart';
import 'package:app/widgets/overlays.dart';

part 'settings_fields.dart';
part 'settings_sections_school.dart';
part 'settings_sections_automation.dart';
part 'settings_sections_app.dart';

const List<String> kNotificationEvents = [
  'excuse_sent',
  'excuse_needs_confirm',
  'refresh_done',
  'refresh_failed',
  'lunch_ordered',
  'lunch_skipped',
  'planner_suggestion',
  'automation_failed',
  'new_mark',
  'new_quarterly_mark',
  'new_absence',
  'timetable_change',
  'new_message',
  'new_event',
  'update_available',
];

class _Hint extends StatelessWidget {
  final String text;
  const _Hint(this.text);

  @override
  Widget build(BuildContext context) {
    final tok = tokensOf(context);
    return Text(text, style: TextStyle(color: tok.faint, fontSize: tok.fsSmall));
  }
}

/// Short muted scope caption shown only in multi-account mode (§10.2).
class _ScopeCaption extends StatelessWidget {
  final String text;
  const _ScopeCaption(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final tok = tokensOf(context);
    return Text(text, style: TextStyle(color: tok.muted, fontSize: tok.fsSmall));
  }
}

/// A bold card caption (Python `txt(..., bold=True)`).
class _CardTitle extends StatelessWidget {
  final String text;
  const _CardTitle(this.text);

  @override
  Widget build(BuildContext context) {
    final tok = tokensOf(context);
    return Text(text,
        style: TextStyle(
            color: tok.text,
            fontSize: tok.fsBody,
            fontWeight: FontWeight.w700));
  }
}

/// Section icons of the side navigation (Python `SECTION_ICONS`).
const Map<String, IconData> _sectionIcons = {
  'accounts': Icons.person_outline,
  'limits': Icons.percent,
  'calendar': Icons.calendar_month_outlined,
  'alarm': Icons.alarm,
  'templates': Icons.description_outlined,
  'rules': Icons.bolt_outlined,
  'browser': Icons.sync_outlined,
  'appearance': Icons.palette_outlined,
  'ai': Icons.auto_awesome_outlined,
  'advanced': Icons.tune,
  'notifications': Icons.notifications_outlined,
  'diagnostics': Icons.bug_report_outlined,
};

/// Settings screen: grouped side nav + one section at a time.
/// Port of views/settings/*.
class SettingsView extends StatelessWidget {
  final SettingsController controller;
  final bool narrow;
  final String platform;
  final VoidCallback? onChanged;

  const SettingsView({
    super.key,
    required this.controller,
    this.narrow = false,
    this.platform = '',
    this.onChanged,
  });

  Widget _spaced(Tokens tok, List<Widget> items) => ListView(
        padding: EdgeInsets.zero,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            items[i],
            if (i != items.length - 1) SizedBox(height: tok.gap),
          ],
          SizedBox(height: tok.pad * 2),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final tok = tokensOf(context);
    final here = controller.sectionsHere(platform: platform);
    var section = controller.settingsSection;
    if (!here.any((s) => s.$1 == section)) section = 'accounts';
    final labelKey =
        here.firstWhere((s) => s.$1 == section, orElse: () => here.first).$2;
    if (narrow && !controller.settingsOpen) {
      return _spaced(tok, [
        w.HeaderRow(
            heading: Strings.get('settings_title'), updated: '', tok: tok),
        _nav(context, tok, here),
      ]);
    }
    final body = _section(context, section);
    if (narrow) {
      return _spaced(tok, [
        Row(
          spacing: 4,
          children: [
            IconButton(
              tooltip: Strings.get('settings_title'),
              icon: const Icon(Icons.arrow_back),
              onPressed: () {
                controller.closeSettingsSection();
                onChanged?.call();
              },
            ),
            Expanded(
              child: Text(Strings.get(labelKey),
                  style: TextStyle(
                      color: tok.text,
                      fontSize: tok.fsTitle,
                      fontWeight: FontWeight.w700)),
            ),
          ],
        ),
        ...body,
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tok.gap,
      children: [
        w.HeaderRow(
            heading: Strings.get('settings_title'), updated: '', tok: tok),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              SizedBox(
                  width: 210,
                  child: SingleChildScrollView(
                      child: _nav(context, tok, here))),
              VerticalDivider(width: 1, color: tok.border),
              Expanded(
                child: _spaced(tok, [
                  w.HeaderRow(
                      heading: Strings.get(labelKey), updated: '', tok: tok),
                  ...body,
                ]),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _nav(BuildContext context, Tokens tok, List<(String, String)> here) {
    final labels = {for (final s in here) s.$1: s.$2};
    final vpad = narrow ? 14.0 : 8.0; // finger-sized rows on a phone
    final items = <Widget>[];
    for (final group in SettingsController.navGroups) {
      final ids = group.$2.where(labels.containsKey).toList();
      if (ids.isEmpty) continue;
      if (items.isNotEmpty) items.add(const SizedBox(height: 8));
      items.add(Padding(
        padding: const EdgeInsets.only(left: 10, bottom: 2),
        child: w.SectionHeader(Strings.get(group.$1), tok: tok),
      ));
      for (final id in ids) {
        final active = controller.settingsSection == id && !narrow;
        items.add(Tooltip(
          message: Strings.get(labels[id]!),
          child: Material(
            color: active ? tintColor(tok.accent, 0.16) : Colors.transparent,
            borderRadius: BorderRadius.circular(tok.radiusSm),
            child: InkWell(
              borderRadius: BorderRadius.circular(tok.radiusSm),
              onTap: () {
                controller.setSettingsSection(id);
                onChanged?.call();
              },
              child: Padding(
                padding: EdgeInsets.fromLTRB(10, vpad, 10, vpad),
                child: Row(
                  spacing: 10,
                  children: [
                    Icon(_sectionIcons[id] ?? Icons.circle_outlined,
                        size: 18, color: active ? tok.accent : tok.muted),
                    Expanded(
                      child: Text(Strings.get(labels[id]!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: active ? tok.text : tok.muted,
                              fontSize: tok.fsBody,
                              fontWeight:
                                  active ? FontWeight.w600 : FontWeight.w400)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ));
        items.add(const SizedBox(height: 2));
      }
    }
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: items);
  }

  List<Widget> _section(BuildContext context, String section) {
    switch (section) {
      case 'limits':
        return _limits(context);
      case 'calendar':
        return _calendar(context);
      case 'alarm':
        return _alarm();
      case 'templates':
        return _templates();
      case 'rules':
        return _rules(context);
      case 'browser':
        return _browser(context);
      case 'appearance':
        return _appearance(context);
      case 'ai':
        return _ai(context);
      case 'advanced':
        return _advanced();
      case 'notifications':
        return _notifications();
      case 'diagnostics':
        return _diagnostics(context);
      case 'accounts':
      default:
        return _accounts(context);
    }
  }

  Map<String, Object?> _accountOverrides() {
    final c = controller;
    final ov = <String, Object?>{
      'bakalari_url': c.draft('acc:bakalari_url', '${c.get('bakalari_url', '')}'),
      'bakalari_username':
          c.draft('acc:bakalari_username', '${c.get('bakalari_username', '')}'),
      'strava_url': c.draft('acc:strava_url', '${c.get('strava_url', '')}'),
      'strava_username':
          c.draft('acc:strava_username', '${c.get('strava_username', '')}'),
      'strava_canteen_id':
          c.draft('acc:strava_canteen_id', '${c.get('strava_canteen_id', '')}'),
    };
    if (c.draft('acc:bakalari_password').trim().isNotEmpty) {
      ov['bakalari_password'] = c.draft('acc:bakalari_password');
    }
    if (c.draft('acc:strava_password').trim().isNotEmpty) {
      ov['strava_password'] = c.draft('acc:strava_password');
    }
    return ov;
  }

  Widget? _testResultCard(BuildContext context, String service) {
    final c = controller;
    if (c.lastTest['service'] != service) return null;
    final tok = tokensOf(context);
    final ok = c.lastTest['ok'] == true;
    final msg = '${c.lastTest['message'] ?? ''}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          '${ok ? Strings.get('connection_ok') : Strings.get('connection_failed')} — $msg',
          style: TextStyle(color: ok ? tok.green : tok.red),
        ),
      ),
    );
  }

  Widget? _accountScopeCaption() {
    if (!controller.isMultiAccount) return null;
    return _ScopeCaption(
      Strings.format(
          'settings_scope_account', {'name': controller.activeAccountLabel}),
      key: const Key('settings:scope_account'),
    );
  }

  Widget? _sharedScopeCaption() {
    if (!controller.isMultiAccount) return null;
    return _ScopeCaption(
      Strings.get('settings_scope_shared'),
      key: const Key('settings:scope_shared'),
    );
  }

  String? Function(Object? value) _duplicateLoginValidator(
      SettingsController c, String configKey) {
    return (value) {
      final dup = c.duplicateLoginLabelForEdit(configKey, '${value ?? ''}');
      if (dup == null) return null;
      return Strings.format('account_duplicate_login', {'name': dup});
    };
  }

  /// Groups consecutive free days with the same label into
  /// (title, label, [dateKeys]) ranges.
  @visibleForTesting
  static List<(String, String, List<String>)> groupDays(
      List<Map<String, String>> days) {
    final parsed = <(DateTime, String, String)>[];
    final fmt = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{4})$');
    for (final d in days) {
      final m = fmt.firstMatch('${d['date']}');
      if (m == null) continue;
      try {
        parsed.add((
          DateTime(int.parse(m.group(3)!), int.parse(m.group(2)!),
              int.parse(m.group(1)!)),
          '${d['date']}',
          d['label'] ?? ''
        ));
      } catch (_) {}
    }
    parsed.sort((a, b) => a.$1.compareTo(b.$1));
    final out = <(String, String, List<String>)>[];
    List<(DateTime, String, String)>? current;
    for (final p in parsed) {
      final last = current == null || current.isEmpty ? null : current.last;
      if (last != null &&
          core.daysBetween(last.$1, p.$1) == 1 &&
          p.$3 == last.$3) {
        current!.add(p);
      } else {
        current = [p];
        out.add(('', '', []));
      }
      final idx = out.length - 1;
      final keys = [for (final x in current) x.$2];
      final label = current.first.$3;
      final title = current.length == 1
          ? current.first.$2
          : '${current.first.$2} – ${current.last.$2} · '
              '${daysText(current.length)}';
      out[idx] = (title, label, keys);
    }
    return out;
  }
}
