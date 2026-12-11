// Wake-up alarm scheduling before the first lesson and Android home-screen widget data.
//
// Pure scheduling logic (usable on desktop and tests) with [syncAndroid]
// pushing two-week alarm queues and date-stamped widget data to the native
// Android bridge so both operate even when Dart is not running.
import 'dart:convert';

import 'package:clock/clock.dart';

import 'bakalari/events.dart' show SchoolEvent;
import 'i18n.dart';
import 'models.dart';
import 'planning/planned_skips.dart';
import 'planning/schedule.dart';
import 'planning/school_presets.dart';
import 'storage/helpers.dart';

/// Default ``wakeup_minutes_before``.
const int defaultWakeupMinutes = 60;

/// Bounds for ``wakeup_minutes_before``.
const int minWakeupMinutes = 1;
const int maxWakeupMinutes = 720;

/// Days ahead the alarm queue covers (the phone rings them without the app).
const int alarmHorizonDays = 14;

/// Days the widget can show: from this week's Monday on.
const int widgetSpanDays = 21;

/// Default maximum number of upcoming ordered lunches displayed by the
/// lunches home-screen widget.
const int lunchesWidgetLimit = 5;

/// Days ahead the ordered-lunches widget payload covers so it can advance
/// across days without Dart running.
const int lunchesWidgetHorizonDays = 30;

/// Config keys the widget data or the alarms depend on (others need no sync).
const Set<String> phoneConfigKeys = {
  'wakeup_enabled',
  'wakeup_minutes_before',
  'wakeup_skip_dates',
  'planned_skips',
  'school_preset_id',
  'user_free_days',
  'holidays',
  'forced_school_days',
  'language',
  'theme',
  'use_strava',
  // The morning brief's queue goes along (morning_brief.dart).
  'morning_brief_enabled',
  'morning_brief_time',
  'morning_brief_items',
};

/// Whether the widgets draw dark: they follow the app's own theme
/// (config `theme`, dark by default), not the phone's dark mode.
bool widgetDark(Map<String, Object?>? config) =>
    '${config?['theme'] ?? 'dark'}'.trim().toLowerCase() != 'light';

/// A lesson known only by its start (the stable timetable has no end times).
const int _lessonMin = 45;
final RegExp _startRe = RegExp(r'(\d{1,2}):(\d{2})');

const Map<String, List<String>> _dayNames = {
  'cs': ['Pondělí', 'Úterý', 'Středa', 'Čtvrtek', 'Pátek', 'Sobota', 'Neděle'],
  'en': [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ],
};

const Map<String, List<String>> _shortDayNames = {
  'cs': ['Po', 'Út', 'St', 'Čt', 'Pá', 'So', 'Ne'],
  'en': ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
};

final RegExp _widgetAllergensRe = RegExp(
  r'\(\s*(\d{1,2}[a-z]?(?:\s*,\s*\d{1,2}[a-z]?)*)\s*\)\s*$',
);

/// Default minute of day when lunch is considered finished on a day without
/// lessons (15:00, matching `status_notification.lunchSwitch`).
const int _defaultLunchOverMin = 15 * 60;

/// Lunch is eaten in the first free period after this one when lessons follow.
const int _widgetLunchAfterPeriod = 4;

/// Attendance statuses -> (widget badge key, row status the widget colors by).
const Map<String, (String, String)> _statusRows = {
  'cancelled': ('widget_cancelled', 'cancelled'),
  'absent': ('widget_absent', 'absent'),
  'excused': ('widget_excused', 'excused'),
  'late': ('widget_late', 'late'),
  'soon': ('widget_left_early', 'late'),
  'early': ('widget_left_early', 'late'),
};

Map<String, Object?> _strMap(Object? value) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) {
    return {for (final e in value.entries) '${e.key}': e.value};
  }
  return {};
}

/// One wake-up alarm, [minutesBefore] ahead of the day's first lesson.
class WakeupAlarm {
  final DateTime day;
  final DateTime alarmDt;
  final DateTime lessonStartDt;
  final int? period;
  final String subject;
  final String room;
  final int minutesBefore;

  const WakeupAlarm({
    required this.day,
    required this.alarmDt,
    required this.lessonStartDt,
    required this.period,
    required this.subject,
    required this.room,
    required this.minutesBefore,
  });

  /// The day the alarm rings: [day] itself, or the day before when
  /// [minutesBefore] reaches back past midnight.
  DateTime get ringDay => DateTime(alarmDt.year, alarmDt.month, alarmDt.day);

  String _hhmm(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  String get alarmTimeLabel => _hhmm(alarmDt);
  String get lessonTimeLabel => _hhmm(lessonStartDt);

  @override
  bool operator ==(Object other) =>
      other is WakeupAlarm &&
      other.day == day &&
      other.alarmDt == alarmDt &&
      other.lessonStartDt == lessonStartDt &&
      other.period == period &&
      other.subject == subject &&
      other.room == room &&
      other.minutesBefore == minutesBefore;

  @override
  int get hashCode => Object.hash(
    day,
    alarmDt,
    lessonStartDt,
    period,
    subject,
    room,
    minutesBefore,
  );
}

/// ``wakeup_minutes_before`` as a whole number within ``[1, 720]``.
int clampWakeupMinutes(
  Object? value, [
  int defaultValue = defaultWakeupMinutes,
]) {
  try {
    final parsed = double.parse(
      '$value'.trim().replaceAll(',', '.'),
    ).truncate();
    return parsed.clamp(minWakeupMinutes, maxWakeupMinutes);
  } catch (_) {
    return defaultValue;
  }
}

/// Days the user switched the alarm off for (``wakeup_skip_dates``).
Set<DateTime> skippedDays(Map<String, Object?>? config) {
  final raw = (config ?? {})['wakeup_skip_dates'] ?? [];
  final out = <DateTime>{};
  if (raw is List) {
    for (final value in raw) {
      final parsed = DateTime.tryParse('$value');
      if (parsed != null) {
        out.add(DateTime(parsed.year, parsed.month, parsed.day));
      }
    }
  }
  return out;
}

/// ``wakeup_skip_dates`` with [day] added or removed; past days dropped.
List<String> withSkippedDay(
  Map<String, Object?>? config,
  DateTime day,
  bool skip, [
  DateTime? today,
]) {
  final todayDate = today ?? clock.now();
  final todayDay = DateTime(todayDate.year, todayDate.month, todayDate.day);
  final dayOnly = DateTime(day.year, day.month, day.day);
  final days = {
    for (final d in skippedDays(config))
      if (!d.isBefore(todayDay)) d,
  };
  if (skip) {
    days.add(dayOnly);
  } else {
    days.remove(dayOnly);
  }
  String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
  return [for (final d in days.toList()..sort()) iso(d)];
}

// -- timetable access ------------------------------------------------------
// (Private in Python; public here because status_notification.dart uses
// them too, and Dart privacy is per library. Python names in parentheses.)

/// Lesson number (the timetable view's rule: the clock text, else the row).
/// (Python: ``_period_of``.)
int? periodOf(Map<String, Object?> raw, Object? day) {
  final parsed = Lesson.fromLegacy(raw, day);
  var num = extractLessonNum(parsed.time) ?? parsed.period;
  try {
    return num != null ? int.parse('$num') : null;
  } catch (_) {
    return null;
  }
}

/// True for a cancelled lesson row. (Python: ``_cancelled``.)
bool isCancelledLesson(Map<String, Object?> raw, Object? day) =>
    Lesson.fromLegacy(raw, day).status.toLowerCase() == 'cancelled';

/// ``{date: lessons}`` from cache keys in any accepted day format.
/// (Python: ``_index_days``.)
Map<DateTime, List<Map<String, Object?>>> indexDays(
  Map<String, Object?>? timetable,
) {
  final out = <DateTime, List<Map<String, Object?>>>{};
  for (final entry in (timetable ?? {}).entries) {
    final day = parseCzDate(entry.key);
    if (day != null && entry.value is List) {
      out[DateTime(day.year, day.month, day.day)] = [
        for (final r in (entry.value as List))
          if (r is Map) _strMap(r),
      ];
    }
  }
  return out;
}

/// The day's lessons; past the cached weeks, the stable timetable's.
///
/// A day missing from a week that was loaded (other days of it cached)
/// had no lessons, e.g. a holiday or a day off the school calendar lacks:
/// it stays empty instead of getting the stable timetable.
/// (Python: ``_lessons_for``.)
List<Map<String, Object?>> lessonsFor(
  Map<DateTime, List<Map<String, Object?>>> days,
  DateTime day,
  Map<(int, int), Object?>? stableBaseline,
) {
  final dayOnly = DateTime(day.year, day.month, day.day);
  if (days.containsKey(dayOnly)) return days[dayOnly]!;
  final monday = addDays(dayOnly, -(dayOnly.weekday - 1));
  if ([
    for (var i = 0; i < 7; i++) addDays(monday, i),
  ].any(days.containsKey)) {
    return [];
  }
  if (stableBaseline != null && dayOnly.weekday <= 5) {
    final week = stableTemplateWeek(stableBaseline, monday);
    return [for (final r in (week[dayOnly] ?? [])) _strMap(r)];
  }
  return [];
}

/// A lesson number's usual clock: minutes since midnight plus its label.
class PeriodSlot {
  final int start;
  final int end;
  final String label;

  const PeriodSlot(this.start, this.end, this.label);
}

/// The most common clock of each lesson number across the cached weeks.
/// (Python: ``_period_slots``.)
Map<int, PeriodSlot> periodSlots(
  Map<DateTime, List<Map<String, Object?>>> days,
) {
  final counts = <int, Map<(int, int, String), int>>{};
  for (final entry in days.entries) {
    for (final raw in entry.value) {
      final period = periodOf(raw, entry.key);
      final clock = lessonClock(raw, entry.key);
      if (period == null || clock == null) continue;
      final label = shortTime(Lesson.fromLegacy(raw, entry.key).time);
      final key = (clock.$1, clock.$2, label);
      counts.putIfAbsent(period, () => {})[key] =
          (counts[period]![key] ?? 0) + 1;
    }
  }
  return {
    for (final entry in counts.entries)
      entry.key: (() {
        final best = entry.value.entries
            .reduce((a, b) => a.value >= b.value ? a : b)
            .key;
        return PeriodSlot(best.$1, best.$2, best.$3);
      })(),
  };
}

/// ``(start, end)`` minutes. A lesson without its own range takes its
/// number's usual one, else its start alone (``1 (8:00)`` in the stable
/// timetable). (Python: ``_clock_of``.)
(int, int)? clockOf(
  Map<String, Object?> raw,
  DateTime day,
  int? period,
  Map<int, PeriodSlot> slots,
) {
  var clock = lessonClock(raw, day);
  if (clock == null && period != null && slots.containsKey(period)) {
    final slot = slots[period]!;
    clock = (slot.start, slot.end);
  }
  if (clock == null) {
    final match = _startRe.firstMatch(Lesson.fromLegacy(raw, day).time);
    if (match != null &&
        int.parse(match.group(1)!) < 24 &&
        int.parse(match.group(2)!) < 60) {
      final start =
          int.parse(match.group(1)!) * 60 + int.parse(match.group(2)!);
      clock = (start, start + _lessonMin);
    }
  }
  return clock;
}

// -- wake-up alarm -----------------------------------------------------------

/// True when a planned absence covers lesson [period] on [day].
///
/// The planner's rule: ``start_period`` limits the first day, ``end_period``
/// the last, the days between are whole; a lesson without a number counts
/// as covered. (Python: ``_planned_off``.)
bool plannedOff(DateTime day, int? period, List<Map<String, Object?>> planned) {
  final dayOnly = DateTime(day.year, day.month, day.day);
  for (final entry in planned) {
    if (entryCovers(entry, dayOnly, period)) return true;
  }
  return false;
}

/// ``(start minutes, period, lesson)`` of the day's first attended lesson.
/// (Python: ``_first_lesson``.)
({int start, int? period, Map<String, Object?> lesson})? firstLesson(
  List<Map<String, Object?>> lessons,
  DateTime day,
  List<Map<String, Object?>> planned,
  Map<int, PeriodSlot> slots,
) {
  ((int, int), int?, Map<String, Object?>)? best;
  for (final raw in lessons) {
    if (isCancelledLesson(raw, day)) continue;
    final period = periodOf(raw, day);
    if (plannedOff(day, period, planned)) continue;
    final clock = clockOf(raw, day, period, slots);
    if (clock == null) continue;
    final key = (clock.$1, period ?? 99);
    if (best == null ||
        key.$1 < best.$1.$1 ||
        (key.$1 == best.$1.$1 && key.$2 < best.$1.$2)) {
      best = (key, period, raw);
    }
  }
  if (best == null) return null;
  return (start: best.$1.$1, period: best.$2, lesson: best.$3);
}

/// Each day's alarm, from what all of them share: the minutes, the school
/// calendar, the planned absences, the student's own school events and the
/// timetable (read once).
class DayAlarms {
  final int minutes;
  final Set<DateTime> freeDays;
  final List<Map<String, Object?>> planned;
  final Map<DateTime, List<Map<String, Object?>>> days;
  final Map<int, PeriodSlot> slots;
  final Map<(int, int), Object?>? stableBaseline;
  final List<SchoolEvent> events;

  DayAlarms(
    Map<String, Object?>? timetable,
    Map<String, Object?> cfg, [
    this.stableBaseline,
    Iterable<SchoolEvent>? events,
  ]) : events = [...?events],
       minutes = clampWakeupMinutes(cfg['wakeup_minutes_before']),
       freeDays = _freeDaysOf(cfg),
       planned = loadPlannedSkips(cfg),
       days = indexDays(timetable),
       slots = periodSlots(indexDays(timetable));

  static Set<DateTime> _freeDaysOf(Map<String, Object?> cfg) {
    try {
      return effectiveCalendar(cfg, clip: false).dates;
    } catch (_) {
      // A broken calendar must not stop the alarm.
      return {};
    }
  }

  /// [day]'s alarm whether or not it is skipped or past; null on a
  /// free day, a day without an attended lesson or a day the student's
  /// events take whole.
  WakeupAlarm? alarm(DateTime day) {
    final dayOnly = DateTime(day.year, day.month, day.day);
    if (freeDays.contains(dayOnly)) return null;
    if (events.any((e) => e.takesDay(dayOnly))) return null;
    final lessons = lessonsFor(days, dayOnly, stableBaseline);
    final first = firstLesson(lessons, dayOnly, planned, slots);
    if (first == null || _eventsTakeAll(lessons, dayOnly)) return null;
    final lessonDt = DateTime(
      dayOnly.year,
      dayOnly.month,
      dayOnly.day,
      first.start ~/ 60,
      first.start % 60,
    );
    final parsed = Lesson.fromLegacy(first.lesson, dayOnly);
    return WakeupAlarm(
      day: dayOnly,
      alarmDt: lessonDt.subtract(Duration(minutes: minutes)),
      lessonStartDt: lessonDt,
      period: first.period,
      subject: parsed.subject.isNotEmpty ? parsed.subject : '?',
      room: parsed.room,
      minutesBefore: minutes,
    );
  }

  /// Whether the student's events take every lesson of [day] they would
  /// attend (a trip from the first lesson to the last).
  bool _eventsTakeAll(List<Map<String, Object?>> lessons, DateTime day) {
    if (events.isEmpty) return false;
    for (final raw in lessons) {
      if (isCancelledLesson(raw, day)) continue;
      final period = periodOf(raw, day);
      if (plannedOff(day, period, planned)) continue;
      final clock = clockOf(raw, day, period, slots);
      final taken = events.any((e) => e.takesLesson(day,
          period: period, start: clock?.$1, end: clock?.$2));
      if (!taken) return false;
    }
    return true;
  }
}

/// The wake-up alarms from [now] up to [horizonDays] ahead, earliest first.
///
/// One per school day, ``wakeup_minutes_before`` ahead of the first lesson
/// actually attended: cancelled lessons and planned absences don't count,
/// free days (school calendar), days the student's [schoolEvents] take
/// whole and ``wakeup_skip_dates`` get none. Past the cached weeks the
/// stable timetable stands in. Alarms already past are left out; empty
/// while the alarm is off.
List<WakeupAlarm> upcomingWakeupAlarms(
  Map<String, Object?>? timetable, {
  Map<String, Object?>? config,
  DateTime? now,
  Map<(int, int), Object?>? stableBaseline,
  Iterable<SchoolEvent>? schoolEvents,
  int horizonDays = alarmHorizonDays,
}) {
  final cfg = config ?? {};
  if (!_truthy(cfg['wakeup_enabled'])) return [];
  now = now ?? clock.now();
  final skipped = skippedDays(cfg);
  final planner = DayAlarms(timetable, cfg, stableBaseline, schoolEvents);
  final alarms = <WakeupAlarm>[];
  final today = DateTime(now.year, now.month, now.day);
  for (var ahead = 0; ahead <= (horizonDays < 0 ? 0 : horizonDays); ahead++) {
    final day = addDays(today, ahead);
    if (skipped.contains(day)) continue;
    final alarm = planner.alarm(day);
    if (alarm != null && alarm.alarmDt.isAfter(now)) {
      alarms.add(alarm);
    }
  }
  return alarms;
}

/// The skipped days a "wake me" button can still give an alarm back to,
/// earliest first, each with that alarm (null when the day has none now).
///
/// A day drops out once its alarm would have rung (no button lingering
/// through the afternoon), a day without an alarm once it has come.
List<(DateTime, WakeupAlarm?)> upcomingSkippedDays(
  Map<String, Object?>? timetable, {
  Map<String, Object?>? config,
  DateTime? now,
  Map<(int, int), Object?>? stableBaseline,
  Iterable<SchoolEvent>? schoolEvents,
}) {
  final cfg = config ?? {};
  now = now ?? clock.now();
  final planner = DayAlarms(timetable, cfg, stableBaseline, schoolEvents);
  final today = DateTime(now.year, now.month, now.day);
  final out = <(DateTime, WakeupAlarm?)>[];
  final skipped = skippedDays(cfg).toList()..sort();
  for (final day in skipped) {
    if (day.isBefore(today)) continue;
    final alarm = planner.alarm(day);
    final stillAhead = alarm != null
        ? alarm.alarmDt.isAfter(now)
        : day.isAfter(today);
    if (stillAhead) out.add((day, alarm));
  }
  return out;
}

/// The next wake-up alarm, or null (see [upcomingWakeupAlarms]).
WakeupAlarm? nextWakeupAlarm(
  Map<String, Object?>? timetable, {
  Map<String, Object?>? config,
  DateTime? now,
  Map<(int, int), Object?>? stableBaseline,
  Iterable<SchoolEvent>? schoolEvents,
}) {
  final alarms = upcomingWakeupAlarms(
    timetable,
    config: config,
    now: now,
    stableBaseline: stableBaseline,
    schoolEvents: schoolEvents,
  );
  return alarms.isEmpty ? null : alarms.first;
}

/// The weekday (Monday = 0) to hand the phone's Clock app, null for a plain
/// alarm.
///
/// The Clock app takes a time but no date: a plain alarm rings at the next
/// HH:MM, within a day. An alarm further ahead (Monday's, asked on Friday)
/// only lands on its day as a weekly alarm on the weekday it rings (the
/// evening before the lesson when the minutes reach back past midnight).
int? clockAppWeekday(WakeupAlarm alarm, [DateTime? now]) {
  now = now ?? clock.now();
  return alarm.alarmDt.difference(now) >= const Duration(days: 1)
      ? alarm.ringDay.weekday - 1
      : null;
}

/// What ``AlarmReceiver`` rings: epoch ms (alarm, lesson start) and texts.
List<Map<String, Object?>> alarmQueue(
  List<WakeupAlarm> alarms, {
  String? lang,
}) {
  final queue = <Map<String, Object?>>[];
  for (final alarm in alarms) {
    final bits = [
      if (alarm.period != null)
        t('wakeup_alarm_period', lang: lang, args: {'n': alarm.period})
      else
        t('wakeup_alarm_first', lang: lang),
    ];
    if (alarm.room.isNotEmpty) {
      bits.add(t('wakeup_alarm_room', lang: lang, args: {'room': alarm.room}));
    }
    queue.add({
      'at': alarm.alarmDt.millisecondsSinceEpoch,
      'lesson': alarm.lessonStartDt.millisecondsSinceEpoch,
      'title': t(
        'wakeup_alarm_title',
        lang: lang,
        args: {'subject': alarm.subject, 'time': alarm.lessonTimeLabel},
      ),
      'text': bits.join(' · '),
    });
  }
  return queue;
}

// -- home-screen widget ------------------------------------------------------

List<String> _unique(Iterable<Object?> values) {
  final out = <String>[];
  for (final value in values) {
    final text = '$value'.trim();
    if (text.isNotEmpty && !out.contains(text)) out.add(text);
  }
  return out;
}

String _lessonsLabel(int count, String lang) {
  final String key;
  if (count == 1) {
    key = 'widget_lessons_one';
  } else if (count >= 2 && count <= 4) {
    key = 'widget_lessons_few';
  } else {
    key = 'widget_lessons_many';
  }
  return t(key, lang: lang, args: {'n': count});
}

/// One widget row; split-group lessons sharing a period are joined.
Map<String, Object?> _lessonRow(
  List<Map<String, Object?>> raws,
  DateTime day,
  int? period,
  Map<int, PeriodSlot> slots,
  Map<(int, int), Object?>? stableBaseline,
  bool stableComplete,
  String lang, {
  bool splitMeta = false,
}) {
  final active = [
    for (final r in raws)
      if (!isCancelledLesson(r, day)) r,
  ];
  final shown = active.isEmpty ? raws : active;
  final parsedAll = [for (final r in shown) Lesson.fromLegacy(r, day)];
  final parsed = parsedAll.first;
  final status = parsed.status.toLowerCase();
  final String badge;
  final String rowStatus;
  if (_statusRows.containsKey(status)) {
    badge = t(_statusRows[status]!.$1, lang: lang);
    rowStatus = _statusRows[status]!.$2;
  } else {
    Set<String> changed;
    try {
      final diff = classifyLesson(
        shown.first,
        day,
        stableBaseline ?? {},
        stableComplete,
      );
      changed = diff.isChange ? diff.changed.toSet() : {};
    } catch (_) {
      // An unclassifiable lesson is shown plain.
      changed = {};
    }
    if (changed.isEmpty) {
      badge = '';
      rowStatus = 'normal';
    } else {
      final String badgeKey;
      if (changed.contains('added')) {
        badgeKey = 'widget_added';
      } else if (changed.contains('teacher')) {
        badgeKey = 'widget_substitution';
      } else if (changed.contains('room') &&
          changed.difference({'room', 'notice'}).isEmpty) {
        badgeKey = 'widget_room_change';
      } else {
        badgeKey = 'widget_change';
      }
      badge = t(badgeKey, lang: lang);
      rowStatus = 'change';
    }
  }
  final clock = clockOf(shown.first, day, period, slots);
  var timeLabel = shortTime(parsed.time);
  if (period != null &&
      slots.containsKey(period) &&
      (timeLabel.isEmpty || lessonClock(shown.first, day) == null)) {
    timeLabel = slots[period]!.label; // the full range, not just "8:00"
  }
  final rooms = _unique([for (final p in parsedAll) p.room]).join(', ');
  final teachers = _unique([
    for (final p in parsedAll) teacherSurname(p.teacher),
  ]).join(', ');
  return {
    'kind': 'lesson',
    'period': period != null ? '$period.' : '',
    'time': timeLabel,
    'subject': _unique([
      for (final p in parsedAll) p.subject,
    ]).join(' / ').ifEmpty('?'),
    'meta': [
      for (final part in [rooms, teachers])
        if (part.isNotEmpty) part,
    ].join(' · '),
    'badge': badge,
    'status': rowStatus,
    'start': clock != null ? clock.$1 : -1,
    'end': clock != null ? clock.$2 : -1,
    if (splitMeta) 'room': rooms,
    if (splitMeta) 'teacher': teachers,
  };
}

/// The day's widget rows: lessons in period order with the free periods
/// between them (from period 1, or 0 when the day has one) as empty
/// ``"pause"`` rows; lessons without a number come last. [splitMeta] also
/// gives each lesson its ``"room"`` and ``"teacher"`` (the parts of
/// ``"meta"``) on their own.
List<Map<String, Object?>> buildWidgetDayRows(
  List<Object?> lessons,
  DateTime day, {
  Map<int, PeriodSlot>? slots,
  Map<(int, int), Object?>? stableBaseline,
  bool stableComplete = false,
  String? lang,
  bool splitMeta = false,
}) {
  lang = (lang ?? getLanguage()) == 'en' ? 'en' : 'cs';
  final clean = [
    for (final r in lessons)
      if (r is Map) _strMap(r),
  ];
  slots = slots ?? periodSlots({day: clean});
  final byPeriod = <int, List<Map<String, Object?>>>{};
  final unnumbered = <Map<String, Object?>>[];
  for (final raw in clean) {
    final period = periodOf(raw, day);
    if (period == null) {
      unnumbered.add(raw);
    } else {
      byPeriod.putIfAbsent(period, () => []).add(raw);
    }
  }
  final rows = <Map<String, Object?>>[];
  if (byPeriod.isNotEmpty) {
    final keys = byPeriod.keys.toList()..sort();
    final minPeriod = keys.first < 1 ? keys.first : 1;
    for (var period = minPeriod; period <= keys.last; period++) {
      if (byPeriod.containsKey(period)) {
        rows.add(
          _lessonRow(
            byPeriod[period]!,
            day,
            period,
            slots,
            stableBaseline,
            stableComplete,
            lang,
            splitMeta: splitMeta,
          ),
        );
        continue;
      }
      final slot = slots[period];
      rows.add({
        'kind': 'pause',
        'period': '$period.',
        'time': slot != null ? slot.label : '',
        'subject': '',
        'meta': '',
        'badge': '',
        'status': 'pause',
        'start': -1,
        'end': -1,
      });
    }
  }
  for (final raw in unnumbered) {
    rows.add(
      _lessonRow([raw], day, null, slots, stableBaseline, stableComplete, lang,
          splitMeta: splitMeta),
    );
  }
  return rows;
}

/// The home-screen widget's data (JSON-serializable).
///
/// Days run from this week's Monday for three weeks (weekends only with
/// lessons). Nothing in it says "today" or "now": each day carries its ISO
/// date and each lesson its clock minutes, and the widget picks the day to
/// show and highlights the running / next lesson itself.
Map<String, Object?> buildWidgetPayload(
  Map<String, Object?>? timetable, {
  Map<String, Object?>? config,
  DateTime? now,
  Map<(int, int), Object?>? stableBaseline,
  bool stableComplete = false,
  String? lang,
}) {
  now = now ?? clock.now();
  lang = (lang ?? getLanguage()) == 'en' ? 'en' : 'cs';
  Set<DateTime> freeDays;
  Map<DateTime, String> freeLabels;
  try {
    final calendar = effectiveCalendar(config ?? {}, clip: false);
    freeDays = calendar.dates;
    freeLabels = calendar.labels;
  } catch (_) {
    // A broken calendar must not hide the timetable.
    freeDays = {};
    freeLabels = {};
  }
  final days = indexDays(timetable);
  final slots = periodSlots(days);
  final names = _dayNames[lang]!;
  final today = DateTime(now.year, now.month, now.day);
  final monday = addDays(today, -(today.weekday - 1));

  final out = <Map<String, Object?>>[];
  for (var offset = 0; offset < widgetSpanDays; offset++) {
    final day = addDays(monday, offset);
    final lessons = lessonsFor(days, day, stableBaseline);
    if (day.weekday >= 6 && lessons.isEmpty) continue;
    final rows = buildWidgetDayRows(
      lessons,
      day,
      slots: slots,
      stableBaseline: stableBaseline,
      stableComplete: stableComplete,
      lang: lang,
    );
    final taught = [
      for (final r in rows)
        if (r['kind'] == 'lesson' && r['status'] != 'cancelled') r,
    ];
    final free = freeDays.contains(day);
    final String subtitle;
    if (free) {
      subtitle = freeLabels[day] ?? t('widget_day_off', lang: lang);
    } else if (taught.isNotEmpty) {
      subtitle = _lessonsLabel(taught.length, lang);
    } else {
      subtitle = t('widget_no_lessons', lang: lang);
    }
    final ends = [
      for (final r in taught)
        if ((r['end'] as int) >= 0) r['end'] as int,
    ];
    String two(int n) => n.toString().padLeft(2, '0');
    out.add({
      'iso':
          '${day.year.toString().padLeft(4, '0')}-${two(day.month)}-${two(day.day)}',
      'label': '${names[day.weekday - 1]} ${day.day}. ${day.month}.',
      'subtitle': subtitle,
      'free': free,
      'taught': taught.length,
      'end': ends.isEmpty ? -1 : ends.reduce((a, b) => a > b ? a : b),
      'rows': rows,
    });
  }
  return {
    'today': t('widget_today', lang: lang),
    'tomorrow': t('widget_tomorrow', lang: lang),
    'empty': t(
      days.isEmpty ? 'widget_no_data' : 'widget_no_lessons',
      lang: lang,
    ),
    'days': out,
    'dark': widgetDark(config),
  };
}

String _cleanWidgetMealText(Object? name) {
  final raw = name == null ? '' : '$name';
  if (raw.trim().isEmpty) return '';
  var text = raw.replaceAllMapped(
    RegExp(r',(\S)'),
    (m) => ', ${m.group(1)}',
  );
  text = text
      .replaceAll(RegExp(r'\s+\)'), ')')
      .replaceAllMapped(RegExp(r'(\S)\('), (m) => '${m.group(1)} (');
  text = _widgetAllergensRe.firstMatch(text.trim()) != null
      ? text.trim().replaceAll(_widgetAllergensRe, '')
      : text.trim();
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  while (text.endsWith(',') || text.endsWith(';')) {
    text = text.substring(0, text.length - 1).trim();
  }
  if (text.isEmpty) return '';
  return text[0].toUpperCase() + text.substring(1);
}

int _lunchOverMinuteForDay(
  DateTime day,
  Map<DateTime, List<Map<String, Object?>>> days,
  Map<int, PeriodSlot> slots,
  Map<(int, int), Object?>? stableBaseline,
) {
  final dayOnly = DateTime(day.year, day.month, day.day);
  final lessons = [
    for (final raw in lessonsFor(days, dayOnly, stableBaseline))
      if (!isCancelledLesson(raw, dayOnly)) raw,
  ];
  if (lessons.isEmpty) return _defaultLunchOverMin;
  final taught = <int, (int, int)?>{};
  final ends = <int>[];
  for (final raw in lessons) {
    final period = periodOf(raw, dayOnly);
    final clock = clockOf(raw, dayOnly, period, slots);
    if (clock != null) ends.add(clock.$2);
    if (period != null && !taught.containsKey(period)) {
      taught[period] = clock;
    }
  }
  final maxTaught =
      taught.isEmpty ? 0 : taught.keys.reduce((a, b) => a > b ? a : b);
  final gaps = [
    for (var p = _widgetLunchAfterPeriod + 1; p < maxTaught; p++)
      if (!taught.containsKey(p)) p,
  ];
  if (gaps.isNotEmpty) {
    final gap = gaps.first;
    if (slots.containsKey(gap)) return slots[gap]!.end;
    final afterPeriods = [
      for (final p in taught.keys)
        if (p > gap) p,
    ]..sort();
    final after = taught[afterPeriods.first];
    if (after != null) return after.$1;
  }
  return ends.isEmpty
      ? _defaultLunchOverMin
      : ends.reduce((a, b) => a > b ? a : b);
}

/// The ordered-lunches home-screen widget's data (JSON-serializable).
///
/// Lists upcoming days (from today through [lunchesWidgetHorizonDays] ahead)
/// with a real ordered meal on Strava. Each item carries its ISO date, short
/// weekday+date label, cleaned meal name, optional soup line, and the minute of
/// the day (`over`) when that day's lunch ends so the native Android widget
/// rolls past today's finished lunch and advances "Today" / "Tomorrow" even
/// when Dart is not running.
Map<String, Object?> buildLunchesWidgetPayload(
  Map<String, Object?>? food,
  Map<String, Object?>? webOrders, {
  Map<String, Object?>? soups,
  Map<String, Object?>? timetable,
  Map<String, Object?>? config,
  Map<(int, int), Object?>? stableBaseline,
  DateTime? now,
  String? lang,
  int limit = lunchesWidgetLimit,
}) {
  now = now ?? clock.now();
  final effectiveLang = (lang ?? getLanguage()) == 'en' ? 'en' : 'cs';
  final cfg = config ?? const <String, Object?>{};
  final stravaOn = _truthy(cfg.containsKey('use_strava') ? cfg['use_strava'] : true);
  final effectiveLimit = limit < 1 ? lunchesWidgetLimit : limit;

  final base = <String, Object?>{
    'title': t('widget_lunches_title', lang: effectiveLang),
    'today': t('widget_today', lang: effectiveLang),
    'tomorrow': t('widget_tomorrow', lang: effectiveLang),
    'count_one': t('widget_lunches_count_one', lang: effectiveLang),
    'count_few': t('widget_lunches_count_few', lang: effectiveLang),
    'count_many': t('widget_lunches_count_many', lang: effectiveLang),
    'limit': effectiveLimit,
    'dark': widgetDark(config),
  };
  if (!stravaOn) {
    return {
      ...base,
      'empty': t('widget_lunches_disabled', lang: effectiveLang),
      'items': <Map<String, Object?>>[],
    };
  }

  final canonFood = <String, Map<String, String>>{};
  for (final e in (food ?? const <String, Object?>{}).entries) {
    if (e.value is! Map) continue;
    final canon = canonicalDayKey(e.key);
    final meals = canonFood.putIfAbsent(canon, () => {});
    for (final m in (e.value as Map).entries) {
      meals['${m.key}'] = '${m.value}';
    }
  }
  final canonOrders = <String, String>{};
  for (final e in (webOrders ?? const <String, Object?>{}).entries) {
    final val = '${e.value ?? ''}'.trim();
    if (val.isEmpty || val.contains('&-1&')) continue;
    canonOrders[canonicalDayKey(e.key)] = val;
  }
  final canonSoups = <String, String>{};
  for (final e in (soups ?? const <String, Object?>{}).entries) {
    final val = '${e.value ?? ''}'.trim();
    if (val.isEmpty) continue;
    canonSoups[canonicalDayKey(e.key)] = val;
  }

  final today = DateTime(now.year, now.month, now.day);
  final horizon = addDays(today, lunchesWidgetHorizonDays);
  final ttDays = indexDays(timetable);
  final slots = periodSlots(ttDays);
  final shortNames = _shortDayNames[effectiveLang]!;

  final entries = <(DateTime, String, String)>[];
  for (final e in canonOrders.entries) {
    final parsed = parseCzDate(e.key);
    if (parsed == null) continue;
    final dayOnly = DateTime(parsed.year, parsed.month, parsed.day);
    if (dayOnly.isBefore(today) || dayOnly.isAfter(horizon)) continue;
    entries.add((dayOnly, e.key, e.value));
  }
  entries.sort((a, b) => a.$1.compareTo(b.$1));

  String two(int n) => n.toString().padLeft(2, '0');
  final items = <Map<String, Object?>>[];
  for (final (day, canon, mealId) in entries) {
    final rawName = canonFood[canon]?[mealId];
    var meal = _cleanWidgetMealText(rawName);
    var soup = _cleanWidgetMealText(canonSoups[canon]);
    if (soup.isEmpty && meal.contains(';')) {
      final idx = meal.indexOf(';');
      final left = meal.substring(0, idx).trim();
      final right = meal.substring(idx + 1).trim();
      if (left.isNotEmpty && right.isNotEmpty) {
        soup = left;
        meal = right[0].toUpperCase() + right.substring(1);
      }
    }
    if (meal.isEmpty) {
      meal = t('status_lunch_ordered', lang: effectiveLang);
    }
    items.add({
      'iso': '${day.year.toString().padLeft(4, '0')}-${two(day.month)}-${two(day.day)}',
      'day': '${shortNames[day.weekday - 1]} ${day.day}. ${day.month}.',
      'meal': meal,
      'soup': soup,
      'over': _lunchOverMinuteForDay(day, ttDays, slots, stableBaseline),
    });
  }

  final noData = canonFood.isEmpty && (webOrders == null || webOrders.isEmpty);
  return {
    ...base,
    'empty': t(
      noData ? 'widget_no_data' : 'widget_lunches_empty',
      lang: effectiveLang,
    ),
    'items': items,
  };
}

// -- hand-over to the phone --------------------------------------------------

/// Phone-side handlers for the widget data and the alarm queue.
///
/// Implemented by the app's platform channel in phase 8; null elsewhere.
abstract interface class WakeupPhoneBridge {
  bool updateTimetableWidget(String widgetJson);
  bool setWakeupAlarms(String queueJson, String channel, String dismiss);
}

/// Phone-side handler for the ordered-lunches home-screen widget.
abstract interface class LunchesWidgetPhoneBridge {
  bool updateLunchesWidget(String widgetJson);
}

/// The bridge the app registered at startup (null off the phone).
WakeupPhoneBridge? wakeupPhoneBridge;

/// The lunches-widget bridge registered at startup (null off the phone).
LunchesWidgetPhoneBridge? lunchesWidgetPhoneBridge;

/// Hands the ordered-lunches widget data to the phone; a no-op elsewhere.
void syncLunchesWidget(
  Map<String, Object?>? food,
  Map<String, Object?>? webOrders, {
  Map<String, Object?>? soups,
  Map<String, Object?>? timetable,
  Map<String, Object?>? config,
  Map<(int, int), Object?>? stableBaseline,
  DateTime? now,
}) {
  final bridge = lunchesWidgetPhoneBridge;
  if (bridge == null) return;
  now = now ?? clock.now();
  final lang = getLanguage() == 'en' ? 'en' : 'cs';
  String isoDay(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
  try {
    final widget = jsonEncode(
      buildLunchesWidgetPayload(
        food,
        webOrders,
        soups: soups,
        timetable: timetable,
        config: config,
        stableBaseline: stableBaseline,
        now: now,
        lang: lang,
      ),
    );
    final key = '${isoDay(DateTime(now.year, now.month, now.day))}$widget';
    if (_sent['lunches_widget'] != key && bridge.updateLunchesWidget(widget)) {
      _sent['lunches_widget'] = key;
    }
  } catch (e) {
    // The widget is best effort.
    // ignore: avoid_print
    print('Warning: lunches widget sync failed (${e.runtimeType}: $e)');
  }
}

/// What the phone was last given (only changes are sent again).
final Map<String, String> _sent = {};

/// Test hook: forget what the phone was last given.
void resetWakeupSyncState() => _sent.clear();

/// Hands the widget data and the alarm queue to the phone; a no-op
/// elsewhere.
///
/// Runs on every config save, cache reload and background run, so only
/// changes are sent; the widget data also goes once more on a new day,
/// which redraws a widget whose own midnight refresh never came.
void syncAndroid(
  Map<String, Object?>? timetable, {
  Map<String, Object?>? config,
  Map<(int, int), Object?>? stableBaseline,
  Iterable<SchoolEvent>? schoolEvents,
  bool stableComplete = false,
  DateTime? now,
}) {
  final bridge = wakeupPhoneBridge;
  if (bridge == null) return;
  now = now ?? clock.now();
  final lang = getLanguage() == 'en' ? 'en' : 'cs';
  String isoDay(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
  try {
    final widget = jsonEncode(
      buildWidgetPayload(
        timetable,
        config: config,
        now: now,
        stableBaseline: stableBaseline,
        stableComplete: stableComplete,
        lang: lang,
      ),
    );
    final key = '${isoDay(DateTime(now.year, now.month, now.day))}$widget';
    if (_sent['widget'] != key && bridge.updateTimetableWidget(widget)) {
      _sent['widget'] = key;
    }
  } catch (e) {
    // The widget is best effort.
    // ignore: avoid_print
    print('Warning: widget sync failed (${e.runtimeType}: $e)');
  }
  try {
    final alarms = upcomingWakeupAlarms(
      timetable,
      config: config,
      now: now,
      stableBaseline: stableBaseline,
      schoolEvents: schoolEvents,
    );
    final queue = jsonEncode(alarmQueue(alarms, lang: lang));
    if (_sent['alarms'] != lang + queue &&
        bridge.setWakeupAlarms(
          queue,
          t('wakeup_channel', lang: lang),
          t('wakeup_dismiss', lang: lang),
        )) {
      _sent['alarms'] = lang + queue;
    }
  } catch (e) {
    // ignore: avoid_print
    print('Warning: wake-up alarm sync failed (${e.runtimeType}: $e)');
  }
}

bool _truthy(Object? value) {
  if (value == null || value == false) return false;
  if (value is num) return value != 0;
  if (value is String) return value.isNotEmpty;
  if (value is Iterable) return value.isNotEmpty;
  if (value is Map) return value.isNotEmpty;
  return true;
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
