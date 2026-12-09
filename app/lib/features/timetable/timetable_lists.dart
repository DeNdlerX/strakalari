import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../common/app_tokens.dart';
import '../common/format.dart';
import 'timetable_controller.dart';
import 'timetable_parts.dart';
import 'timetable_tables.dart';

/// One row of a day: a lesson, or an empty period between lessons.
class _Entry {
  final int? period;
  final Map<String, Object?>? raw;
  const _Entry(this.period, this.raw);
}

/// A day's lessons in order, with the empty periods between them.
List<_Entry> _dayEntries(
    TimetableController c, List<Map<String, Object?>> lessons, DateTime day) {
  final sorted = lessons.toList()
    ..sort((a, b) => c.listOrderKey(a, day).compareTo(c.listOrderKey(b, day)));
  final byPeriod = <int, List<Map<String, Object?>>>{};
  for (final raw in sorted) {
    final p = c.periodOf(raw, day);
    if (p != null) (byPeriod[p] ??= []).add(raw);
  }
  final out = <_Entry>[];
  for (final p in c.daySpan(byPeriod)) {
    final here = byPeriod[p];
    if (here == null) {
      out.add(_Entry(p, null));
      continue;
    }
    for (final raw in here) {
      out.add(_Entry(p, raw));
    }
  }
  for (final raw in sorted) {
    if (c.periodOf(raw, day) == null) out.add(_Entry(null, raw));
  }
  return out;
}

/// `Středa 9. 12.`
String _dayTitle(DateTime day) => '${dayName(day, Strings.lang)} ${czDay(day)}';

/// Minutes until a lesson starts, when it is today's next one and starts
/// within the hour.
int? _startsIn(TimetableController c, TtWeek w, Map<String, Object?> raw,
    DateTime day, int? period) {
  if (day != w.today || w.focusKind != 'next' || period != w.focusPeriod) {
    return null;
  }
  final span = c.lessonSpan(raw, day);
  if (span == null) return null;
  final mins = span.startMin - (w.now.hour * 60 + w.now.minute);
  return mins > 0 && mins < 60 ? mins : null;
}

// -- Po dnech: one day at a time, as a timeline ------------------------------------

/// The day list: a strip of the week's days (dots mark absences,
/// changes and notes), then the picked day as a timeline with breaks.
/// Swiping sideways moves to the next or previous day.
class DayTimeline extends StatefulWidget {
  final TimetableController controller;
  final Tokens tok;
  final TtWeek week;
  final TtOpen onOpen;
  final double textScale;

  const DayTimeline({
    super.key,
    required this.controller,
    required this.tok,
    required this.week,
    required this.onOpen,
    this.textScale = 1.0,
  });

  @override
  State<DayTimeline> createState() => _DayTimelineState();
}

class _DayTimelineState extends State<DayTimeline> {
  DateTime? _picked;

  DateTime get _day {
    final days = widget.week.days;
    final picked = _picked;
    if (picked != null && days.contains(picked)) return picked;
    if (days.contains(widget.week.today)) return widget.week.today;
    for (final d in days) {
      if ((widget.week.weekDays[d] ?? const []).isNotEmpty) return d;
    }
    return days.first;
  }

  void _step(int delta) {
    final days = widget.week.days;
    final at = days.indexOf(_day);
    final next = at + delta;
    if (next < 0 || next >= days.length) return;
    setState(() => _picked = days[next]);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.week;
    if (w.days.isEmpty) return const SizedBox.shrink();
    final c = widget.controller;
    final t = widget.tok;
    final day = _day;
    final lessons = w.weekDays[day] ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 6,
          children: [
            for (final d in w.days) Expanded(child: _pill(d, d == day)),
          ],
        ),
        const SizedBox(height: 12),
        _summary(day, lessons),
        const SizedBox(height: 8),
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragEnd: (details) {
            final v = details.primaryVelocity ?? 0;
            if (v < -250) _step(1);
            if (v > 250) _step(-1);
          },
          child: lessons.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(Strings.get('no_lessons_today'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: t.faint, fontSize: t.fsBody)),
                )
              : _timeline(c, t, day, lessons),
        ),
      ],
    );
  }

  Widget _pill(DateTime d, bool selected) {
    final c = widget.controller;
    final t = widget.tok;
    final w = widget.week;
    final flags = c.dayFlags(w.weekDays[d] ?? const [], d);
    final dots = [
      if (flags.absent) t.red,
      if (flags.late) t.orange,
      if (flags.excused) t.green,
      if (flags.change) t.accent,
      if (flags.note) t.yellow,
    ];
    final isToday = d == w.today;
    final past = d.isBefore(w.today);
    final numberColor = selected
        ? t.bg
        : isToday
            ? t.accent
            : past
                ? t.muted
                : t.text;
    return InkWell(
      onTap: () => setState(() => _picked = d),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 58 * widget.textScale,
        decoration: BoxDecoration(
          color: selected ? t.text : t.surface,
          border: Border.all(color: selected ? t.text : t.border),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(dayName(d, Strings.lang, short: true),
                style: TextStyle(
                    color: selected ? t.bg : t.muted,
                    fontSize: t.fsSmall,
                    fontWeight: FontWeight.w500)),
            Text('${d.day}',
                style: TextStyle(
                    color: numberColor,
                    fontSize: 18,
                    height: 1.2,
                    fontWeight: FontWeight.w700)),
            SizedBox(
              height: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 3,
                children: [
                  for (final color in dots.take(4))
                    Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                            color: color, shape: BoxShape.circle)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summary(DateTime day, List<Map<String, Object?>> lessons) {
    final c = widget.controller;
    final t = widget.tok;
    var changes = 0;
    var cancelled = 0;
    for (final raw in lessons) {
      final look = c.look(raw, day);
      if (look.cancelled) {
        cancelled++;
      } else if (look.diff.isChange) {
        changes++;
      }
    }
    final range = c.dayRange(lessons, day);
    final sub = [
      lessonsText(c.taught(lessons).length),
      if (range.isNotEmpty) range,
    ].join(' · ');
    return Row(
      spacing: 6,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_dayTitle(day),
                  style: TextStyle(
                      color: t.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
              Text(sub, style: TextStyle(color: t.muted, fontSize: 12.5)),
            ],
          ),
        ),
        if (changes > 0)
          TtChip(Strings.format('tt_n_changes', {'n': changes}),
              color: t.accent, tok: t, icon: Icons.swap_horiz),
        if (cancelled > 0)
          TtChip(Strings.format('tt_n_cancelled', {'n': cancelled}),
              color: t.muted, tok: t, neutral: true),
      ],
    );
  }

  Widget _timeline(TimetableController c, Tokens t, DateTime day,
      List<Map<String, Object?>> lessons) {
    final w = widget.week;
    final entries = _dayEntries(c, lessons, day);
    final children = <Widget>[];
    ({int startMin, int endMin})? prevSpan;
    var prevOver = false;
    for (final e in entries) {
      final raw = e.raw;
      final span = raw != null
          ? c.lessonSpan(raw, day)
          : clockRange(c.periodTime(w.weekDays, e.period ?? -1));
      final over = raw != null
          ? c.isOver(raw, day, w.now)
          : (span != null &&
              (day.isBefore(w.today) ||
                  (day == w.today &&
                      span.endMin <= w.now.hour * 60 + w.now.minute)));
      if (prevSpan != null && span != null) {
        final gap = span.startMin - prevSpan.endMin;
        if (gap > 0) {
          children.add(_breakRow(
              Strings.format('tt_break', {'n': gap}), prevOver && over));
        }
      }
      children.add(raw == null
          ? _freeRow(e.period, span, over)
          : _lessonRow(day, e.period, raw, span, over));
      // An unknown time ends the run: no break length is shown after it.
      prevSpan = span;
      prevOver = over;
    }
    final range = c.dayRange(lessons, day);
    if (range.isNotEmpty) {
      children.add(_endRow(
          Strings.format('tt_day_end', {'time': range.split(' – ').last})));
    }
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }

  static const double _timeW = 40;
  static const double _railW = 26;

  Widget _rail({required Color line, Widget? marker, double top = 9}) =>
      SizedBox(
        width: _railW,
        child: Stack(
          children: [
            Positioned.fill(
              child: Center(child: Container(width: 2, color: line)),
            ),
            if (marker != null) Positioned(top: top, left: 1, child: marker),
          ],
        ),
      );

  Widget _number(String text, {required Color fill, required Color border,
      required Color color}) {
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(color: border, width: 1.5),
      ),
      child: Text(text,
          style: TextStyle(
              color: color, fontSize: 11.5, fontWeight: FontWeight.w700,
              height: 1.0)),
    );
  }

  Widget _breakRow(String text, bool over) {
    final t = widget.tok;
    return SizedBox(
      height: 17 * widget.textScale,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(width: _timeW),
          _rail(line: over ? tintColor(t.faint, 0.6) : t.border),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(text,
                  maxLines: 1,
                  style: TextStyle(color: t.faint, fontSize: t.fsTiny)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _endRow(String text) {
    final t = widget.tok;
    return SizedBox(
      height: 34 * widget.textScale,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(width: _timeW),
          SizedBox(
            width: _railW,
            child: Stack(children: [
              Positioned(
                  top: 0,
                  bottom: 17 * widget.textScale,
                  left: 12,
                  child: Container(width: 2, color: t.border)),
              Positioned(
                  top: 13 * widget.textScale,
                  left: 9,
                  child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                          color: ttDashColor(t), shape: BoxShape.circle))),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(text,
                  style: TextStyle(color: t.faint, fontSize: t.fsTiny)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _timeColumn(({int startMin, int endMin})? span, bool compact,
      {Color? color, double top = 9}) {
    final t = widget.tok;
    return SizedBox(
      width: _timeW,
      child: Padding(
        padding: EdgeInsets.only(top: top),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (span != null)
              Text(TimetableController.clockText(span.startMin),
                  style: TextStyle(
                      color: color ?? t.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w700)),
            if (span != null && !compact)
              Text(TimetableController.clockText(span.endMin),
                  style: TextStyle(color: t.faint, fontSize: t.fsTiny)),
          ],
        ),
      ),
    );
  }

  Widget _freeRow(int? period, ({int startMin, int endMin})? span, bool over) {
    final t = widget.tok;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _timeColumn(span, true, color: t.faint, top: 6),
          _rail(
              line: over ? tintColor(t.faint, 0.6) : t.border,
              top: 5,
              marker: _number('${period ?? ''}',
                  fill: t.bg, border: t.border, color: t.faint)),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: CustomPaint(
                foregroundPainter:
                    TtDashedBorder(color: t.border, radius: 12, width: 1),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  child: Text(Strings.get('tt_free'),
                      style: TextStyle(color: t.faint, fontSize: t.fsSmall)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _lessonRow(DateTime day, int? period, Map<String, Object?> raw,
      ({int startMin, int endMin})? span, bool over) {
    final c = widget.controller;
    final t = widget.tok;
    final w = widget.week;
    final look = c.look(raw, day);
    final progress =
        look.cancelled ? null : ttNowProgress(c, raw, day, w.now);
    final isNow = progress != null;
    final compact = over && !isNow;
    final changed = look.diff.isChange && !look.cancelled;
    final chip = ttTagChip(t, look);
    final showNote = look.diff.note.isNotEmpty && !look.diff.isChange;
    final subjectText = look.parsed.subject.isEmpty ? '?' : look.parsed.subject;
    final subjectStyle = TextStyle(
        color: look.cancelled
            ? t.faint
            : (look.changed.contains('subject') || look.changed.contains('added'))
                ? t.accent
                : compact
                    ? t.muted
                    : t.text,
        fontSize: compact ? 14 : 15.5,
        fontWeight: FontWeight.w700,
        decoration: look.cancelled ? TextDecoration.lineThrough : null,
        decorationColor: t.faint);
    final meta = ttMetaSpan(c, t, raw, day, look, size: 12.5);
    final subject = Row(
      spacing: 6,
      children: [
        Flexible(
          child: Text(subjectText,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: subjectStyle),
        ),
        if (showNote)
          Container(
              width: 7,
              height: 7,
              decoration:
                  BoxDecoration(color: t.yellow, shape: BoxShape.circle)),
      ],
    );
    Widget content;
    if (compact) {
      content = Row(
        spacing: 8,
        children: [
          Expanded(child: subject),
          if (chip != null)
            chip
          else
            Flexible(
              child: Align(
                alignment: Alignment.centerRight,
                child: Text.rich(
                  TextSpan(
                      style: TextStyle(color: t.faint),
                      children: [meta]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ],
      );
    } else {
      final soon = _startsIn(c, w, raw, day, period);
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isNow)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(Strings.get('tt_now').toUpperCase(),
                        style: TextStyle(
                            color: t.text,
                            fontSize: 10.5,
                            letterSpacing: 0.7,
                            fontWeight: FontWeight.w700)),
                  ),
                  Text(
                      Strings.format(
                          'tt_minutes_left', {'n': progress.left}),
                      style: TextStyle(
                          color: t.muted,
                          fontSize: t.fsTiny,
                          fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          Row(
            spacing: 8,
            children: [
              Expanded(child: subject),
              if (soon != null)
                Text(Strings.format('tt_starts_in', {'n': soon}),
                    style: TextStyle(
                        color: t.muted,
                        fontSize: t.fsTiny,
                        fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Text.rich(meta,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              ?chip,
            ],
          ),
          if (isNow) ...[
            const SizedBox(height: 9),
            TtProgress(value: progress.done, tok: t),
          ],
        ],
      );
    }
    Color fill;
    Border? border;
    if (look.cancelled) {
      fill = Colors.transparent;
    } else if (changed) {
      fill = ttChangeFill(t);
      border = Border.all(color: ttChangeLine(t));
    } else if (compact) {
      fill = t.surface;
      border = Border.all(color: t.border);
    } else {
      fill = t.card;
      border = Border.all(color: t.border);
    }
    if (isNow) border = Border.all(color: t.text, width: 2);
    Widget card = Container(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 7)
          : EdgeInsets.fromLTRB(isNow ? 11 : 12, isNow ? 8 : 9,
              isNow ? 11 : 12, isNow ? 10 : 10),
      decoration: BoxDecoration(
        color: fill,
        border: border,
        borderRadius: BorderRadius.circular(12),
      ),
      child: content,
    );
    if (look.cancelled) {
      card = CustomPaint(
        foregroundPainter: TtDashedBorder(color: ttDashColor(t), radius: 12),
        child: card,
      );
    }
    final Widget marker;
    if (isNow) {
      marker = _number('${period ?? ''}',
          fill: t.text, border: t.text, color: t.bg);
    } else if (compact) {
      marker = _number('${period ?? ''}',
          fill: t.overlay, border: t.overlay, color: t.faint);
    } else {
      marker = _number('${period ?? ''}',
          fill: t.bg, border: ttDashColor(t), color: t.muted);
    }
    final markerTop = isNow ? 30.0 : (compact ? 7.0 : 9.0);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _timeColumn(span, compact,
              color: compact ? t.muted : null,
              top: isNow ? 30 : (compact ? 7 : 9)),
          _rail(
              line: compact ? tintColor(t.faint, 0.6) : t.border,
              marker: period == null ? null : marker,
              top: markerTop),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: InkWell(
                onTap: () => widget.onOpen(raw, day),
                borderRadius: BorderRadius.circular(12),
                child: card,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -- Celý týden: every day under each other, each one collapsible -----------------------

/// The week list: every day as a header that folds open or shut. By
/// default, finished days of the current week are folded into one line
/// with their absences; the choice is remembered per day.
class WeekList extends StatelessWidget {
  final TimetableController controller;
  final Tokens tok;
  final TtWeek week;
  final TtOpen onOpen;
  final double textScale;

  const WeekList({
    super.key,
    required this.controller,
    required this.tok,
    required this.week,
    required this.onOpen,
    this.textScale = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final day in week.days) _day(day)],
    );
  }

  Widget _day(DateTime day) {
    final c = controller;
    final t = tok;
    final w = week;
    final key = 'tt:${isoDay(day)}';
    final pastDay = w.weekDays.containsKey(w.today) && day.isBefore(w.today);
    final open = c.isDayExpanded(key, defaultValue: !pastDay);
    final lessons = w.weekDays[day] ?? const [];
    final count = lessonsText(c.taught(lessons).length);
    if (!open) {
      final tags = c.tagCounts(lessons, day);
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: InkWell(
          onTap: () => c.setDayExpanded(key, true),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: BoxConstraints(minHeight: 46 * textScale),
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            decoration: BoxDecoration(
              color: t.surface,
              border: Border.all(color: t.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              spacing: 6,
              children: [
                Text.rich(TextSpan(children: [
                  TextSpan(
                      text:
                          '${dayName(day, Strings.lang, short: true)} ${czDay(day)}',
                      style: TextStyle(
                          color: day == w.today ? t.text : t.muted,
                          fontSize: 14,
                          fontWeight: FontWeight.w700)),
                  TextSpan(
                      text: ' · $count',
                      style: TextStyle(color: t.faint, fontSize: 12.5)),
                ])),
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final tag in tags)
                        TtChip('${tag.count}× ${tag.tag}',
                            tok: t,
                            color: ttStatusColor(t, tag.color),
                            neutral:
                                tag.color == 'muted' || tag.color == 'faint'),
                    ],
                  ),
                ),
                Icon(Icons.expand_more, size: 22, color: t.faint),
              ],
            ),
          ),
        ),
      );
    }
    final range = c.dayRange(lessons, day);
    final rows = <Widget>[];
    if (lessons.isEmpty) {
      rows.add(Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(Strings.get('no_lessons_today'),
            style: TextStyle(color: t.faint, fontSize: t.fsSmall)),
      ));
    }
    for (final e in _dayEntries(c, lessons, day)) {
      rows.add(e.raw == null ? _free(day, e.period) : _row(day, e.period, e.raw!));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => c.setDayExpanded(key, false),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 0, 8),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(_dayTitle(day),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: t.text,
                          fontSize: t.fsSection,
                          fontWeight: FontWeight.w700)),
                ),
                if (day == w.today)
                  TtChip(Strings.get('today_badge'),
                      tok: t, color: t.text, inverted: true),
                if (range.isNotEmpty)
                  Text(range,
                      style: TextStyle(color: t.muted, fontSize: t.fsSmall)),
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: t.surface,
                    border: Border.all(color: t.border),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.expand_less, size: 20, color: t.muted),
                ),
              ],
            ),
          ),
        ),
        ...rows,
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _free(DateTime day, int? period) {
    final t = tok;
    final time = controller.periodTime(week.weekDays, period ?? -1);
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: CustomPaint(
        foregroundPainter:
            TtDashedBorder(color: t.border, radius: 11, width: 1),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
          child: Row(
            spacing: 8,
            children: [
              SizedBox(
                width: 16,
                child: Text('${period ?? ''}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: t.faint,
                        fontSize: 13,
                        fontWeight: FontWeight.w700)),
              ),
              SizedBox(
                width: 38,
                child: Text(time.split(RegExp(r'\s*[-–]\s*')).first,
                    style: TextStyle(color: t.faint, fontSize: 12)),
              ),
              Text(Strings.get('tt_free'),
                  style: TextStyle(color: t.faint, fontSize: t.fsSmall)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(DateTime day, int? period, Map<String, Object?> raw) {
    final c = controller;
    final t = tok;
    final w = week;
    final look = c.look(raw, day);
    final progress =
        look.cancelled ? null : ttNowProgress(c, raw, day, w.now);
    final isNow = progress != null;
    final over = c.isOver(raw, day, w.now) && !isNow;
    final changed = look.diff.isChange && !look.cancelled;
    final chip = ttTagChip(t, look);
    final showNote = look.diff.note.isNotEmpty && !look.diff.isChange;
    final span = c.lessonSpan(raw, day);
    final soon = _startsIn(c, w, raw, day, period);
    final subjectStyle = TextStyle(
        color: look.cancelled
            ? t.faint
            : (look.changed.contains('subject') || look.changed.contains('added'))
                ? t.accent
                : over
                    ? t.muted
                    : t.text,
        fontSize: over ? 13.5 : 14.5,
        fontWeight: FontWeight.w700,
        decoration: look.cancelled ? TextDecoration.lineThrough : null,
        decorationColor: t.faint);
    final meta = ttMetaSpan(c, t, raw, day, look, size: 12);
    final subject = Row(
      spacing: 6,
      children: [
        Flexible(
          child: Text(look.parsed.subject.isEmpty ? '?' : look.parsed.subject,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: subjectStyle),
        ),
        if (showNote)
          Container(
              width: 7,
              height: 7,
              decoration:
                  BoxDecoration(color: t.yellow, shape: BoxShape.circle)),
      ],
    );
    final Widget middle = over
        ? Row(
            spacing: 8,
            children: [
              Expanded(child: subject),
              if (chip == null)
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text.rich(
                      TextSpan(
                          style: TextStyle(color: t.faint), children: [meta]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              subject,
              Text.rich(meta, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          );
    Widget? trailing;
    if (isNow) {
      trailing = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 3,
        children: [
          ?chip,
          Text(Strings.format('tt_minutes_left', {'n': progress.left}),
              style: TextStyle(
                  color: t.muted,
                  fontSize: t.fsTiny,
                  fontWeight: FontWeight.w600)),
        ],
      );
    } else if (chip != null) {
      trailing = chip;
    } else if (soon != null) {
      trailing = Text(Strings.format('tt_starts_in', {'n': soon}),
          style: TextStyle(
              color: t.muted, fontSize: t.fsTiny, fontWeight: FontWeight.w600));
    }
    Color fill;
    Border border;
    if (look.cancelled) {
      fill = Colors.transparent;
      border = Border.all(color: Colors.transparent);
    } else if (changed) {
      fill = ttChangeFill(t);
      border = Border.all(color: ttChangeLine(t));
    } else if (over) {
      fill = t.surface;
      border = Border.all(color: t.border);
    } else {
      fill = t.card;
      border = Border.all(color: t.border);
    }
    if (isNow) border = Border.all(color: t.text, width: 2);
    Widget card = Container(
      constraints: BoxConstraints(minHeight: (over ? 40 : 48) * textScale),
      padding: EdgeInsets.fromLTRB(isNow ? 9 : 10, 6, isNow ? 11 : 12,
          isNow ? 10 : 6),
      decoration: BoxDecoration(
        color: fill,
        border: border,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 8,
            children: [
              SizedBox(
                width: 16,
                child: Text('${period ?? ''}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: t.muted,
                        fontSize: 13,
                        fontWeight: FontWeight.w700)),
              ),
              SizedBox(
                width: 38,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        span == null
                            ? ''
                            : TimetableController.clockText(span.startMin),
                        style: TextStyle(color: t.faint, fontSize: 12)),
                    if (isNow)
                      Text(Strings.get('tt_now').toUpperCase(),
                          style: TextStyle(
                              color: t.text,
                              fontSize: 10,
                              letterSpacing: 0.6,
                              fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              Expanded(child: middle),
              ?trailing,
            ],
          ),
          if (isNow) ...[
            const SizedBox(height: 6),
            TtProgress(value: progress.done, tok: t, height: 3),
          ],
        ],
      ),
    );
    if (look.cancelled) {
      card = CustomPaint(
        foregroundPainter: TtDashedBorder(color: ttDashColor(t), radius: 11),
        child: card,
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Tooltip(
        message: look.tooltip,
        child: InkWell(
          onTap: () => onOpen(raw, day),
          borderRadius: BorderRadius.circular(11),
          child: card,
        ),
      ),
    );
  }
}
