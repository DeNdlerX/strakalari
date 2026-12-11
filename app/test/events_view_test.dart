// Plán akcí screen: loading, the two filters, days and expanding an event.
// All names and texts are made up.
import 'package:app/features/common/app_tokens.dart';
import 'package:app/features/events/events_controller.dart';
import 'package:app/features/events/events_view.dart';
import 'package:app/l10n/strings.dart';
import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:strakalari_core/strakalari_core.dart' as core;

final DateTime now = DateTime(2026, 12, 9, 10, 30);

core.SchoolEvent ev(
  String name, {
  String id = '',
  required DateTime start,
  DateTime? end,
  core.SchoolEventKind kind = core.SchoolEventKind.event,
  bool allDay = false,
  String fromLesson = '',
  String toLesson = '',
  String description = '',
  String rooms = '',
  String students = '',
}) =>
    core.SchoolEvent(
      id: id,
      kind: kind,
      name: name,
      start: start,
      end: end ?? start,
      allDay: allDay,
      type: kind == core.SchoolEventKind.event ? 'školní akce' : '',
      fromLesson: fromLesson,
      toLesson: toLesson,
      description: description,
      rooms: rooms,
      students: students,
    );

class FakeSource implements EventsSource {
  List<core.SchoolEvent> mine = [
    ev('Turnaj',
        start: DateTime(2026, 12, 9, 13, 45),
        end: DateTime(2026, 12, 9, 15, 20),
        description: 'Hraje se v hale.',
        rooms: 'TV - (S01)',
        students: 'Ukázková Eva (8.1), Vzorový Jan (8.1)'),
    ev('Exkurze',
        start: DateTime(2026, 12, 8),
        end: DateTime(2026, 12, 10, 23, 59),
        allDay: true),
    ev('Minulá akce', start: DateTime(2026, 12, 1, 8)),
    ev('vánoční prázdniny',
        start: DateTime(2026, 12, 23),
        end: DateTime(2027, 1, 3),
        kind: core.SchoolEventKind.schoolHoliday,
        allDay: true),
  ];
  List<core.SchoolEvent> all = [
    ev('Ples', start: DateTime(2027, 1, 15, 19), end: DateTime(2027, 1, 16)),
  ];
  bool busy = false;
  bool fail = false;
  final List<(DateTime, DateTime, bool)> calls = [];

  @override
  Future<List<core.SchoolEvent>?> load({
    required DateTime from,
    required DateTime to,
    required bool onlyMine,
  }) async {
    calls.add((from, to, onlyMine));
    if (fail) throw StateError('boom');
    if (busy) return null;
    return onlyMine ? mine : all;
  }
}

void main() {
  setUp(() => Strings.lang = 'cs');

  group('events controller', () {
    test('loadsToTheSchoolYearsEndAndDropsPastEvents', () async {
      final src = FakeSource();
      final c = EventsController(src);
      await withClock(Clock.fixed(now), c.ensureLoaded);
      expect(src.calls.single,
          (DateTime(2026, 12, 9), DateTime(2027, 9, 1), true));
      expect(c.events!.map((e) => e.name),
          ['Turnaj', 'Exkurze', 'vánoční prázdniny']);
      await withClock(Clock.fixed(now), c.ensureLoaded);
      expect(src.calls, hasLength(1)); // Kept, not reloaded.
      expect(schoolYearEnd(DateTime(2027, 6, 30)), DateTime(2027, 9, 1));
    });

    test('theCachedListShowsUntilItLoads', () async {
      final src = FakeSource();
      final c = EventsController(src, cachedMine: [
        ev('Uložená', start: DateTime(2026, 12, 10)),
        ev('Dřívější', start: DateTime(2026, 12, 1)),
      ]);
      await withClock(Clock.fixed(now), () async {
        expect(c.events!.single.name, 'Uložená');
        await c.ensureLoaded();
      });
      expect(c.events!.first.name, 'Turnaj');
    });

    test('eachFilterLoadsOnceAndKeepsItsList', () async {
      final src = FakeSource();
      final c = EventsController(src);
      await withClock(Clock.fixed(now), () async {
        await c.ensureLoaded();
        await c.setOnlyMine(false);
        expect(c.events!.single.name, 'Ples');
        await c.setOnlyMine(true);
      });
      expect(src.calls.map((call) => call.$3), [true, false]);
      expect(c.events, hasLength(3));
    });

    test('busyAndFailedLoadsSayWhy', () async {
      final src = FakeSource()..busy = true;
      final c = EventsController(src);
      await withClock(Clock.fixed(now), c.load);
      expect(c.error, Strings.get('session_busy'));
      expect(c.events, isNull);
      src
        ..busy = false
        ..fail = true;
      await withClock(Clock.fixed(now), c.load);
      expect(c.error, Strings.get('events_load_failed'));
      src.fail = false;
      await withClock(Clock.fixed(now), c.load);
      expect(c.error, '');
      expect(c.events, isNotEmpty);
    });

    test('runningEventsShowUnderToday', () {
      final days = eventDays(FakeSource().mine, now);
      expect([for (final (day, _) in days) day],
          [DateTime(2026, 12, 9), DateTime(2026, 12, 23)]);
      expect([
        for (final (_, list) in days) [for (final e in list) e.name]
      ], [
        ['Turnaj', 'Exkurze'],
        ['vánoční prázdniny'],
      ]);
    });
  });

  group('event times', () {
    test('clockLessonsDaysAndAllDay', () {
      expect(
          eventWhen(ev('A',
              start: DateTime(2026, 12, 9, 13, 45),
              end: DateTime(2026, 12, 9, 15, 20))),
          '13:45–15:20');
      expect(eventWhen(ev('B', start: DateTime(2026, 12, 9, 8))), '8:00');
      expect(
          eventWhen(ev('C',
              start: DateTime(2026, 12, 9, 8),
              end: DateTime(2026, 12, 9, 9, 40),
              fromLesson: '1',
              toLesson: '2')),
          '1.–2. hodina · 8:00–9:40');
      expect(
          eventWhen(ev('D',
              start: DateTime(2026, 12, 9),
              end: DateTime(2026, 12, 9, 23, 59),
              allDay: true)),
          'Celý den');
      expect(
          eventWhen(ev('E',
              start: DateTime(2026, 12, 23),
              end: DateTime(2027, 1, 3),
              kind: core.SchoolEventKind.schoolHoliday)),
          '23. 12. – 3. 1.');
    });
  });

  group('events view', () {
    testWidgets('showsDaysAndExpandsAnEvent', (t) async {
      final src = FakeSource();
      final c = EventsController(src);
      // The whole test runs on the fixed clock: every rebuild reads today.
      await withClock(Clock.fixed(now), () async {
        await c.ensureLoaded();
        await t.pumpWidget(MaterialApp(
            home: Scaffold(
                body: EventsView(controller: c, tokens: AppTokens.dark()))));
        expect(find.text('Dnes · St 9. 12.'), findsOneWidget);
        expect(find.text('St 23. 12.'), findsOneWidget);
        expect(find.text('Prázdniny'), findsOneWidget);
        expect(find.text('8. 12. – 10. 12.'), findsOneWidget);
        expect(find.textContaining('Hraje se'), findsNothing);

        await t.tap(find.text('Turnaj'));
        await t.pump();
        expect(find.textContaining('Hraje se v hale.'), findsOneWidget);
        expect(find.textContaining('Místnost: TV - (S01)'), findsOneWidget);
        expect(
            find.textContaining('Žáci: Ukázková Eva (8.1), Vzorový Jan (8.1)'),
            findsOneWidget);

        await t.tap(find.text('Turnaj'));
        await t.pump();
        expect(find.textContaining('Hraje se'), findsNothing);
      });
    });

    testWidgets('sameNamedEventsAreSeparateRows', (t) async {
      final src = FakeSource()
        ..mine = [
          for (final id in ['447', '448'])
            ev('Turnaj',
                id: id,
                start: DateTime(2026, 12, 9, 13, 45),
                description: 'Skupina $id'),
        ];
      final c = EventsController(src);
      await withClock(Clock.fixed(now), () async {
        await c.ensureLoaded();
        await t.pumpWidget(MaterialApp(
            home: Scaffold(
                body: EventsView(controller: c, tokens: AppTokens.dark()))));
        expect(t.takeException(), isNull);
        expect(find.text('Turnaj'), findsNWidgets(2));
        await t.tap(find.text('Turnaj').last);
        await t.pump();
        expect(find.textContaining('Skupina 448'), findsOneWidget);
        expect(find.textContaining('Skupina 447'), findsNothing);
      });
    });

    testWidgets('failureOffersRetry', (t) async {
      final src = FakeSource()..fail = true;
      final c = EventsController(src);
      await withClock(Clock.fixed(now), () async {
        await c.ensureLoaded();
        await t.pumpWidget(MaterialApp(
            home: Scaffold(
                body: EventsView(controller: c, tokens: AppTokens.dark()))));
        expect(find.text(Strings.get('events_load_failed')), findsOneWidget);
        src.fail = false;
        await t.tap(find.text(Strings.get('komens_retry')));
        await t.pump();
      });
      expect(c.events, isNotEmpty);
      expect(find.text('Turnaj'), findsOneWidget);
    });
  });
}
