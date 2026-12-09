import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:app/widgets/app_widgets.dart' as w show EmptyState, HeaderRow;
import 'package:strakalari_core/strakalari_core.dart' as core;

import '../../l10n/strings.dart';
import '../../tutorial/tutorial_ui.dart';
import '../common/app_tokens.dart';
import '../common/format.dart';
import 'timetable_controller.dart';
import 'timetable_lists.dart';
import 'timetable_parts.dart';
import 'timetable_tables.dart';

/// Timetable (Rozvrh) screen — port of `views/timetable.py`.
///
/// Week navigation with a table (days down, periods across) or a list.
/// The table is compact or detailed (`timetable_table_style`), the list
/// one day or the whole week (`timetable_list_style`), on every screen
/// size. Phones get a compact header; wider screens the button row and
/// the legend. Tapping a lesson opens its detail. Stateless; state lives
/// in [TimetableController] via [ListenableBuilder].
class TimetableView extends StatelessWidget {
  final TimetableController controller;
  final AppTokens tokens;

  /// Phone layout (the Shell sets this from the page width).
  final bool narrow;
  final DateTime? now;

  /// The "updated" line under the title (`state.updated_label`).
  final String updatedLabel;

  /// Shown under the title when there is a timetable (the widget tip).
  final Widget? tip;

  const TimetableView({
    super.key,
    required this.controller,
    required this.tokens,
    this.narrow = false,
    this.now,
    this.updatedLabel = '',
    this.tip,
  });

  /// OS text size (Android font size, Windows "Make text bigger"): the
  /// row and header heights grow with it, or the cells' text overflows.
  static double _textScale = 1.0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _body(context, now ?? clock.now()),
    );
  }

  Widget _body(BuildContext context, DateTime now) {
    _textScale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 3.0);
    final c = controller;
    final t = tokens;
    final weeks = c.weeks();
    if (weeks.isEmpty) {
      return ListView(
        padding: EdgeInsets.zero,
        children: [
          _headerRow(),
          SizedBox(height: t.gap),
          w.EmptyState(text: Strings.get('no_data'), tok: t),
          if (c.demoMode)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(Strings.get('need_credentials'),
                  style: TextStyle(
                      color: t.faint, fontSize: t.fsSmall)),
            ),
        ],
      );
    }
    final showStable =
        c.showStableTimetable && c.stableBaseline.isNotEmpty;
    final today = DateTime(now.year, now.month, now.day);
    late Map<DateTime, List<Map<String, Object?>>> weekDays;
    late DateTime current;
    late String navLabel;
    if (showStable) {
      weekDays = core.stableTemplateWeek(
          c.stableBaseline, weekMonday(today));
      current = weekMonday(today);
      navLabel = Strings.get('stable_timetable');
    } else {
      current = c.resolveCurrent(weeks, today: now);
      weekDays = weeks[current] ?? {};
      final fri = core.addDays(current, 4);
      final weekNo = _isoWeek(current);
      navLabel = '${Strings.get('week')} $weekNo · '
          '${current.day.toString().padLeft(2, '0')}.${current.month.toString().padLeft(2, '0')}. – '
          '${fri.day.toString().padLeft(2, '0')}.${fri.month.toString().padLeft(2, '0')}.${fri.year}';
    }
    final isThisWeek = !showStable && current == weekMonday(today);
    // The stable template has no real dates: nothing in it is over,
    // running or today.
    final week = _week(weekDays, showStable ? DateTime(1970) : now);
    final isTable = c.timetableView != 'list';
    void open(Map<String, Object?> raw, DateTime day) => showLessonDetail(
        context, c, t, raw, day, showStable ? DateTime(1970) : now,
        narrow: narrow);
    final Widget list = c.listStyle == 'week'
        ? WeekList(
            controller: c,
            tok: t,
            week: week,
            onOpen: open,
            textScale: _textScale)
        : DayTimeline(
            key: ValueKey('tt-day-${isoDay(current)}-$showStable'),
            controller: c,
            tok: t,
            week: week,
            onOpen: open,
            textScale: _textScale);
    Widget table;
    if (week.periods.isEmpty) {
      table = _card(Text(Strings.get('no_lessons_today'),
          style: TextStyle(color: t.faint, fontSize: t.fsBody)));
    } else if (c.tableStyle == 'detailed') {
      table = DetailedTable(
          key: ValueKey('tt-detailed-${isoDay(current)}-$showStable'),
          controller: c,
          tok: t,
          week: week,
          onOpen: open,
          textScale: _textScale);
    } else {
      table = CompactTable(
          controller: c,
          tok: t,
          week: week,
          onOpen: open,
          textScale: _textScale);
    }
    final changes = isTable && !showStable
        ? [
            const SizedBox(height: 16),
            WeekChangesCard(
                controller: c, tok: t, weekDays: weekDays, onOpen: open),
          ]
        : const <Widget>[];
    if (narrow) {
      // Phone: one scrolling page; the body scrolls as a whole.
      return ListView(
        padding: EdgeInsets.zero,
        children: [
          _phoneHeader(isThisWeek, showStable),
          if (tip case final tip?) ...[SizedBox(height: t.gap), tip],
          const SizedBox(height: 8),
          TutorialAnchor(
            anchorKey: 'tt_nav',
            child: _phoneNav(current, isThisWeek, showStable),
          ),
          const SizedBox(height: 10),
          TutorialAnchor(
            anchorKey: 'tt_legend',
            child: isTable ? table : list,
          ),
          ...changes,
          const SizedBox(height: 24),
        ],
      );
    }
    final nav = TutorialAnchor(
      anchorKey: 'tt_nav',
      child: _nav(context, navLabel, current, now, showStable),
    );
    final legend = TutorialAnchor(
      anchorKey: 'tt_legend',
      child: _legend(),
    );
    final content = Expanded(
      child: ListView(children: [
        isTable ? table : list,
        ...changes,
        const SizedBox(height: 24),
      ]),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _headerRow(),
        if (tip case final tip?) ...[SizedBox(height: t.gap), tip],
        SizedBox(height: t.gap),
        nav,
        SizedBox(height: t.gap),
        if (isTable) ...[legend, SizedBox(height: t.gap)],
        content,
      ],
    );
  }

  /// The shown week laid out for the tables and lists.
  TtWeek _week(Map<DateTime, List<Map<String, Object?>>> weekDays,
      DateTime now) {
    final c = controller;
    final days = weekDays.keys.toList()..sort();
    final byDayPeriod = <DateTime, Map<int, List<Map<String, Object?>>>>{};
    for (final day in days) {
      for (final raw in weekDays[day] ?? const []) {
        final period = c.periodOf(raw, day);
        if (period == null) continue;
        (byDayPeriod[day] ??= {}).putIfAbsent(period, () => []).add(raw);
      }
    }
    final rawPeriods = {
      for (final perDay in byDayPeriod.values) ...perDay.keys
    };
    final periods = <int>[];
    if (rawPeriods.isNotEmpty) {
      final first = rawPeriods.reduce((a, b) => a < b ? a : b);
      final last = rawPeriods.reduce((a, b) => a > b ? a : b);
      for (var p = first < 1 ? first : 1; p <= last; p++) {
        periods.add(p);
      }
    }
    final today = DateTime(now.year, now.month, now.day);
    int? focusPeriod;
    var focusKind = '';
    if (weekDays.containsKey(today)) {
      final focus = c.focusPeriod(weekDays[today] ?? const [], today, now);
      focusPeriod = focus.period;
      focusKind = focus.kind;
    }
    return TtWeek(
      weekDays: weekDays,
      days: days,
      periods: periods,
      byDayPeriod: byDayPeriod,
      today: today,
      now: now,
      focusPeriod: focusPeriod,
      focusKind: focusKind,
    );
  }

  int _isoWeek(DateTime day) {
    // ISO week number (Monday-based; Thursday decides the week).
    final thursday = core.addDays(
        DateTime(day.year, day.month, day.day), 4 - day.weekday);
    final jan4 = DateTime(thursday.year, 1, 4);
    final week1Monday = core.addDays(jan4, -(jan4.weekday - 1));
    return core.daysBetween(week1Monday, thursday) ~/ 7 + 1;
  }

  Widget _headerRow() => w.HeaderRow(
      heading: Strings.get('timetable_title'),
      updated: updatedLabel,
      tok: tokens);

  // -- phone header ----------------------------------------------------------------

  /// `Rozvrh` with the Tabulka | Seznam switch and a menu (this week,
  /// stable timetable); the updated line underneath.
  Widget _phoneHeader(bool isThisWeek, bool showStable) {
    final c = controller;
    final t = tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(Strings.get('timetable_title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: t.text,
                      fontSize: t.fsTitle,
                      letterSpacing: -0.3,
                      fontWeight: FontWeight.w700)),
            ),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(
                    value: 'table', label: Text(Strings.get('view_table'))),
                ButtonSegment(
                    value: 'list', label: Text(Strings.get('view_list'))),
              ],
              selected: {c.timetableView == 'list' ? 'list' : 'table'},
              onSelectionChanged: (sel) => c.setTimetableView(sel.first),
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: t.muted),
              onSelected: (v) {
                if (v == 'this_week') c.goTimetableWeek(null);
                if (v == 'stable') c.setShowStable(!showStable);
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                    value: 'this_week',
                    enabled: !isThisWeek || showStable,
                    child: Text(Strings.get('this_week'))),
                CheckedPopupMenuItem(
                    value: 'stable',
                    checked: showStable,
                    enabled: c.stableBaseline.isNotEmpty,
                    child: Text(Strings.get('stable_timetable'))),
              ],
            ),
          ],
        ),
        if (updatedLabel.isNotEmpty)
          Text(updatedLabel,
              style: TextStyle(color: t.faint, fontSize: t.fsSmall)),
      ],
    );
  }

  /// `‹  Týden 50 · 7. – 11. 12. 2026  ›`, with "Tento týden" under it
  /// when another week (or the stable timetable) is shown.
  Widget _phoneNav(DateTime current, bool isThisWeek, bool showStable) {
    final c = controller;
    final t = tokens;
    Widget arrow(IconData icon, String tip, int delta) => IconButton(
          tooltip: showStable ? null : Strings.get(tip),
          onPressed: showStable ? null : () => c.stepWeek(delta),
          style: IconButton.styleFrom(
            backgroundColor: t.surface,
            side: BorderSide(color: t.border),
            fixedSize: const Size(36, 36),
            minimumSize: const Size(36, 36),
            padding: EdgeInsets.zero,
          ),
          icon: Icon(icon, color: t.muted, size: 22),
        );
    final fri = core.addDays(current, 4);
    final dates = current.month == fri.month
        ? '${current.day}. – ${fri.day}. ${fri.month}. ${fri.year}'
        : '${current.day}. ${current.month}. – ${fri.day}. ${fri.month}. ${fri.year}';
    final label = showStable
        ? TextSpan(text: Strings.get('stable_timetable'))
        : TextSpan(children: [
            TextSpan(text: '${Strings.get('week')} ${_isoWeek(current)}'),
            TextSpan(
                text: ' · $dates',
                style: TextStyle(
                    color: t.muted, fontWeight: FontWeight.w500)),
          ]);
    return Column(
      children: [
        Row(
          children: [
            arrow(Icons.chevron_left, 'prev_week', -1),
            Expanded(
              child: Text.rich(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: t.text,
                    fontSize: t.fsBody + 1,
                    fontWeight: FontWeight.w700),
              ),
            ),
            arrow(Icons.chevron_right, 'next_week', 1),
          ],
        ),
        if (!isThisWeek || showStable)
          TextButton.icon(
            onPressed: () => c.goTimetableWeek(null),
            icon: const Icon(Icons.today_outlined, size: 18),
            label: Text(Strings.get('this_week')),
          ),
      ],
    );
  }

  // -- wide screens --------------------------------------------------------------------

  Widget _nav(BuildContext context, String label, DateTime current,
      DateTime now, bool showStable) {
    final c = controller;
    final t = tokens;
    final today = DateTime(now.year, now.month, now.day);
    final isThisWeek = !showStable && current == weekMonday(today);
    final prev = IconButton(
      tooltip: showStable ? null : Strings.get('prev_week'),
      icon: const Icon(Icons.chevron_left),
      onPressed: showStable ? null : () => c.stepWeek(-1),
    );
    final next = IconButton(
      tooltip: showStable ? null : Strings.get('next_week'),
      icon: const Icon(Icons.chevron_right),
      onPressed: showStable ? null : () => c.stepWeek(1),
    );
    final labelWidget = Expanded(
        child: Text(label,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: t.text,
                fontSize: t.fsBody,
                fontWeight: FontWeight.bold)));
    final thisWeekBtn = isThisWeek
        ? ElevatedButton(
            onPressed: () => c.goTimetableWeek(null),
            child: Text(Strings.get('this_week')))
        : OutlinedButton(
            onPressed: () => c.goTimetableWeek(null),
            child: Text(Strings.get('this_week')));
    final stableBtn = showStable
        ? ElevatedButton(
            onPressed: () => c.setShowStable(false),
            child: Text(Strings.get('stable_view')))
        : OutlinedButton(
            onPressed: () => c.setShowStable(true),
            child: Text(Strings.get('stable_view')));
    final toggle = SegmentedButton<String>(
      segments: [
        ButtonSegment(
            value: 'table',
            label: Text(Strings.get('view_table')),
            icon: const Icon(Icons.grid_view_outlined, size: 16)),
        ButtonSegment(
            value: 'list',
            label: Text(Strings.get('view_list')),
            icon: const Icon(Icons.view_agenda_outlined, size: 16)),
      ],
      selected: {c.timetableView == 'list' ? 'list' : 'table'},
      onSelectionChanged: (sel) => c.setTimetableView(sel.first),
      showSelectedIcon: false,
    );
    return Row(
      children: [
        prev,
        labelWidget,
        next,
        const SizedBox(width: 8),
        thisWeekBtn,
        const SizedBox(width: 8),
        stableBtn,
        const Spacer(),
        toggle,
      ],
    );
  }

  Widget _legend() {
    final t = tokens;
    Widget swatch(Widget box, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            box,
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(color: t.muted, fontSize: t.fsSmall)),
          ],
        );
    Widget box(Color? fill, [Border? border]) => Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
              color: fill,
              border: border,
              borderRadius: BorderRadius.circular(4)),
        );
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        swatch(Container(width: 3, height: 14, color: t.red),
            Strings.get('status_absent')),
        swatch(Container(width: 3, height: 14, color: t.orange),
            Strings.get('legend_late_early')),
        swatch(Container(width: 3, height: 14, color: t.green),
            Strings.get('status_excused')),
        swatch(box(ttChangeFill(t), Border.all(color: ttChangeLine(t))),
            Strings.get('legend_change')),
        swatch(
            Text('Aa',
                style: TextStyle(
                    color: t.faint,
                    fontSize: t.fsSmall,
                    fontWeight: FontWeight.bold,
                    decoration: TextDecoration.lineThrough,
                    decorationColor: t.faint)),
            Strings.get('status_lesson_cancelled')),
        swatch(
            Container(
                width: 7,
                height: 7,
                decoration:
                    BoxDecoration(color: t.yellow, shape: BoxShape.circle)),
            Strings.get('note_label')),
        swatch(box(null, Border.all(color: t.text, width: 2)),
            Strings.get('legend_now')),
      ],
    );
  }

  Widget _card(Widget child) {
    final t = tokens;
    return Card(
      color: t.card,
      // `components.card`: a 1 px outline in the border colour.
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.radiusMd),
          side: BorderSide(color: t.border)),
      child: Padding(padding: EdgeInsets.all(t.pad), child: child),
    );
  }
}
