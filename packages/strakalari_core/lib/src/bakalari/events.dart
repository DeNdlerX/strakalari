// Plán akcí (the school's events calendar) over plain HTTP.
//
// The page `/core/Events/Agenda/Index` loads its list from one JSON
// request; this reads the same list. Events name their participating
// students and teachers: the students are shown with the event (never
// cached), the teachers never read.
import 'dart:convert';

import 'client.dart';
import 'komens.dart' show komensPlainText;

/// The list request of Plán akcí.
const String schoolEventsPath = '/core/Events/Api/Agenda/Load';

/// What an entry of Plán akcí is (its `Type`).
enum SchoolEventKind {
  note(1),
  event(2),
  nationalHoliday(3),
  schoolHoliday(4);

  final int code;
  const SchoolEventKind(this.code);

  static SchoolEventKind? fromCode(Object? code) {
    for (final kind in values) {
      if (kind.code == code) return kind;
    }
    return null;
  }

  bool get isHoliday => this == nationalHoliday || this == schoolHoliday;
}

/// One entry of Plán akcí.
class SchoolEvent {
  /// Its `Id` ("0" for holidays); two events may share a name and time.
  final String id;
  final SchoolEventKind kind;
  final String name;

  /// Start and end, the school's local time.
  final DateTime start;
  final DateTime end;
  final bool allDay;

  /// The event type without its abbreviation ("školní akce"), "" for
  /// holidays.
  final String type;

  /// Lessons it takes ("1", "2") when given by lessons, else "".
  final String fromLesson;
  final String toLesson;
  final String rooms;
  final String classes;

  /// The student goes with their whole class rather than as one of the
  /// students named. Lessons a whole-class event takes are not taught; a
  /// student named misses taught lessons, which the school books as
  /// "nezapočtená absence".
  final bool wholeClass;

  /// The description as plain text (see [komensPlainText]).
  final String description;

  /// The students named besides the classes, as the school lists them
  /// ("Surname Name (class), …"); never cached.
  final String students;

  const SchoolEvent({
    this.id = '',
    required this.kind,
    required this.name,
    required this.start,
    required this.end,
    this.allDay = false,
    this.type = '',
    this.fromLesson = '',
    this.toLesson = '',
    this.rooms = '',
    this.classes = '',
    this.wholeClass = false,
    this.description = '',
    this.students = '',
  });

  /// The first day it covers.
  DateTime get firstDay => DateTime(start.year, start.month, start.day);

  /// The last day it covers. Holidays end on their last day at 00:00; an
  /// event ending at midnight ends the day before.
  DateTime get lastDay {
    var day = DateTime(end.year, end.month, end.day);
    final midnight = end.hour == 0 && end.minute == 0;
    if (midnight && !kind.isHoliday && day.isAfter(firstDay)) {
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return day.isBefore(firstDay) ? firstDay : day;
  }

  /// Given by lessons rather than by clock times.
  bool get byLessons => fromLesson.isNotEmpty || toLesson.isNotEmpty;

  /// Whether it takes [day] whole: a holiday, an all-day event or a day
  /// inside a longer one.
  bool takesDay(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    if (d.isBefore(firstDay) || d.isAfter(lastDay)) return false;
    return kind.isHoliday || allDay || (d != firstDay && d != lastDay);
  }

  /// Whether it takes lesson [period] on [day], the lesson running
  /// [start]–[end] (minutes after midnight). An event given by lessons
  /// needs the period, one given by time the clock; without them only a
  /// whole day counts.
  bool takesLesson(DateTime day, {int? period, int? start, int? end}) {
    if (takesDay(day)) return true;
    final d = DateTime(day.year, day.month, day.day);
    if (d.isBefore(firstDay) || d.isAfter(lastDay)) return false;
    if (byLessons) {
      if (period == null) return false;
      final from = int.tryParse(fromLesson);
      final to = int.tryParse(toLesson);
      if (d == firstDay && from != null && period < from) return false;
      if (d == lastDay && to != null && period > to) return false;
      return true;
    }
    if (start == null || end == null) return false;
    final from = d == firstDay ? this.start.hour * 60 + this.start.minute : 0;
    final to = d == DateTime(this.end.year, this.end.month, this.end.day)
        ? this.end.hour * 60 + this.end.minute
        : 24 * 60;
    // A deadline (14:00–14:00) takes no lesson.
    return from < to && start < to && end > from;
  }

  /// The form kept in the data cache (no description, no students).
  Map<String, Object?> toCache() => {
        'id': id,
        'kind': kind.code,
        'name': name,
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'all_day': allDay,
        'type': type,
        'from_lesson': fromLesson,
        'to_lesson': toLesson,
        'rooms': rooms,
        'classes': classes,
        'whole_class': wholeClass,
      };

  /// An event from [toCache]'s form; null when broken.
  static SchoolEvent? fromCache(Object? raw) {
    if (raw is! Map) return null;
    final kind = SchoolEventKind.fromCode(raw['kind']);
    final start = DateTime.tryParse('${raw['start'] ?? ''}');
    final end = DateTime.tryParse('${raw['end'] ?? ''}');
    if (kind == null || start == null || end == null) return null;
    return SchoolEvent(
      id: _str(raw['id']),
      kind: kind,
      name: _str(raw['name']),
      start: start,
      end: end,
      allDay: raw['all_day'] == true,
      type: _str(raw['type']),
      fromLesson: _str(raw['from_lesson']),
      toLesson: _str(raw['to_lesson']),
      rooms: _str(raw['rooms']),
      classes: _str(raw['classes']),
      wholeClass: raw['whole_class'] == true,
    );
  }
}

/// The student's event that takes lesson [period] ([start]–[end]
/// minutes) on [day] without their class: the school books the missed
/// lesson as "nezapočtená absence". Null when none does.
SchoolEvent? notCountedEvent(
  Iterable<SchoolEvent> events,
  DateTime day, {
  int? period,
  int? start,
  int? end,
}) {
  for (final e in events) {
    if (e.kind.isHoliday || e.wholeClass) continue;
    if (e.takesLesson(day, period: period, start: start, end: end)) return e;
  }
  return null;
}

/// The cached events (the data cache's `school_events`).
List<SchoolEvent> schoolEventsFromCache(Object? raw) =>
    raw is List ? [for (final item in raw) ?SchoolEvent.fromCache(item)] : [];

/// The school year [today] falls in: 1 September to the next 1 September
/// (exclusive).
(DateTime, DateTime) schoolYearOf(DateTime today) {
  final year = today.month >= 9 ? today.year : today.year - 1;
  return (DateTime(year, 9, 1), DateTime(year + 1, 9, 1));
}

/// The local date and time an ISO value names, any offset ignored (events
/// come without one, holidays with the school's own).
DateTime? _localTime(Object? raw) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?')
      .firstMatch('${raw ?? ''}');
  if (m == null) return null;
  return DateTime(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
    int.parse(m.group(4) ?? '0'),
    int.parse(m.group(5) ?? '0'),
  );
}

String _str(Object? raw) => raw == null ? '' : '$raw'.trim();

/// One item of the list as a [SchoolEvent]; null when it is not one (or a
/// teacher's note). [ownClasses] are the student's class names (see
/// [SchoolEvent.wholeClass]); without them any listed class counts.
SchoolEvent? schoolEvent(Object? data, {Set<String> ownClasses = const {}}) {
  if (data is! Map) return null;
  final kind = SchoolEventKind.fromCode(data['Type']);
  final start = _localTime(data['DateFrom']);
  final name = _str(data['Name']);
  if (kind == null || kind == SchoolEventKind.note || start == null ||
      name.isEmpty) {
    return null;
  }
  final end = _localTime(data['DateTo']) ?? start;
  final detail = data['Detail'] is Map ? data['Detail'] as Map : const <Object?, Object?>{};
  final time = detail['TimeInDay'] is Map ? detail['TimeInDay'] as Map : const <Object?, Object?>{};
  final byLessons = time['TimesType'] == 2;
  // "škol - školní akce" → "školní akce".
  final type = _str(detail['EventTypeAbbreviationAndName']);
  final dash = type.indexOf(' - ');
  return SchoolEvent(
    id: _str(data['Id']),
    kind: kind,
    name: name,
    start: start,
    end: end.isBefore(start) ? start : end,
    allDay: data['IsAllDay'] == true,
    type: dash >= 0 ? type.substring(dash + 3).trim() : type,
    fromLesson: byLessons ? _str(time['FromLessons']) : '',
    toLesson: byLessons ? _str(time['ToLessons']) : '',
    rooms: _str(detail['Rooms']),
    classes: _str(detail['Classes']),
    wholeClass: _wholeClass(detail, ownClasses),
    description: komensPlainText(detail['Description']),
    students: _str(detail['Students']),
  );
}

/// Whether an event's detail lists the student's class (any class while
/// [ownClasses] is unknown).
bool _wholeClass(Map<Object?, Object?> detail, Set<String> ownClasses) {
  final classes = _classSet(detail['Classes']);
  if (classes.isEmpty) return false;
  return ownClasses.isEmpty || classes.any(ownClasses.contains);
}

Set<String> _classSet(Object? raw) => {
      for (final name in _str(raw).split(','))
        if (name.trim().isNotEmpty) name.trim(),
    };

/// The student's class as their own events show it: the classes shared by
/// every one of them that lists classes and names no student (the student
/// can only be there with their class). Empty when unknown.
Set<String> _ownClasses(List<Object?> items) {
  Set<String>? common;
  for (final item in items) {
    if (item is! Map || item['Type'] != SchoolEventKind.event.code) continue;
    final detail = item['Detail'];
    if (detail is! Map) continue;
    final classes = _classSet(detail['Classes']);
    final named = detail['StudentCount'];
    if (classes.isEmpty || (named is num && named > 0)) continue;
    common = common == null ? classes : common.intersection(classes);
  }
  return common ?? {};
}

/// The entries of a list reply in date order; [mine] for the student's
/// own list ("Moje akce"), which tells their class.
List<SchoolEvent> schoolEvents(Object? data, {bool mine = false}) {
  if (data is! List) {
    throw StateError('Plán akcí did not load (format changed?)');
  }
  final own = mine ? _ownClasses(data) : const <String>{};
  final events = [
    for (final item in data) ?schoolEvent(item, ownClasses: own)
  ];
  // A stable sort keeps the server's order within a start time.
  final order = {for (var i = 0; i < events.length; i++) events[i]: i};
  events.sort((a, b) {
    final byStart = a.start.compareTo(b.start);
    return byStart != 0 ? byStart : order[a]!.compareTo(order[b]!);
  });
  return events;
}

/// Mixin of [BakalariClientBase]; uses its session state.
mixin EventsMixin on BakalariClientBase {
  /// Plán akcí from [from] up to (not including) [to], local days: the
  /// student's own events and the holidays, or with [onlyMine] false every
  /// event of the school.
  Future<List<SchoolEvent>> fetchSchoolEvents({
    required DateTime from,
    required DateTime to,
    bool onlyMine = true,
  }) async {
    raiseIfCancelledNow();
    // The page sends local midnights in UTC, the end a minute short.
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day)
        .subtract(const Duration(minutes: 1));
    final data = await bakalariSession().json(
      'GET',
      schoolEventsPath,
      queryParams: {
        'filterParameters': jsonEncode({
          'CurrentView': 'agenda',
          'DateFrom': start.toUtc().toIso8601String(),
          'DateTo': end.toUtc().toIso8601String(),
          'ClassIds': <int>[],
          'TeacherIds': <int>[],
          'RoomIds': <int>[],
          'EventTypeIds': <int>[],
          'ShowOnlyMyEvents': onlyMine,
        }),
      },
    );
    return schoolEvents(data, mine: onlyMine);
  }
}
