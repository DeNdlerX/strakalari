// Plán akcí: the list request and its entries. Shapes follow the real
// web's replies; all names and texts are made up.
import 'dart:convert';

import 'package:test/test.dart';

import 'package:strakalari_core/src/bakalari/client.dart';
import 'package:strakalari_core/src/automation/automation.dart'
    show notCountedLessonKeys;
import 'package:strakalari_core/src/bakalari/events.dart';

import 'fake_bakalari.dart';

Map<String, Object?> event(
  String name, {
  int type = 2,
  String from = '2026-12-09T13:45:00',
  String to = '2026-12-09T15:20:00',
  bool allDay = false,
  int timesType = 1,
  String? fromLessons,
  String? toLessons,
  String rooms = '',
  String classes = '',
  int students = 1,
  String? description,
}) =>
    {
      'Id': 1001,
      'Type': type,
      'Name': name,
      'DateFrom': from,
      'DateTo': to,
      'IsAllDay': allDay,
      'Color': '#00A8C1',
      'Order': 0,
      'CreatedBy': 'Učitel Ukázkový',
      'Detail': type == 2
          ? {
              'EventTypeAbbreviationAndName': 'škol - školní akce',
              'Rooms': rooms,
              'Classes': classes,
              'Description': description,
              'Students': 'Žák Ukázkový (8.1)',
              'StudentCount': students,
              'Teachers': <Object?>[],
              'TimeInDay': {
                'TimesType': timesType,
                'FromLessons': fromLessons,
                'ToLessons': toLessons,
              },
            }
          : {'EventTypeAbbreviationAndName': null, 'TimeInDay': null},
    };

Map<String, Object?> holiday(String name, String from, String to,
        {int type = 4}) =>
    {
      'Id': 0,
      'Type': type,
      'Name': name,
      'DateFrom': from,
      'DateTo': to,
      'IsAllDay': true,
    };

void main() {
  group('schoolEvent', () {
    test('readsAnEvent', () {
      final e = schoolEvent(event(
        'Volejbalový turnaj',
        rooms: 'TV - (S01)',
        classes: '8.1, 7.1',
        description: '<h2>Místo: hala</h2><p>Hraje se venku.</p>',
      ))!;
      expect(e.id, '1001');
      expect(e.kind, SchoolEventKind.event);
      expect(e.name, 'Volejbalový turnaj');
      expect(e.start, DateTime(2026, 12, 9, 13, 45));
      expect(e.end, DateTime(2026, 12, 9, 15, 20));
      expect(e.allDay, isFalse);
      expect(e.type, 'školní akce');
      expect(e.rooms, 'TV - (S01)');
      expect(e.classes, '8.1, 7.1');
      expect(e.students, 'Žák Ukázkový (8.1)');
      expect(e.description,'Místo: hala\nHraje se venku.');
      expect(e.fromLesson, '');
      expect(e.firstDay, DateTime(2026, 12, 9));
      expect(e.lastDay, DateTime(2026, 12, 9));
    });

    test('lessonTimesAndMultiDayEvents', () {
      final lessons = schoolEvent(event('Přednáška',
          from: '2026-09-17T08:00:00',
          to: '2026-09-17T09:40:00',
          timesType: 2,
          fromLessons: '1',
          toLessons: '2'))!;
      expect((lessons.fromLesson, lessons.toLesson), ('1', '2'));

      final trip = schoolEvent(event('Exkurze',
          from: '2026-11-30T00:00:00',
          to: '2026-12-01T23:59:00',
          allDay: true,
          timesType: 3))!;
      expect(trip.allDay, isTrue);
      expect(trip.firstDay, DateTime(2026, 11, 30));
      expect(trip.lastDay, DateTime(2026, 12, 1));

      final toMidnight = schoolEvent(event('Ples',
          from: '2027-01-15T19:00:00', to: '2027-01-16T00:00:00'))!;
      expect(toMidnight.lastDay, DateTime(2027, 1, 15));
    });

    test('holidaysEndOnTheirLastDay', () {
      final winter = schoolEvent(holiday('vánoční prázdniny',
          '2026-12-23T00:00:00+01:00', '2027-01-03T00:00:00+01:00'))!;
      expect(winter.kind, SchoolEventKind.schoolHoliday);
      expect(winter.kind.isHoliday, isTrue);
      expect(winter.firstDay, DateTime(2026, 12, 23));
      expect(winter.lastDay, DateTime(2027, 1, 3));
      expect(winter.type, '');

      final day = schoolEvent(holiday('Štědrý den',
          '2026-12-24T00:00:00+01:00', '2026-12-24T00:00:00+01:00',
          type: 3))!;
      expect(day.kind, SchoolEventKind.nationalHoliday);
      expect(day.lastDay, DateTime(2026, 12, 24));
    });

    test('skipsNotesAndBrokenItems', () {
      expect(schoolEvent(event('Poznámka', type: 1)), isNull);
      expect(schoolEvent(event('Neznámé', type: 9)), isNull);
      expect(schoolEvent({'Type': 2, 'Name': 'Bez data'}), isNull);
      expect(schoolEvent({'Type': 2, 'DateFrom': '2026-12-09T00:00:00'}),
          isNull);
      expect(schoolEvent('nope'), isNull);
    });

    test('listIsSortedByStartAndRejectsNonLists', () {
      final events = schoolEvents([
        holiday('Nový rok', '2027-01-01T00:00:00+01:00',
            '2027-01-01T00:00:00+01:00', type: 3),
        event('Odpoledne', from: '2026-12-09T13:45:00'),
        event('Dopoledne',
            from: '2026-12-09T08:00:00', to: '2026-12-09T09:00:00'),
        event('Poznámka', type: 1),
      ]);
      expect(events.map((e) => e.name),
          ['Dopoledne', 'Odpoledne', 'Nový rok']);
      expect(() => schoolEvents({'success': false}), throwsStateError);
    });
  });

  group('wholeClass', () {
    test('classesMeanAWholeClassNamedStudentsAFew', () {
      expect(schoolEvent(event('Exkurze', classes: '5.1, 1.A'))!.wholeClass,
          isTrue);
      expect(schoolEvent(event('Turnaj'))!.wholeClass, isFalse);
    });

    test('ownListTellsTheStudentsClass', () {
      // Events naming no student show the class: 8.1 is in all of them.
      final items = [
        event('Beseda', classes: '8.1, 4.A', students: 0),
        event('Exkurze', classes: '8.1', students: 0),
        event('Divadlo', classes: '4.A', students: 34),
        event('Seminář', classes: '8.1, 4.A', students: 42),
        event('Turnaj', students: 9),
      ];
      expect([for (final e in schoolEvents(items, mine: true)) e.wholeClass],
          [true, true, false, true, false]);
      // The whole school's list tells nothing: any listed class counts.
      expect([for (final e in schoolEvents(items)) e.wholeClass],
          [true, true, true, true, false]);
    });
  });

  group('coverage', () {
    SchoolEvent ev({
      required DateTime start,
      required DateTime end,
      bool allDay = false,
      String from = '',
      String to = '',
      SchoolEventKind kind = SchoolEventKind.event,
    }) =>
        SchoolEvent(
          kind: kind,
          name: 'Akce',
          start: start,
          end: end,
          allDay: allDay,
          fromLesson: from,
          toLesson: to,
        );
    final wed = DateTime(2026, 12, 9);

    test('allDayEventsAndHolidaysTakeTheirDays', () {
      final trip = ev(start: wed, end: wed, allDay: true);
      expect(trip.takesDay(wed), isTrue);
      expect(trip.takesDay(DateTime(2026, 12, 10)), isFalse);
      expect(trip.takesLesson(wed, period: 5), isTrue);
      final holidays = ev(
        kind: SchoolEventKind.schoolHoliday,
        start: DateTime(2026, 12, 23),
        end: DateTime(2027, 1, 3),
      );
      expect(holidays.takesDay(DateTime(2027, 1, 3)), isTrue);
    });

    test('longerEventsTakeTheDaysBetween', () {
      final course = ev(
        start: DateTime(2026, 12, 9, 13, 0),
        end: DateTime(2026, 12, 11, 10, 0),
      );
      expect(course.takesDay(wed), isFalse);
      expect(course.takesDay(DateTime(2026, 12, 10)), isTrue);
      expect(course.takesDay(DateTime(2026, 12, 11)), isFalse);
      // 13:00 on: the 8:00 lesson stays, a 13:05 one goes.
      expect(course.takesLesson(wed, start: 480, end: 525), isFalse);
      expect(course.takesLesson(wed, start: 785, end: 830), isTrue);
      // Until 10:00 on the last day.
      expect(course.takesLesson(DateTime(2026, 12, 11), start: 480, end: 525),
          isTrue);
      expect(course.takesLesson(DateTime(2026, 12, 11), start: 600, end: 645),
          isFalse);
    });

    test('eventsByLessonsTakeTheirPeriods', () {
      final talk = ev(start: wed, end: wed, from: '2', to: '3');
      expect([for (var p = 1; p <= 4; p++) talk.takesLesson(wed, period: p)],
          [false, true, true, false]);
      // Without the period it cannot be placed.
      expect(talk.takesLesson(wed, start: 480, end: 525), isFalse);
    });

    test('eventsByTimeNeedTheLessonClock', () {
      final match = ev(
        start: DateTime(2026, 12, 9, 13, 45),
        end: DateTime(2026, 12, 9, 15, 20),
      );
      expect(match.takesLesson(wed, period: 7), isFalse);
      expect(match.takesLesson(wed, period: 7, start: 830, end: 875), isTrue);
      expect(match.takesLesson(wed, period: 6, start: 780, end: 825), isFalse);
      final deadline = ev(
        start: DateTime(2026, 12, 9, 14, 0),
        end: DateTime(2026, 12, 9, 14, 0),
      );
      expect(deadline.takesLesson(wed, start: 825, end: 870), isFalse);
    });
  });

  group('notCountedEvent', () {
    test('onlyEventsWithoutTheClassCount', () {
      final wed = DateTime(2026, 12, 9);
      SchoolEvent ev(String name, {bool wholeClass = false,
              SchoolEventKind kind = SchoolEventKind.event}) =>
          SchoolEvent(
            kind: kind,
            name: name,
            start: wed,
            end: wed,
            fromLesson: '3',
            toLesson: '4',
            wholeClass: wholeClass,
          );
      final events = [
        ev('Prázdniny', kind: SchoolEventKind.schoolHoliday),
        ev('Exkurze', wholeClass: true),
        ev('Turnaj'),
      ];
      expect(notCountedEvent(events, wed, period: 3)?.name, 'Turnaj');
      expect(notCountedEvent(events, wed, period: 2), isNull);
      expect(notCountedEvent(events, DateTime(2026, 12, 10), period: 3),
          isNull);
    });
  });

  group('notCountedLessonKeys', () {
    test('lessonsOfEventsWithoutTheClass', () {
      final wed = DateTime(2026, 12, 9);
      SchoolEvent ev(String name, {bool wholeClass = false}) => SchoolEvent(
            kind: SchoolEventKind.event,
            name: name,
            start: wed,
            end: wed,
            fromLesson: name == 'Turnaj' ? '3' : '1',
            toLesson: name == 'Turnaj' ? '4' : '1',
            wholeClass: wholeClass,
          );
      Map<String, Object?> lesson(int n) =>
          {'subject': 'M', 'time': '$n (8:00 - 8:45)'};
      expect(
        notCountedLessonKeys({
          '9.12.2026': [for (var n = 1; n <= 5; n++) lesson(n)],
        }, [ev('Exkurze', wholeClass: true), ev('Turnaj')]),
        ['2026-12-09|3', '2026-12-09|4'],
      );
    });
  });

  group('cache', () {
    test('roundTripsWithoutTheDescription', () {
      final e = schoolEvent(event(
        'Exkurze',
        from: '2026-12-09T00:00:00',
        to: '2026-12-10T00:00:00',
        allDay: true,
        timesType: 2,
        fromLessons: '1',
        toLessons: '6',
        rooms: 'U1',
        classes: '5.1',
        description: '<p>Sraz u školy.</p>',
      ))!;
      final back = SchoolEvent.fromCache(
          jsonDecode(jsonEncode(e.toCache())))!;
      expect(
          [back.id, back.kind, back.name, back.start, back.end, back.allDay],
          [e.id, e.kind, e.name, e.start, e.end, e.allDay]);
      expect([back.type, back.fromLesson, back.toLesson, back.rooms],
          [e.type, e.fromLesson, e.toLesson, e.rooms]);
      expect([back.classes, back.wholeClass, back.description, back.students],
          ['5.1', isTrue, '', '']);
      expect(back.lastDay, e.lastDay);
    });

    test('brokenItemsAreSkipped', () {
      expect(schoolEventsFromCache(null), isEmpty);
      expect(
          schoolEventsFromCache([
            {'kind': 2, 'name': 'X', 'start': 'nope', 'end': ''},
            {'kind': 9, 'start': '2026-12-09T08:00:00', 'end': '2026-12-09T09:00:00'},
            {'kind': 2, 'name': 'Y', 'start': '2026-12-09T08:00:00', 'end': '2026-12-09T09:00:00'},
          ]).map((e) => e.name),
          ['Y']);
    });

    test('schoolYearRunsFromSeptember', () {
      expect(schoolYearOf(DateTime(2026, 12, 9)),
          (DateTime(2026, 9, 1), DateTime(2027, 9, 1)));
      expect(schoolYearOf(DateTime(2027, 6, 30)),
          (DateTime(2026, 9, 1), DateTime(2027, 9, 1)));
      expect(schoolYearOf(DateTime(2027, 9, 1)),
          (DateTime(2027, 9, 1), DateTime(2028, 9, 1)));
    });
  });

  group('client', () {
    test('asksForTheLocalDaysLikeThePage', () async {
      Map<String, Object?>? filter;
      final server = FakeBakalari({
        'GET /core/Events/Api/Agenda/Load': (FakeRequest req) {
          filter = jsonDecode(req.url.queryParameters['filterParameters']!)
              as Map<String, Object?>;
          return [
            event('Turnaj'),
            holiday('vánoční prázdniny', '2026-12-23T00:00:00+01:00',
                '2027-01-03T00:00:00+01:00'),
          ];
        },
      });
      final bak = BakalariClient(Map.of(fakeConfig), transport: server);
      final events = await bak.fetchSchoolEvents(
          from: DateTime(2026, 12, 9, 10, 30), to: DateTime(2027, 1, 8));
      expect(events.map((e) => e.name), ['Turnaj', 'vánoční prázdniny']);
      expect(filter, {
        'CurrentView': 'agenda',
        'DateFrom': DateTime(2026, 12, 9).toUtc().toIso8601String(),
        'DateTo': DateTime(2027, 1, 7, 23, 59).toUtc().toIso8601String(),
        'ClassIds': <Object?>[],
        'TeacherIds': <Object?>[],
        'RoomIds': <Object?>[],
        'EventTypeIds': <Object?>[],
        'ShowOnlyMyEvents': true,
      });

      await bak.fetchSchoolEvents(
          from: DateTime(2026, 12, 9), to: DateTime(2027, 1, 8),
          onlyMine: false);
      expect(filter!['ShowOnlyMyEvents'], isFalse);
    });
  });
}
