import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../common/app_tokens.dart';
import '../common/format.dart';
import 'timetable_controller.dart';
import 'timetable_parts.dart';

/// One week, laid out for the timetable's tables and lists.
class TtWeek {
  final Map<DateTime, List<Map<String, Object?>>> weekDays;
  final List<DateTime> days;

  /// Period numbers across the table (from 1, or 0 when a day has it).
  final List<int> periods;
  final Map<DateTime, Map<int, List<Map<String, Object?>>>> byDayPeriod;
  final DateTime today;
  final DateTime now;

  /// Today's running (`now`) or next (`next`) period, if today is shown.
  final int? focusPeriod;
  final String focusKind;

  const TtWeek({
    required this.weekDays,
    required this.days,
    required this.periods,
    required this.byDayPeriod,
    required this.today,
    required this.now,
    this.focusPeriod,
    this.focusKind = '',
  });

  List<Map<String, Object?>> lessonsOf(DateTime day) =>
      [for (final l in (byDayPeriod[day] ?? const {}).values) ...l];
}

typedef TtOpen = void Function(Map<String, Object?> raw, DateTime day);

/// `8:00` from a period's `8:00 - 8:45` label.
String _startOf(String label) => label.split(RegExp(r'\s*[-–]\s*')).first;

/// The day column shared by both tables: short name and date,
/// today as a filled pill.
class _DayGutter extends StatelessWidget {
  final DateTime day;
  final bool isToday;
  final double width;
  final double height;
  final Tokens tok;
  const _DayGutter(
      {required this.day,
      required this.isToday,
      required this.width,
      required this.height,
      required this.tok});

  @override
  Widget build(BuildContext context) {
    final t = tok;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: isToday ? t.text : null,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(dayName(day, Strings.lang, short: true),
              style: TextStyle(
                  color: isToday ? t.bg : t.text,
                  fontSize: t.fsSection - 1,
                  fontWeight: FontWeight.w700)),
          Text(czDay(day),
              maxLines: 1,
              style: TextStyle(
                  color: isToday ? t.bg : t.faint, fontSize: 9.5)),
        ],
      ),
    );
  }
}

/// A period's column heading; the running period is underlined.
class _PeriodHead extends StatelessWidget {
  final int period;
  final String time;
  final bool current;
  final double height;
  final bool wide;
  final Tokens tok;
  const _PeriodHead(
      {required this.period,
      required this.time,
      required this.current,
      required this.height,
      required this.tok,
      this.wide = false});

  @override
  Widget build(BuildContext context) {
    final t = tok;
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment:
                  wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: [
                Text(wide ? '$period.' : '$period',
                    style: TextStyle(
                        color: current ? t.text : t.muted,
                        fontSize: wide ? 13 : 12.5,
                        fontWeight: FontWeight.w700)),
                if (time.isNotEmpty)
                  Text(wide ? time : _startOf(time),
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      softWrap: false,
                      style: TextStyle(
                          color: t.faint, fontSize: wide ? 10.5 : 9.5)),
              ],
            ),
          ),
          if (current)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Align(
                alignment: wide ? Alignment.centerLeft : Alignment.center,
                child: Container(
                    width: wide ? 24 : 18,
                    height: 2,
                    decoration: BoxDecoration(
                        color: t.text,
                        borderRadius: BorderRadius.circular(1))),
              ),
            ),
        ],
      ),
    );
  }
}

/// Fill, outline, ring and dashes of a lesson tile.
class _TileBox extends StatelessWidget {
  final Tokens tok;
  final LessonLook look;
  final bool over;
  final String focus;
  final double radius;
  final double width;
  final double height;
  final Widget child;
  final VoidCallback onTap;
  const _TileBox(
      {required this.tok,
      required this.look,
      required this.over,
      required this.focus,
      required this.radius,
      required this.width,
      required this.height,
      required this.child,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = tok;
    final changed = look.diff.isChange && !look.cancelled;
    Color? fill;
    Border? border;
    if (look.cancelled) {
      fill = Colors.transparent;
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
    if (focus == 'next' && !look.cancelled) {
      border = Border.all(color: t.muted);
    }
    Widget box = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: fill,
        border: border,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: focus == 'now' && !look.cancelled ? ttNowRing(t) : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
    if (look.cancelled) {
      box = CustomPaint(
        foregroundPainter:
            TtDashedBorder(color: ttDashColor(t), radius: radius),
        child: box,
      );
    }
    return Tooltip(
      message: look.tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: box,
      ),
    );
  }
}

/// An empty period between a day's lessons.
class _FreeSlot extends StatelessWidget {
  final Tokens tok;
  final double width;
  final double height;
  final double radius;
  const _FreeSlot(
      {required this.tok,
      required this.width,
      required this.height,
      required this.radius});

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: tok.surface,
          border: Border.all(color: tok.border),
          borderRadius: BorderRadius.circular(radius),
        ),
      );
}

// -- compact table: short names, as many periods as fit ------------------------------------

/// Days down, periods across: each cell shows the room, the subject's
/// short name, the teacher and a coloured strip saying what happened
/// (absence, supl., odpadá, …). Past lessons are dimmed, the running one
/// is ringed. Cells never get narrower than [minCellW]; a longer day
/// scrolls sideways and opens at the running (or next) lesson.
class CompactTable extends StatefulWidget {
  final TimetableController controller;
  final Tokens tok;
  final TtWeek week;
  final double textScale;
  final TtOpen onOpen;

  const CompactTable({
    super.key,
    required this.controller,
    required this.tok,
    required this.week,
    required this.onOpen,
    this.textScale = 1.0,
  });

  static const double gutterW = 36;
  static const double gap = 4;
  static const double minCellW = 56;

  @override
  State<CompactTable> createState() => _CompactTableState();
}

class _CompactTableState extends State<CompactTable> {
  static const double gutterW = CompactTable.gutterW;
  static const double gap = CompactTable.gap;
  static const double minCellW = CompactTable.minCellW;

  final ScrollController _scroll = ScrollController();
  double _cellW = minCellW;

  TimetableController get controller => widget.controller;
  Tokens get tok => widget.tok;
  TtWeek get week => widget.week;
  double get textScale => widget.textScale;
  TtOpen get onOpen => widget.onOpen;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showFocus());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls so the running (or next) lesson is on the screen, with the
  /// period before it showing too.
  void _showFocus() {
    if (!mounted || !_scroll.hasClients) return;
    final focus = week.focusPeriod;
    if (focus == null) return;
    final idx = week.periods.indexOf(focus);
    if (idx <= 0) return;
    final target = ((idx - 1) * (_cellW + gap))
        .clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.jumpTo(target);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width =
          constraints.maxWidth.isFinite ? constraints.maxWidth : 390.0;
      final n = math.max(1, week.periods.length);
      var cellW = (width - gutterW - gap - gap * (n - 1)) / n;
      final scrolls = cellW < minCellW;
      if (scrolls) cellW = minCellW;
      cellW = cellW.floorToDouble();
      _cellW = cellW;
      final rowH = 96 * textScale;
      final headH = 34 * textScale;
      return _table(context, cellW, rowH, headH, scrolls);
    });
  }

  Widget _table(BuildContext context, double cellW, double rowH, double headH,
      bool scrolls) {
    final c = controller;
    final t = tok;
    final w = week;
    final gutter = Column(
      spacing: 4,
      children: [
        SizedBox(height: headH, width: gutterW),
        for (final day in w.days)
          _DayGutter(
              day: day,
              isToday: day == w.today,
              width: gutterW,
              height: rowH,
              tok: t),
      ],
    );
    final rows = <Widget>[
      Row(
        spacing: gap,
        children: [
          for (final p in w.periods)
            SizedBox(
              width: cellW,
              child: _PeriodHead(
                  period: p,
                  time: c.periodTime(w.weekDays, p),
                  current: p == w.focusPeriod && w.focusKind == 'now',
                  height: headH,
                  tok: t),
            ),
        ],
      ),
    ];
    for (final day in w.days) {
      final span = c.daySpan(w.byDayPeriod[day]);
      final isToday = day == w.today;
      rows.add(Container(
        decoration: BoxDecoration(
          color: isToday ? tintColor(t.text, 0.045) : null,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          spacing: gap,
          children: [
            for (final p in w.periods)
              _cell(context, day, p, span.contains(p), cellW, rowH,
                  isToday && p == w.focusPeriod ? w.focusKind : ''),
          ],
        ),
      ));
    }
    final body = Column(
        spacing: 4, crossAxisAlignment: CrossAxisAlignment.start, children: rows);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        gutter,
        const SizedBox(width: gap),
        Expanded(
          child: scrolls
              ? SingleChildScrollView(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  padding: ttNowRingRoom,
                  child: body)
              : body,
        ),
      ],
    );
  }

  Widget _cell(BuildContext context, DateTime day, int period, bool inSpan,
      double cellW, double rowH, String focus) {
    final c = controller;
    final t = tok;
    final raw = c.combinedCell(week.byDayPeriod[day]?[period]);
    if (raw == null) {
      return inSpan
          ? _FreeSlot(tok: t, width: cellW, height: rowH, radius: 9)
          : SizedBox(width: cellW, height: rowH);
    }
    final look = c.look(raw, day);
    final over = c.isOver(raw, day, week.now);
    final maxChars = math.max(1, ((cellW - 9) / 10).floor());
    var abbr = c.cellSubject(raw,
        look.parsed.subject.isEmpty ? '?' : look.parsed.subject, maxChars);
    if (abbr.runes.length > maxChars + 1 &&
        '${raw['subject_short'] ?? ''}'.trim().isEmpty) {
      abbr = String.fromCharCodes(abbr.runes.take(maxChars));
    }
    final band = c.band(look);
    final changedSubject = look.changed.contains('subject') ||
        look.changed.contains('added');
    Color main = t.text;
    Color room = t.muted;
    Color teacher = t.muted;
    if (look.cancelled) {
      main = room = teacher = t.faint;
    } else if (over) {
      main = t.muted;
      room = teacher = t.faint;
    }
    if (!look.cancelled) {
      if (changedSubject) main = t.accent;
      if (look.changed.contains('room')) room = t.accent;
      if (look.changed.contains('teacher')) teacher = t.accent;
    }
    final showNote = look.diff.note.isNotEmpty && !look.diff.isChange;
    final textH = rowH - (band != null ? 17 : 0);
    return _TileBox(
      tok: t,
      look: look,
      over: over,
      focus: focus,
      radius: 9,
      width: cellW,
      height: rowH,
      onTap: () => onOpen(raw, day),
      child: Stack(
        children: [
          Positioned(
            left: cellW < 40 ? 4 : 6,
            right: 2,
            top: 0,
            height: textH,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(look.parsed.room,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: room,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(abbr,
                      maxLines: 1,
                      style: TextStyle(
                          color: main,
                          fontSize: 17,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          decoration: look.cancelled
                              ? TextDecoration.lineThrough
                              : null,
                          decorationColor: t.faint)),
                ),
                Text(teacherSurname(look.parsed.teacher),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: teacher,
                        fontSize: 10,
                        fontWeight: look.changed.contains('teacher')
                            ? FontWeight.w700
                            : FontWeight.w400)),
              ],
            ),
          ),
          if (band != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 17,
              child: Container(
                color: band.color == 'muted'
                    ? t.overlay
                    : tintColor(ttStatusColor(t, band.color), 0.2),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(band.text,
                      maxLines: 1,
                      style: TextStyle(
                          color: band.color == 'muted'
                              ? t.muted
                              : ttStatusColor(t, band.color),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          if (showNote)
            Positioned(
              top: 6,
              right: 5,
              child: Container(
                  width: 7,
                  height: 7,
                  decoration:
                      BoxDecoration(color: t.yellow, shape: BoxShape.circle)),
            ),
        ],
      ),
    );
  }
}

// -- detailed table: full names, scrolls sideways when they do not fit --------------------

/// Days down, periods across with full subject names, room · teacher and
/// a status chip. The day column stays put while the periods scroll; it
/// opens scrolled to the running lesson, and a bar under it shows which
/// periods are on the screen.
class DetailedTable extends StatefulWidget {
  final TimetableController controller;
  final Tokens tok;
  final TtWeek week;
  final double textScale;
  final TtOpen onOpen;

  const DetailedTable({
    super.key,
    required this.controller,
    required this.tok,
    required this.week,
    required this.onOpen,
    this.textScale = 1.0,
  });

  static const double gutterW = 44;
  static const double gap = 4;
  static const double minCellW = 120;

  @override
  State<DetailedTable> createState() => _DetailedTableState();
}

class _DetailedTableState extends State<DetailedTable> {
  final ScrollController _scroll = ScrollController();
  double _cellW = DetailedTable.minCellW;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showFocus());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls so the running (or next) lesson is on the screen, with the
  /// period before it showing too.
  void _showFocus() {
    if (!mounted || !_scroll.hasClients) return;
    final focus = widget.week.focusPeriod;
    if (focus == null) return;
    final idx = widget.week.periods.indexOf(focus);
    if (idx <= 0) return;
    final step = _cellW + DetailedTable.gap;
    final target = ((idx - 1) * step)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.jumpTo(target);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.week;
    final t = widget.tok;
    final c = widget.controller;
    return LayoutBuilder(builder: (context, constraints) {
      final width =
          constraints.maxWidth.isFinite ? constraints.maxWidth : 390.0;
      const gutterW = DetailedTable.gutterW;
      const gap = DetailedTable.gap;
      final n = math.max(1, w.periods.length);
      final viewport = width - gutterW - gap - ttNowRingRoom.horizontal;
      final fitW = ((viewport - gap * (n - 1)) / n).floorToDouble();
      final cellW = math.max(DetailedTable.minCellW, fitW);
      _cellW = cellW;
      final rowH = 84 * widget.textScale;
      final headH = 40 * widget.textScale;
      final gutter = Column(
        spacing: gap,
        children: [
          SizedBox(height: headH, width: gutterW),
          for (final day in w.days)
            _DayGutter(
                day: day,
                isToday: day == w.today,
                width: gutterW,
                height: rowH,
                tok: t),
        ],
      );
      final rows = <Widget>[
        Row(
          spacing: gap,
          children: [
            for (final p in w.periods)
              SizedBox(
                width: cellW,
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: _PeriodHead(
                      period: p,
                      time: c.periodTime(w.weekDays, p),
                      current: p == w.focusPeriod && w.focusKind == 'now',
                      height: headH,
                      wide: true,
                      tok: t),
                ),
              ),
          ],
        ),
      ];
      for (final day in w.days) {
        final span = c.daySpan(w.byDayPeriod[day]);
        final isToday = day == w.today;
        rows.add(Container(
          decoration: BoxDecoration(
            color: isToday ? tintColor(t.text, 0.045) : null,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            spacing: gap,
            children: [
              for (final p in w.periods)
                _cell(day, p, span.contains(p), cellW, rowH,
                    isToday && p == w.focusPeriod ? w.focusKind : ''),
            ],
          ),
        ));
      }
      final scrolls = cellW * n + gap * (n - 1) > viewport + 0.5;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              gutter,
              const SizedBox(width: gap),
              Expanded(
                child: Stack(
                  children: [
                    SingleChildScrollView(
                      controller: _scroll,
                      scrollDirection: Axis.horizontal,
                      padding: ttNowRingRoom,
                      child: Column(
                          spacing: gap,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: rows),
                    ),
                    if (scrolls)
                      Positioned(
                        top: 0,
                        bottom: 0,
                        right: 0,
                        width: 28,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [
                                tintColor(t.bg, 0),
                                t.bg,
                              ]),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (scrolls)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: AnimatedBuilder(
                animation: _scroll,
                builder: (context, _) {
                  final offset = _scroll.hasClients ? _scroll.offset : 0.0;
                  final step = cellW + gap;
                  final first = (offset / step).floor();
                  final last = ((offset + viewport - 1) / step).floor();
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 4,
                    children: [
                      for (var i = 0; i < n; i++)
                        Container(
                          width: 16,
                          height: 4,
                          decoration: BoxDecoration(
                            color: i >= first && i <= last
                                ? t.muted
                                : t.border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
        ],
      );
    });
  }

  Widget _cell(DateTime day, int period, bool inSpan, double cellW,
      double rowH, String focus) {
    final c = widget.controller;
    final t = widget.tok;
    final raw = c.combinedCell(widget.week.byDayPeriod[day]?[period]);
    if (raw == null) {
      return inSpan
          ? _FreeSlot(tok: t, width: cellW, height: rowH, radius: 11)
          : SizedBox(width: cellW, height: rowH);
    }
    final look = c.look(raw, day);
    final over = c.isOver(raw, day, widget.week.now);
    final hasBar = look.bar.isNotEmpty;
    final chip = ttTagChip(t, look);
    final showNote = look.diff.note.isNotEmpty && !look.diff.isChange;
    final isNow = focus == 'now' && !look.cancelled;
    final subjectColor = look.cancelled
        ? t.faint
        : (look.changed.contains('subject') || look.changed.contains('added'))
            ? t.accent
            : over
                ? t.muted
                : t.text;
    return _TileBox(
      tok: t,
      look: look,
      over: over,
      focus: focus,
      radius: 11,
      width: cellW,
      height: rowH,
      onTap: () => widget.onOpen(raw, day),
      child: Stack(
        children: [
          if (hasBar)
            Positioned(
              left: 4,
              top: 10,
              bottom: 10,
              child: Container(
                  width: 3,
                  decoration: BoxDecoration(
                      color: ttStatusColor(t, look.bar),
                      borderRadius: BorderRadius.circular(2))),
            ),
          Positioned(
            left: hasBar ? 13 : 10,
            right: isNow ? 34 : 8,
            top: 8,
            child: Text(
                look.parsed.subject.isEmpty ? '?' : look.parsed.subject,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: subjectColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    decoration:
                        look.cancelled ? TextDecoration.lineThrough : null,
                    decorationColor: t.faint)),
          ),
          Positioned(
            left: hasBar ? 13 : 10,
            right: 8,
            top: 28,
            child: Text.rich(
              ttMetaSpan(c, t, raw, day, look, size: 11.5),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (chip != null)
            Positioned(
                left: hasBar ? 12 : 9, right: 8, bottom: 8,
                child: Align(alignment: Alignment.centerLeft, child: chip)),
          if (isNow)
            Positioned(
              top: 9,
              right: 8,
              child: Text(Strings.get('tt_now').toUpperCase(),
                  style: TextStyle(
                      color: t.text,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700)),
            ),
          if (showNote)
            Positioned(
              top: 7,
              right: 6,
              child: Container(
                  width: 7,
                  height: 7,
                  decoration:
                      BoxDecoration(color: t.yellow, shape: BoxShape.circle)),
            ),
        ],
      ),
    );
  }
}

// -- the week's changes ---------------------------------------------------------------------

/// "Změny v tomto týdnu": every changed or cancelled lesson of the week
/// with what changed. Nothing when the week is as usual.
class WeekChangesCard extends StatelessWidget {
  final TimetableController controller;
  final Tokens tok;
  final Map<DateTime, List<Map<String, Object?>>> weekDays;
  final TtOpen onOpen;

  const WeekChangesCard({
    super.key,
    required this.controller,
    required this.tok,
    required this.weekDays,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final t = tok;
    final items = c.weekChanges(weekDays);
    if (items.isEmpty) return const SizedBox.shrink();
    return Container(
      decoration: BoxDecoration(
        color: t.card,
        border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.fromLTRB(12, 2, 8, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 10, 0, 9),
            child: Row(
              spacing: 8,
              children: [
                Text(Strings.get('tt_week_changes'),
                    style: TextStyle(
                        color: t.text,
                        fontSize: t.fsBody + 0.5,
                        fontWeight: FontWeight.w700)),
                TtChip('${items.length}', color: t.accent, tok: t),
              ],
            ),
          ),
          for (final item in items) _row(item.day, item.raw, item.look),
        ],
      ),
    );
  }

  Widget _row(DateTime day, Map<String, Object?> raw, LessonLook look) {
    final c = controller;
    final t = tok;
    final period = c.periodOf(raw, day);
    final changes = c.changedValues(raw, day);
    final how = <InlineSpan>[TextSpan(text: look.tag)];
    final teacher = changes['teacher'];
    final room = changes['room'];
    if (teacher != null) {
      how.add(const TextSpan(text: ' · '));
      how.addAll(ttOldNew(t, teacherSurname(teacher.usual),
          teacherSurname(teacher.actual), size: 12));
    }
    if (room != null) {
      how.add(const TextSpan(text: ' · '));
      how.addAll(ttOldNew(t, room.usual, room.actual, size: 12));
    }
    if (teacher == null && room == null && look.changed.contains('added')) {
      final meta = [look.parsed.room, teacherSurname(look.parsed.teacher)]
          .where((p) => p.isNotEmpty)
          .join(' · ');
      if (meta.isNotEmpty) how.add(TextSpan(text: ' · $meta'));
    }
    final icon = ttChangeIcon(look);
    return InkWell(
      onTap: () => onOpen(raw, day),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration:
            BoxDecoration(border: Border(top: BorderSide(color: t.border))),
        child: Row(
          spacing: 10,
          children: [
            Container(
              width: 44,
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: t.surface,
                border: Border.all(color: t.border),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                  '${dayName(day, Strings.lang, short: true)}\n'
                  '${period != null ? '$period.' : ''}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: t.muted,
                      fontSize: 11.5,
                      height: 1.25,
                      fontWeight: FontWeight.w700)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    spacing: 6,
                    children: [
                      Flexible(
                        child: Text(
                            look.parsed.subject.isEmpty
                                ? '?'
                                : look.parsed.subject,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: look.cancelled ? t.muted : t.text,
                                fontSize: t.fsBody,
                                fontWeight: FontWeight.w600)),
                      ),
                      if (icon != null) Icon(icon, size: 14, color: t.accent),
                    ],
                  ),
                  Text.rich(
                    TextSpan(
                        style: TextStyle(color: t.muted, fontSize: 12),
                        children: how),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: t.faint),
          ],
        ),
      ),
    );
  }
}
