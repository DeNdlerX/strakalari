import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:app/widgets/app_widgets.dart' as w show dialogWidth;

import '../../l10n/strings.dart';
import '../common/app_tokens.dart';
import '../common/format.dart' show teacherSurname;
import 'timetable_controller.dart';

/// Pieces shared by the timetable's tables, lists and detail sheet.
///
/// Colour rules: blue (the accent) means only "something changed", the
/// lesson running now gets a ring in the text colour, attendance keeps
/// red / orange / green and a note is a yellow dot.

/// Colour of a status key (`absent | late | excused | accent | muted`).
Color ttStatusColor(Tokens t, String key) => switch (key) {
      'absent' => t.red,
      'late' => t.orange,
      'excused' => t.green,
      'accent' => t.accent,
      'muted' => t.muted,
      _ => t.faint,
    };

/// Icon for a change tag, or null.
IconData? ttChangeIcon(LessonLook look) {
  if (look.cancelled || !look.diff.isChange) return null;
  final changed = look.changed;
  if (changed.contains('added')) return Icons.add;
  if (changed.contains('teacher')) return Icons.swap_horiz;
  if (changed.contains('room')) return Icons.place_outlined;
  return Icons.sync_alt;
}

/// Fill of a changed lesson (light blue).
Color ttChangeFill(Tokens t) => tintColor(t.accent, t.isDark ? 0.15 : 0.09);

/// Outline of a changed lesson.
Color ttChangeLine(Tokens t) => tintColor(t.accent, t.isDark ? 0.55 : 0.45);

/// Outline of a cancelled lesson (drawn dashed).
Color ttDashColor(Tokens t) => t.isDark ? const Color(0xFF3A4252) : const Color(0xFFB4C0D2);

/// How far the ring around the lesson running now reaches outside it.
const double ttNowRingWidth = 2;

/// The ring around the lesson running now.
List<BoxShadow> ttNowRing(Tokens t) =>
    [BoxShadow(color: t.text, spreadRadius: ttNowRingWidth, blurRadius: 0)];

/// Room in a scrolling table so the ring of a lesson at its edge isn't cut.
const EdgeInsets ttNowRingRoom = EdgeInsets.fromLTRB(
    ttNowRingWidth, 0, ttNowRingWidth, ttNowRingWidth);

/// A small tinted label: `Suplování`, `Absence`, `2× Odpadá`.
class TtChip extends StatelessWidget {
  final String text;
  final Color color;
  final Tokens tok;
  final IconData? icon;

  /// Neutral grey chip (cancelled, counts) instead of a tinted one.
  final bool neutral;
  final bool inverted;

  const TtChip(this.text,
      {super.key,
      required this.color,
      required this.tok,
      this.icon,
      this.neutral = false,
      this.inverted = false});

  @override
  Widget build(BuildContext context) {
    final fg = inverted ? tok.bg : (neutral ? tok.muted : color);
    final bg = inverted
        ? tok.text
        : (neutral ? tok.overlay : tintColor(color, tok.isDark ? 0.16 : 0.12));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(7)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (icon != null) Icon(icon, size: 13, color: fg),
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: fg,
                    fontSize: tok.fsTiny,
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

/// The chip for a lesson's tag (status, change or cancelled), or null.
Widget? ttTagChip(Tokens t, LessonLook look) {
  if (look.tag.isEmpty) return null;
  return TtChip(look.tag,
      tok: t,
      color: ttStatusColor(t, look.tagColor),
      icon: ttChangeIcon(look),
      neutral: look.tagColor == 'muted' || look.tagColor == 'faint');
}

/// `~~Novák~~ → Horák` spans.
List<InlineSpan> ttOldNew(Tokens t, String old, String now,
        {double size = 12.5, bool boldNew = true}) =>
    [
      TextSpan(
          text: old,
          style: TextStyle(
              color: t.faint,
              decoration: TextDecoration.lineThrough,
              decorationColor: t.faint)),
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Icon(Icons.arrow_forward, size: size, color: t.faint),
        ),
      ),
      TextSpan(
          text: now.isEmpty ? '—' : now,
          style: TextStyle(
              color: t.accent,
              fontWeight: boldNew ? FontWeight.w700 : FontWeight.w600)),
    ];

/// `P12 · Novák` with changed parts as `~~old~~ → new`.
TextSpan ttMetaSpan(TimetableController c, Tokens t,
    Map<String, Object?> raw, DateTime day, LessonLook look,
    {double size = 12.5, bool surnameOnly = true}) {
  final changes = c.changedValues(raw, day);
  final room = look.parsed.room;
  final teacher = surnameOnly
      ? teacherSurname(look.parsed.teacher)
      : look.parsed.teacher;
  final parts = <List<InlineSpan>>[];
  final roomChange = changes['room'];
  if (roomChange != null) {
    parts.add(ttOldNew(t, roomChange.usual, roomChange.actual, size: size));
  } else if (room.isNotEmpty) {
    parts.add([
      TextSpan(
          text: room,
          style: TextStyle(
              color: look.changed.contains('room') ? t.accent : t.text,
              fontWeight: FontWeight.w600))
    ]);
  }
  final teacherChange = changes['teacher'];
  if (teacherChange != null) {
    parts.add(ttOldNew(
        t,
        surnameOnly
            ? teacherSurname(teacherChange.usual)
            : teacherChange.usual,
        surnameOnly
            ? teacherSurname(teacherChange.actual)
            : teacherChange.actual,
        size: size));
  } else if (teacher.isNotEmpty) {
    parts.add([
      TextSpan(
          text: teacher,
          style: TextStyle(
              color: look.changed.contains('teacher') ? t.accent : null,
              fontWeight:
                  look.changed.contains('teacher') ? FontWeight.w700 : null))
    ]);
  }
  final children = <InlineSpan>[];
  for (var i = 0; i < parts.length; i++) {
    if (i > 0) children.add(TextSpan(text: ' · ', style: TextStyle(color: t.faint)));
    children.addAll(parts[i]);
  }
  return TextSpan(
      style: TextStyle(color: t.muted, fontSize: size), children: children);
}

/// Progress of a lesson running now: share done and minutes left.
({double done, int left})? ttNowProgress(
    TimetableController c, Map<String, Object?> raw, DateTime day,
    DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  if (day != today) return null;
  final span = c.lessonSpan(raw, day);
  if (span == null) return null;
  final m = now.hour * 60 + now.minute;
  if (m < span.startMin || m >= span.endMin) return null;
  final len = math.max(1, span.endMin - span.startMin);
  return (done: (m - span.startMin) / len, left: span.endMin - m);
}

/// A thin progress bar in the text colour.
class TtProgress extends StatelessWidget {
  final double value;
  final Tokens tok;
  final double height;
  const TtProgress(
      {super.key, required this.value, required this.tok, this.height = 4});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
          color: tintColor(tok.text, 0.16),
          borderRadius: BorderRadius.circular(height / 2)),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: value.clamp(0.0, 1.0),
        heightFactor: 1,
        child: DecoratedBox(
            decoration: BoxDecoration(
                color: tok.text,
                borderRadius: BorderRadius.circular(height / 2))),
      ),
    );
  }
}

/// A dashed rounded outline (cancelled lessons, free periods).
class TtDashedBorder extends CustomPainter {
  final Color color;
  final double radius;
  final double width;
  const TtDashedBorder(
      {required this.color, required this.radius, this.width = 1.5});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final rect = (Offset.zero & size).deflate(width / 2);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(
            metric.extractPath(d, math.min(d + 4, metric.length)), paint);
        d += 7;
      }
    }
  }

  @override
  bool shouldRepaint(TtDashedBorder old) =>
      old.color != color || old.radius != radius || old.width != width;
}

/// "TEĎ" + "ještě 18 min" over a progress bar.
class TtNowBlock extends StatelessWidget {
  final ({double done, int left}) progress;
  final Tokens tok;
  const TtNowBlock({super.key, required this.progress, required this.tok});

  @override
  Widget build(BuildContext context) {
    final t = tok;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(Strings.get('tt_now').toUpperCase(),
                  style: TextStyle(
                      color: t.text,
                      fontSize: 10.5,
                      letterSpacing: 0.7,
                      fontWeight: FontWeight.w700)),
            ),
            Text(Strings.format('tt_minutes_left', {'n': progress.left}),
                style: TextStyle(
                    color: t.muted,
                    fontSize: t.fsTiny,
                    fontWeight: FontWeight.w600)),
          ],
        ),
        TtProgress(value: progress.done, tok: t),
      ],
    );
  }
}

// -- lesson detail -----------------------------------------------------------------------

/// Opens a lesson's detail: a bottom sheet on phones, a dialog on wide
/// screens.
void showLessonDetail(BuildContext context, TimetableController c, Tokens t,
    Map<String, Object?> raw, DateTime day, DateTime now,
    {required bool narrow}) {
  final body = TtLessonDetail(
      controller: c, tok: t, raw: raw, day: day, now: now);
  final close = TextButton(
      onPressed: () => Navigator.of(context).pop(),
      child: Text(Strings.get('close')));
  if (narrow) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: t.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            body,
            Align(alignment: Alignment.centerRight, child: close),
          ],
        ),
      ),
    );
    return;
  }
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      content: SizedBox(
        width: w.dialogWidth(context, 400),
        child: SingleChildScrollView(child: body),
      ),
      actions: [close],
    ),
  );
}

/// What the lesson detail shows: subject and tag, day and time, the
/// running-lesson progress, teacher / room (old → new when changed),
/// group, topic and the note.
class TtLessonDetail extends StatelessWidget {
  final TimetableController controller;
  final Tokens tok;
  final Map<String, Object?> raw;
  final DateTime day;
  final DateTime now;

  const TtLessonDetail({
    super.key,
    required this.controller,
    required this.tok,
    required this.raw,
    required this.day,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final t = tok;
    final look = c.look(raw, day);
    final detail = c.detail(raw, day);
    final changes = c.changedValues(raw, day);
    final parsed = look.parsed;
    final progress = ttNowProgress(c, raw, day, now);
    final chip = ttTagChip(t, look);

    Widget field(IconData icon, String label, InlineSpan value) => Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.border))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: t.faint),
              const SizedBox(width: 10),
              SizedBox(
                width: 76,
                child: Text(label,
                    style: TextStyle(color: t.faint, fontSize: t.fsSmall)),
              ),
              Expanded(
                child: Text.rich(TextSpan(
                    style: TextStyle(color: t.text, fontSize: t.fsBody),
                    children: [value])),
              ),
            ],
          ),
        );

    InlineSpan value(String key, String current) {
      final change = changes[key];
      if (change != null) {
        return TextSpan(
            children: ttOldNew(t, change.usual, change.actual, size: 14));
      }
      return TextSpan(
          text: current,
          style: look.changed.contains(key)
              ? TextStyle(color: t.accent, fontWeight: FontWeight.w700)
              : null);
    }

    final group = '${raw['group'] ?? ''}';
    final theme = '${raw['theme'] ?? ''}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(detail.subject,
                style: TextStyle(
                    color: look.cancelled ? t.faint : t.text,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    decoration:
                        look.cancelled ? TextDecoration.lineThrough : null,
                    decorationColor: t.faint)),
            ?chip,
          ],
        ),
        const SizedBox(height: 4),
        Text(detail.subtitle,
            style: TextStyle(color: t.muted, fontSize: t.fsBody)),
        const SizedBox(height: 12),
        if (progress != null) ...[
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
            decoration: BoxDecoration(
                color: t.surface,
                border: Border.all(color: t.border),
                borderRadius: BorderRadius.circular(12)),
            child: TtNowBlock(progress: progress, tok: t),
          ),
          const SizedBox(height: 4),
        ],
        if (changes['subject'] case final s?)
          field(Icons.menu_book_outlined, Strings.get('col_subject'),
              TextSpan(children: ttOldNew(t, s.usual, s.actual, size: 14))),
        if (parsed.teacher.isNotEmpty || changes.containsKey('teacher'))
          field(Icons.person_outline, Strings.get('teacher'),
              value('teacher', parsed.teacher)),
        if (parsed.room.isNotEmpty || changes.containsKey('room'))
          field(Icons.place_outlined, Strings.get('room'),
              value('room', parsed.room)),
        if (group.isNotEmpty)
          field(Icons.group_outlined, Strings.get('group'),
              TextSpan(text: group)),
        if (theme.isNotEmpty)
          field(Icons.menu_book_outlined, Strings.get('theme'),
              TextSpan(text: theme)),
        if (detail.changeSummary != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(detail.changeSummary!,
                style: TextStyle(
                    color: t.accent,
                    fontSize: t.fsSmall,
                    fontWeight: FontWeight.bold)),
          ),
        if (detail.note != null) ...[
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Color.alphaBlend(tintColor(t.yellow, 0.09), t.surface),
              border: Border.all(color: tintColor(t.yellow, 0.35)),
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outlined, size: 18, color: t.yellow),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(TextSpan(
                    style: TextStyle(color: t.text, fontSize: t.fsBody),
                    children: [
                      TextSpan(
                          text: '${Strings.get('note_label')}\n',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      TextSpan(text: detail.note!),
                    ],
                  )),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}
