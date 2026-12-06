import 'package:clock/clock.dart';
import 'package:app/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:app/widgets/app_widgets.dart' as w;
import 'package:app/features/common/app_tokens.dart';
import 'package:strakalari_core/strakalari_core.dart' as core;

import 'package:app/features/planner/plan_reserve.dart';
import 'package:app/features/planner/planner_controller.dart';
import 'package:app/widgets/overlays.dart';

part 'planner_models.dart';
part 'planner_calendar.dart';
part 'planner_dialogs.dart';

/// Listens to [PlannerController] changes and rebuilds [builder].
class PlannerListener extends StatefulWidget {
  final PlannerController? controller;
  final WidgetBuilder builder;

  const PlannerListener({
    super.key,
    required this.controller,
    required this.builder,
  });

  @override
  State<PlannerListener> createState() => _PlannerListenerState();
}

class _PlannerListenerState extends State<PlannerListener> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant PlannerListener oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onChanged);
      widget.controller?.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// 4-color stacked hour-budget bar shared by the Absence subject list.
Widget plannerBudgetBar(Tokens tok, BudgetRowData b, {String? severity}) {
  final over = b.status == 'over' || severity == 'critical';
  final warn = !over &&
      (b.status == 'tight' || b.status == 'reserve' || severity == 'warning');
  final missedColor = over ? tok.red : (warn ? tok.orange : tok.muted);
  final segments = <(double, Color)>[
    (b.missed, missedColor),
    (b.planned, over ? tok.red : tok.accent),
    (b.free < 0 ? 0.0 : b.free, tok.green),
    (
      (b.buffer < b.schoolLeft ? b.buffer : b.schoolLeft).clamp(0.0, 1e9),
      tintColor(tok.yellow, 0.55),
    ),
  ];
  var total = b.schoolCap > b.missed + b.planned
      ? b.schoolCap
      : b.missed + b.planned;
  if (total < 0.1) total = 0.1;
  final parts = <Widget>[];
  var used = 0;
  for (final (hours, color) in segments) {
    final share = core.roundHalfEvenToInt(
      (hours < 0 ? 0.0 : hours) / total * 1000,
    );
    if (share <= 0) continue;
    used += share;
    parts.add(
      Expanded(
        flex: share,
        child: ColoredBox(color: color),
      ),
    );
  }
  if (used < 1000) {
    parts.add(Expanded(flex: 1000 - used, child: const SizedBox.shrink()));
  }
  return Container(
    height: 10,
    clipBehavior: Clip.hardEdge,
    decoration: BoxDecoration(
      color: tok.overlay,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: parts,
    ),
  );
}

DateTime _d(DateTime x) => DateTime(x.year, x.month, x.day);
DateTime _m(DateTime x) => DateTime(x.year, x.month, 1);

String _cz(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _costText(DayOptionData option) {
  final lessons = w.lessonsText(option.lessonsCount);
  if (option.cost == 0) {
    return '$lessons · ${Strings.get('day_cost_free')}';
  }
  return '$lessons · ${Strings.format('day_cost', {'n': option.budgetHours.round()})}';
}

/// Dedicated Plánovač sub-route (`/absences/plan`).
///
/// Holds the sub-page header with back arrow, term selector, compact 1-line
/// summary, warnings, single-month [PlannerMonthCalendar], recommended days
/// off, planned entries, and the school-calendar footer.
class PlannerPage extends StatelessWidget {
  final PlannerController controller;
  final AppTokens? tokens;
  final YearPlanData? plan;
  final bool hasTimetable;
  final bool hasData;
  final bool demoMode;
  final String calendarSummary;
  final bool stravaOn;
  final bool narrow;
  final List<ImpactTerm> Function(Map<String, dynamic> entry)? impactOf;
  final List<ImpactTerm> Function(List<Map<String, dynamic>> entries)?
  impactOfEntries;
  final List<PickerSlot> Function(DateTime day)? lessonsFor;
  final Map<DateTime, List<PickerSlot>> Function(DateTime month)? monthSlotsFor;
  final Set<DateTime> Function()? freeDays;
  final VoidCallback? onOpenCalendar;
  final VoidCallback? onBack;
  final void Function(String template)? tutorialEvent;

  const PlannerPage({
    super.key,
    required this.controller,
    this.tokens,
    this.plan,
    this.hasTimetable = false,
    this.hasData = false,
    this.demoMode = false,
    this.calendarSummary = '',
    this.stravaOn = false,
    this.narrow = false,
    this.impactOf,
    this.impactOfEntries,
    this.lessonsFor,
    this.monthSlotsFor,
    this.freeDays,
    this.onOpenCalendar,
    this.onBack,
    this.tutorialEvent,
  });

  Tokens _tok(BuildContext context) => tokens ?? tokensOf(context);

  static String _termTitle(TermPlanData t) =>
      t.key == 'sem1' ? Strings.get('term_sem1') : Strings.get('term_sem2');

  static String _dayLabel(DateTime d) =>
      '${w.dayName(d)} ${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  @override
  Widget build(BuildContext context) {
    return PlannerListener(
      controller: controller,
      builder: (context) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final tok = _tok(context);
    final gap = narrow ? tok.gap * 0.75 : tok.gap;
    final blocks = <Widget>[
      Row(
        children: [
          IconButton(
            key: const Key('plan:back_btn'),
            icon: const Icon(Icons.arrow_back),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: onBack,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              Strings.get('planner_title'),
              style: TextStyle(
                color: tok.text,
                fontSize: tok.fsTitle,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ];

    if (plan == null || !hasData) {
      blocks.add(w.EmptyState(text: Strings.get('no_data'), tok: tok));
      if (!hasTimetable) {
        blocks.add(_small(tok, Strings.get('planner_need_refresh')));
      } else if (demoMode) {
        blocks.add(_small(tok, Strings.get('need_credentials')));
      }
      return _scroll(tok, blocks, gap);
    }

    final p = plan!;
    final term = p.term(controller.plannerTerm) ?? p.defaultTerm;
    if (term == null) {
      blocks.add(
        w.AppCard(
          tok: tok,
          children: [
            _small(tok, Strings.get('term_nothing'), size: tok.fsBody),
          ],
        ),
      );
      blocks.addAll(_planned(context, tok, p));
      blocks.addAll(_footer(tok));
      return _scroll(tok, blocks, gap);
    }

    final compactStyle = narrow
        ? const ButtonStyle(
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            minimumSize: WidgetStatePropertyAll(Size(0, 36)),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          )
        : null;
    final compactTextStyle = narrow ? TextStyle(fontSize: tok.fsSmall) : null;

    if (p.terms.length >= 2) {
      final termButtons = [
        for (final other in p.terms)
          () {
            final label =
                '${_termTitle(other)} · ${Strings.format('term_until', {'d': w.czDay(other.close)})}';
            void pick() => controller.selectPlannerTerm(other.key);
            final child = Text(
              label,
              style: compactTextStyle,
              textAlign: narrow ? TextAlign.center : null,
              maxLines: narrow ? 2 : null,
            );
            return other.key == term.key
                ? ElevatedButton(
                    style: compactStyle,
                    onPressed: pick,
                    child: child,
                  )
                : OutlinedButton(
                    style: compactStyle,
                    onPressed: pick,
                    child: child,
                  );
          }(),
      ];
      blocks.add(
        narrow
            ? Row(
                spacing: tok.gap / 2,
                children: [for (final b in termButtons) Expanded(child: b)],
              )
            : Wrap(
                spacing: tok.gap / 2,
                runSpacing: tok.gap / 2,
                children: termButtons,
              ),
      );
    }
    if (!term.hasData) {
      blocks.add(
        Text(
          Strings.get('term_fresh'),
          style: TextStyle(color: tok.accent, fontSize: tok.fsSmall),
        ),
      );
    }

    blocks.add(_summaryCard(tok, term));
    blocks.addAll(_warnings(tok, term));
    blocks.add(w.SectionHeader(Strings.get('section_overview'), tok: tok));
    blocks.add(
      TutorialAnchor(
        anchorKey: 'plan_strip',
        child: PlannerMonthCalendar(
          controller: controller,
          plan: p,
          term: term,
          stravaOn: stravaOn,
          lessonsFor: lessonsFor,
          monthSlotsFor: monthSlotsFor,
          freeDays: freeDays?.call() ?? p.holidays,
          impactOf: impactOf,
          impactOfEntries: impactOfEntries,
        ),
      ),
    );
    blocks.addAll(_recommended(context, tok, p, term));
    blocks.addAll(_planned(context, tok, p));
    blocks.addAll(_footer(tok));
    return _scroll(tok, blocks, gap);
  }

  Widget _summaryCard(Tokens tok, TermPlanData term) {
    final remaining = term.remainingDays.toSet();
    final plannedDays = term.plannedDates.intersection(remaining).length;
    final plannedHours = term.planned.fold(0, (sum, r) => sum + r.costHours);
    final line1 =
        '${Strings.get('stat_can_afford')}: ${daysText(term.capacity)} · '
        '${Strings.get('stat_planned')}: ${daysText(plannedDays)} ($plannedHours h) · '
        '${Strings.get('planner_horizon')}: ${term.remainingDays.length}';
    final tight = term.tightest;
    return Card(
      key: const Key('plan:summary'),
      color: tok.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tok.radiusMd),
        side: BorderSide(color: tok.border),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: tok.pad, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 3,
          children: [
            Text(
              line1,
              style: TextStyle(
                color: tok.text,
                fontSize: tok.fsSmall,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (tight != null)
              Text(
                '${Strings.get('stat_tightest')}: ${tight.name} (${Strings.format('hours_free', {'n': hoursText(tight.free)})})',
                style: TextStyle(color: tok.muted, fontSize: tok.fsTiny),
              ),
          ],
        ),
      ),
    );
  }

  Widget _scroll(Tokens tok, List<Widget> blocks, double gap) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          blocks[i],
          if (i != blocks.length - 1) SizedBox(height: gap),
        ],
        SizedBox(height: tok.pad * 2),
      ],
    );
  }

  Widget _small(Tokens tok, String text, {bool faint = true, double? size}) =>
      Text(
        text,
        style: TextStyle(
          color: faint ? tok.faint : tok.muted,
          fontSize: size ?? tok.fsSmall,
        ),
      );

  List<Widget> _warnings(Tokens tok, TermPlanData term) {
    final over = <String>{for (final r in term.planned) ...r.overNames}.toList()
      ..sort();
    final reserveSet = <String>{for (final r in term.planned) ...r.reserveNames}
      ..removeAll(over);
    final reserveW = reserveSet.toList()..sort();
    final fast = [...term.fastPace]..sort();
    final out = <Widget>[];
    if (over.isNotEmpty) {
      out.add(
        Text(
          Strings.format('warn_over', {'subjects': over.join(', ')}),
          style: TextStyle(color: tok.red, fontSize: tok.fsSmall),
        ),
      );
    }
    if (reserveW.isNotEmpty) {
      out.add(
        Text(
          Strings.format('warn_reserve', {'subjects': reserveW.join(', ')}),
          style: TextStyle(color: tok.yellow, fontSize: tok.fsSmall),
        ),
      );
    }
    if (fast.isNotEmpty) {
      out.add(
        Text(
          Strings.format('warn_pace', {'subjects': fast.join(', ')}),
          style: TextStyle(color: tok.yellow, fontSize: tok.fsSmall),
        ),
      );
    }
    return out.isEmpty ? const [] : [w.AppCard(tok: tok, children: out)];
  }

  Widget _tagBadge(Tokens tok, String tag, DayOptionData o) {
    switch (tag) {
      case 'bridge':
        return w.Badge(
          text: Strings.format('tag_bridge', {'n': o.streak}),
          tok: tok,
          kind: 'sent',
        );
      case 'long_weekend':
        return w.Badge(
          text: Strings.get('tag_long_weekend'),
          tok: tok,
          kind: 'ok',
        );
      case 'light':
        return w.Badge(text: Strings.get('tag_light'), tok: tok);
      case 'free':
        return w.Badge(text: Strings.get('tag_free'), tok: tok, kind: 'ok');
      case 'final_week':
        return w.Badge(
          text: Strings.get('tag_final_week'),
          tok: tok,
          kind: 'warning',
        );
      default:
        return w.Badge(
          text: Strings.get('tag_late_week'),
          tok: tok,
          kind: 'pending',
        );
    }
  }

  static String _subjectsText(List<String> names, [int limit = 6]) {
    final unique = {
      for (final n in names)
        if (n.trim().isNotEmpty) n,
    }.toList()..sort();
    if (unique.length > limit) return '${unique.take(limit).join('; ')} …';
    return unique.join('; ');
  }

  List<Widget> _recommended(
    BuildContext context,
    Tokens tok,
    YearPlanData p,
    TermPlanData term,
  ) {
    final picks = term.recommended;
    final heading = w.SectionHeader(
      '${Strings.get('section_plan')} (${picks.length})',
      tok: tok,
    );
    final actions = <Widget>[
      _targetDropdown(tok, term),
      if (picks.isNotEmpty)
        ElevatedButton.icon(
          onPressed: () =>
              showPlanAllDialog(context, [for (final o in picks) o.day]),
          icon: const Icon(Icons.done_all, size: 18),
          label: Text('${Strings.get('plan_all')} (${picks.length})'),
        ),
    ];
    final out = <Widget>[
      if (narrow) ...[
        heading,
        Wrap(spacing: 8, runSpacing: 8, children: actions),
      ] else
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          spacing: 8,
          children: [
            Expanded(child: heading),
            ...actions,
          ],
        ),
    ];
    if (picks.isEmpty) {
      final already = term.plannedDates
          .intersection(term.remainingDays.toSet())
          .length;
      final target = controller.plannerTargetDays();
      final text = target > 0 && already >= target
          ? Strings.format('plan_target_met', {'n': already})
          : Strings.get('plan_budget_empty');
      out.add(
        w.AppCard(
          tok: tok,
          children: [
            Text(
              text,
              style: TextStyle(color: tok.faint, fontSize: tok.fsBody),
            ),
          ],
        ),
      );
      return out;
    }
    final showToggle = picks.length > 3;
    final visibleCount =
        (!showToggle || controller.showAllPicks) ? picks.length : 3;
    for (var i = 0; i < visibleCount; i++) {
      final option = picks[i];
      final lessonsToday = lessonsFor?.call(option.day) ?? const <PickerSlot>[];
      final taught = lessonsToday.where((s) => s.taught).toList();
      final today = clock.now();
      final Widget when;
      if (_d(option.day) == _d(today) && taught.isNotEmpty) {
        final left = taught.where((s) => !s.past).length;
        when = Text(
          Strings.format('today_left_note', {'n': left, 't': taught.length}),
          style: TextStyle(color: tok.yellow, fontSize: tok.fsSmall),
        );
      } else {
        when = Text(
          _costText(option),
          style: TextStyle(color: tok.muted, fontSize: tok.fsSmall),
        );
      }
      final card = w.AppCard(
        tok: tok,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            spacing: 8,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          _dayLabel(option.day),
                          style: TextStyle(
                            color: tok.text,
                            fontSize: tok.fsBody,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        for (final tag in option.tags)
                          _tagBadge(tok, tag, option),
                      ],
                    ),
                    when,
                    Text(
                      _subjectsText(option.lessons),
                      style: TextStyle(color: tok.faint, fontSize: tok.fsTiny),
                    ),
                  ],
                ),
              ),
              ElevatedButton(
                onPressed: () => showPlanDayDialog(
                  context,
                  option.day,
                  slots: lessonsFor?.call(option.day),
                  existingEntries: controller.plannedEntriesFor(_iso(option.day)),
                ),
                child: Text(Strings.get('plan_skip')),
              ),
            ],
          ),
        ],
      );
      out.add(
        i == 0 ? TutorialAnchor(anchorKey: 'plan_first', child: card) : card,
      );
    }
    if (showToggle) {
      out.add(
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: controller.toggleShowAllPicks,
            child: Text(
              controller.showAllPicks
                  ? Strings.get('plan_show_less')
                  : Strings.format('plan_show_all', {'n': picks.length}),
            ),
          ),
        ),
      );
    }
    return out;
  }

  Widget _targetDropdown(Tokens tok, TermPlanData term) {
    final remaining = term.remainingDays.toSet();
    final already = term.plannedDates.where(remaining.contains).length;
    final maximum = already + term.capacity;
    final current = controller.plannerTargetDays();
    final top = [maximum, current, 1].reduce((a, b) => a > b ? a : b);
    final limit = top > 60 ? 60 : top;
    return SizedBox(
      width: 230,
      child: DropdownButtonFormField<int>(
        initialValue: current <= limit ? current : 0,
        isExpanded: true,
        dropdownColor: tok.card,
        decoration: InputDecoration(labelText: Strings.get('target_label')),
        items: [
          DropdownMenuItem(
            value: 0,
            child: Text(Strings.format('target_auto', {'n': maximum})),
          ),
          for (var i = 1; i <= limit; i++)
            DropdownMenuItem(value: i, child: Text(daysText(i))),
        ],
        onChanged: (v) {
          if (v != null) controller.setPlannerTarget(v);
        },
      ),
    );
  }

  List<Widget> _planned(BuildContext context, Tokens tok, YearPlanData p) {
    Map<String, Object?> raw(Map<String, dynamic> e) =>
        Map<String, Object?>.of(e);
    final planned = [...controller.plannedSkips]
      ..sort((a, b) {
        final x = core
            .entryStartIso(raw(a))
            .compareTo(core.entryStartIso(raw(b)));
        if (x != 0) return x;
        return core.entryEndIso(raw(a)).compareTo(core.entryEndIso(raw(b)));
      });
    final costs = <String, (int, bool, bool)>{};
    for (final term in p.terms) {
      for (final row in term.planned) {
        final key = '${core.normalizePlannedEntry(row.entry)}';
        final old = costs[key] ?? (0, false, false);
        costs[key] = (
          old.$1 + row.costSum,
          old.$2 || row.over,
          old.$3 || row.reserve,
        );
      }
    }
    final blocks = <Widget>[
      w.SectionHeader(
        '${Strings.get('planned_title')} (${planned.length})',
        tok: tok,
      ),
    ];
    if (planned.isEmpty) {
      blocks.add(
        w.AppCard(
          tok: tok,
          children: [
            Text(
              Strings.get('no_planned'),
              style: TextStyle(color: tok.faint, fontSize: tok.fsBody),
            ),
          ],
        ),
      );
      return blocks;
    }
    final today = _d(clock.now());
    for (final entry in planned) {
      final end = DateTime.tryParse(core.entryEndIso(raw(entry)));
      final isPast = end != null && _d(end).isBefore(today);
      final template = '${entry['template'] ?? ''}'.trim().split('\n').first;
      final preview = template.length > 80
          ? template.substring(0, 80)
          : template;
      final (hours, over, reserve) =
          costs['${core.normalizePlannedEntry(entry)}'] ?? (0, false, false);
      final badges = <Widget>[
        Text(
          entryLabel(entry),
          style: TextStyle(
            color: tok.text,
            fontSize: tok.fsBody,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (over && !isPast)
          w.Badge(text: Strings.get('budget_over'), tok: tok, kind: 'critical')
        else if (reserve && !isPast)
          w.Badge(
            text: Strings.get('budget_reserve'),
            tok: tok,
            kind: 'warning',
          ),
      ];
      final meta = [
        if (hours > 0 && !isPast) Strings.format('planned_cost', {'h': hours}),
        preview,
      ].where((x) => x.isNotEmpty).join(' · ');
      blocks.add(
        w.AppCard(
          tok: tok,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: badges,
                      ),
                      if (meta.isNotEmpty)
                        Text(
                          meta,
                          style: TextStyle(
                            color: tok.muted,
                            fontSize: tok.fsSmall,
                          ),
                        ),
                    ],
                  ),
                ),
                if (isPast)
                  w.Badge(
                    text: Strings.get('day_passed'),
                    tok: tok,
                    kind: 'pending',
                  )
                else
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: tok.red),
                    onPressed: () {
                      if (controller.unplanEntry(entry)) {
                        appSnack(context, Strings.get('plan_removed'));
                      } else {
                        appSnack(context, Strings.get('save_failed'));
                      }
                    },
                    child: Text(Strings.get('unplan')),
                  ),
              ],
            ),
          ],
        ),
      );
    }
    return blocks;
  }

  List<Widget> _footer(Tokens tok) => [
    _small(tok, Strings.get('holidays_note')),
    if (calendarSummary.isNotEmpty) _small(tok, calendarSummary),
    Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton(
        onPressed: onOpenCalendar,
        child: Text(Strings.get('cal_open_calendar')),
      ),
    ),
  ];

  Future<void> showPlanDayDialog(
    BuildContext context,
    DateTime day, {
    List<PickerSlot>? slots,
    List<Map<String, dynamic>> existingEntries = const [],
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => PlanDayDialog(
        controller: controller,
        day: day,
        stravaOn: stravaOn,
        isLunchOpen: controller.isLunchOpen,
        impactOf: impactOf,
        impactOfEntries: impactOfEntries,
        slots: slots,
        existingEntries: existingEntries,
      ),
    );
  }

  Future<void> showPlanAllDialog(BuildContext context, List<DateTime> days) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => _PlanAllDialog(
        controller: controller,
        days: days,
        stravaOn: stravaOn,
      ),
    );
  }
}

/// Shows every planned entry touching a fully planned day, each with its own
/// independent *Zrušit plán* button (R3c M1).
Future<void> showPlannedDialog(
  BuildContext context,
  PlannerController controller,
  List<Map<String, dynamic>> entries,
) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _PlannedEntriesDialog(
      controller: controller,
      entries: entries,
    ),
  );
}
