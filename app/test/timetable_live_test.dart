import 'dart:io';

import 'package:app/controllers/app_state.dart';
import 'package:app/features/common/app_tokens.dart';
import 'package:app/features/timetable/timetable_lists.dart';
import 'package:app/features/timetable/timetable_live.dart';
import 'package:app/features/timetable/timetable_tables.dart';
import 'package:app/l10n/strings.dart';
import 'package:app/shell/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:strakalari_core/strakalari_core.dart';

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('strakalari_timetable_live_');
    setEnvironmentOverride({'STRAKALARI_DATA_DIR': tmp.path, 'STRAKALARI_NO_KEYRING': '1'});
  });

  tearDown(() {
    setEnvironmentOverride(null);
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('timetableControllerFor maps AppState and delegates week/view toggles',
      () {
    final s = AppState(
      data: {
        'timetable': {
          '07.09.2026': [
            {'subject': 'Matematika', 'time': '1. 8:00 - 8:45'},
          ],
          '14.09.2026': [
            {'subject': 'Fyzika', 'time': '2. 8:55 - 9:40'},
          ],
        },
      },
    );
    final c = timetableControllerFor(s);
    expect(c.weeks(), hasLength(2));

    c.setShowStable(true);
    expect(s.showStableTimetable, isTrue);

    c.goTimetableWeek('2026-09-14');
    expect(s.showStableTimetable, isFalse);
    expect(s.timetableMondayIso, '2026-09-14');

    c.setTimetableView('list');
    expect(s.timetableView, 'list');
    expect(s.get('timetable_view'), 'list');
  });

  testWidgets('LiveTimetableView renders lessons from appStateProvider',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = AppState(
      configData: {
        'tutorials_done': ['intro'],
      },
      data: {
        'timetable': {
          '07.09.2026': [
            {'subject': 'Chemie', 'time': '1. 8:00 - 8:45'},
          ],
        },
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStateProvider.overrideWith(() => FixedAppStateController(s)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LiveTimetableView(
              tokens: AppTokens.dark(),
              now: DateTime(2026, 9, 7, 10, 0),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Chemie'), findsWidgets);
    expect(s.tutorial?.$1, 'timetable');
  });

  // The default phone table fits a short week on the screen; with more
  // periods it scrolls sideways instead of squashing the cells.
  testWidgets('phone compact table fits short days and scrolls long ones',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1.0;
    // The test engine's block font (Ahem) is far wider than the real one;
    // only its overflow message is ignored.
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
    Future<void> pumpWith(int periods) async {
      tester.view.physicalSize = const Size(390, 844);
      final s = AppState(
        configData: {
          'tutorials_done': ['intro', 'timetable'],
        },
        data: {
          'timetable': {
            '12.10.2026': [
              for (var p = 1; p <= periods; p++)
                {'subject': 'Predmet$p', 'time': '$p (8:00 - 8:45)'},
            ],
          },
        },
      );
      await tester.pumpWidget(
        ProviderScope(
          // A new scope per pump, or the first override sticks.
          key: ValueKey(periods),
          overrides: [
            appStateProvider.overrideWith(() => FixedAppStateController(s)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: LiveTimetableView(
                  tokens: AppTokens.dark(),
                  narrow: true,
                  now: DateTime(2026, 10, 12, 10, 0),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    final sideways = find.descendant(
        of: find.byType(CompactTable),
        matching: find.byWidgetPredicate((w) =>
            w is SingleChildScrollView && w.scrollDirection == Axis.horizontal));

    await pumpWith(5);
    expect(find.byType(CompactTable), findsOneWidget);
    expect(sideways, findsNothing);
    final cellW = tester.getSize(find.ancestor(
            of: find.text('5'), matching: find.byType(SizedBox)).first).width;
    expect(cellW, greaterThanOrEqualTo(CompactTable.minCellW));
    expect(tester.getRect(find.text('5')).right, lessThanOrEqualTo(390));

    await pumpWith(9);
    expect(sideways, findsOneWidget);
  });

  testWidgets('phone detailed table scrolls sideways to the running lesson',
      (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
    final s = AppState(
      configData: {
        'tutorials_done': ['intro', 'timetable'],
        'timetable_table_style': 'detailed',
      },
      data: {
        'timetable': {
          '12.10.2026': [
            for (var p = 1; p <= 8; p++)
              {
                'subject': 'Predmet$p',
                'time': '$p (${7 + p}:00 - ${7 + p}:45)',
              },
          ],
        },
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStateProvider.overrideWith(() => FixedAppStateController(s)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LiveTimetableView(
              tokens: AppTokens.dark(),
              narrow: true,
              now: DateTime(2026, 10, 12, 13, 10),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(DetailedTable), findsOneWidget);
    final scrollable = tester.state<ScrollableState>(find
        .descendant(
            of: find.byType(DetailedTable),
            matching: find.byType(Scrollable))
        .first);
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    // 13:10 is in period 6: the table opens scrolled past the morning.
    expect(scrollable.position.pixels, greaterThan(0));
    expect(find.text('Predmet6'), findsOneWidget);
    expectRingInside(tester, find.byType(DetailedTable));
  });

  testWidgets('phone compact table scrolls sideways to the running lesson',
      (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
    final s = AppState(
      configData: {
        'tutorials_done': ['intro', 'timetable'],
      },
      data: {
        'timetable': {
          '12.10.2026': [
            for (var p = 1; p <= 8; p++)
              {
                'subject': 'Predmet$p',
                'time': '$p (${7 + p}:00 - ${7 + p}:45)',
              },
          ],
        },
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStateProvider.overrideWith(() => FixedAppStateController(s)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LiveTimetableView(
              tokens: AppTokens.dark(),
              narrow: true,
              now: DateTime(2026, 10, 12, 13, 10),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(CompactTable), findsOneWidget);
    final scrollable = tester.state<ScrollableState>(find
        .descendant(
            of: find.byType(CompactTable),
            matching: find.byType(Scrollable))
        .first);
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    // 13:10 is in period 6: the table opens scrolled past the morning.
    expect(scrollable.position.pixels, greaterThan(0));
    expectRingInside(tester, find.byType(CompactTable));
  });

  testWidgets('the detailed table is the same on a wide screen',
      (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1280, 900);
    final s = AppState(
      configData: {
        'tutorials_done': ['intro', 'timetable'],
        'timetable_table_style': 'detailed',
      },
      data: {
        'timetable': {
          '12.10.2026': [
            for (var p = 1; p <= 6; p++)
              {'subject': 'Predmet$p', 'time': '$p (8:00 - 8:45)'},
          ],
        },
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStateProvider.overrideWith(() => FixedAppStateController(s)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LiveTimetableView(
              tokens: AppTokens.dark(),
              now: DateTime(2026, 10, 12, 7, 0),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(DetailedTable), findsOneWidget);
    // Six periods fit 1280 px: nothing to scroll.
    final scrollable = tester.state<ScrollableState>(find
        .descendant(
            of: find.byType(DetailedTable), matching: find.byType(Scrollable))
        .first);
    expect(scrollable.position.maxScrollExtent, 0);
  });

  // Checkpoint B BR3-M2: `timetable.py` GAP = 4 between the cells of a row,
  // the header row, the rows themselves and the phone's day column.
  for (final narrow in [false, true]) {
    testWidgets('grid cells have a 4 px gap (narrow: $narrow)', (tester) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = Size(narrow ? 390 : 1600, 844);
      final previous = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exceptionAsString().contains('overflowed')) return;
        previous?.call(details);
      };
      addTearDown(() => FlutterError.onError = previous);
      final s = AppState(
        configData: {
          'tutorials_done': ['intro'],
        },
        data: {
          'timetable': {
            '12.10.2026': [
              for (var p = 1; p <= 4; p++)
                {'subject': 'Predmet$p', 'time': '$p (8:00 - 8:45)'},
            ],
          },
        },
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(() => FixedAppStateController(s)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: LiveTimetableView(
                tokens: AppTokens.dark(),
                narrow: narrow,
                now: DateTime(2026, 10, 12, 10, 0),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final gapped = tester
          .widgetList<Row>(find.byType(Row))
          .where((r) => r.spacing == 4)
          .toList();
      // Header row and the lesson row: one slot per period, on every
      // screen size (the day column sits beside them).
      expect(find.byType(CompactTable), findsOneWidget);
      expect(gapped.where((r) => r.children.length == 4).length,
          greaterThanOrEqualTo(2));
    });
  }

  group('phone timetable', () {
    AppState weekState(DateTime monday, {String view = 'table'}) {
      String d(int offset) {
        final dt = addDays(monday, offset);
        return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year}';
      }

      final nextMon = addDays(monday, 7);
      return AppState(
        configData: {
          'tutorials_done': ['intro', 'timetable'],
          'timetable_view': view,
        },
        data: {
          'timetable': {
            for (var i = 0; i < 5; i++)
              d(i): [
                {
                  'subject': 'Matematika',
                  'teacher': 'Mgr. Jana Nováková',
                  'room': 'II',
                  'time': '1 (8:00 - 8:45)',
                },
                {
                  'subject': 'Fyzika',
                  'teacher': 'Ing. Martin Procházka',
                  'room': 'IV',
                  'time': '3 (10:00 - 10:45)',
                },
              ],
            '${nextMon.day.toString().padLeft(2, '0')}.${nextMon.month.toString().padLeft(2, '0')}.${nextMon.year}': [
              {
                'subject': 'Chemie',
                'teacher': 'Ing. Jiří Kučera',
                'room': 'IV',
                'time': '1 (8:00 - 8:45)',
              },
            ],
          },
          'stable_baseline_source': 'scraped',
          'stable_baseline': {
            '0|1': {
              'weekday': 0,
              'period': 1,
              'subject': 'Matematika',
              'teacher': 'Mgr. Jana Nováková',
              'room': 'II',
              'start_min': 480,
              'support': 5,
            },
          },
        },
      );
    }

    Future<void> pumpPhone(WidgetTester tester, AppState s, DateTime now) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(() => FixedAppStateController(s)),
          ],
          child: MaterialApp(
            theme: darkTokens.toThemeData(),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: LiveTimetableView(
                  tokens: AppTokens.dark(),
                  narrow: true,
                  now: now,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    void phoneView(WidgetTester tester) {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      Strings.lang = 'cs';
      final previous = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exceptionAsString().contains('overflowed')) return;
        previous?.call(details);
      };
      addTearDown(() => FlutterError.onError = previous);
    }

    testWidgets('compact header: no legend, menu, and "Tento týden" only away',
        (tester) async {
      phoneView(tester);
      final s = weekState(DateTime(2026, 10, 12));
      await pumpPhone(tester, s, DateTime(2026, 10, 12, 10, 0));

      expect(find.byType(CompactTable), findsOneWidget);
      expect(find.text(Strings.get('legend_now')), findsNothing);
      final thisWeek = find.widgetWithText(TextButton, Strings.get('this_week'));
      expect(thisWeek, findsNothing);

      // The first chevron is the week arrow (the changes list has more).
      await tester.tap(find.byIcon(Icons.chevron_right).first);
      await tester.pump();
      expect(thisWeek, findsOneWidget);
      await tester.tap(thisWeek);
      await tester.pump();
      expect(thisWeek, findsNothing);

      // ⋮ → Stálý rozvrh.
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckedPopupMenuItem<String>));
      await tester.pumpAndSettle();
      expect(s.showStableTimetable, isTrue);
      expect(thisWeek, findsOneWidget);
      await tester.tap(thisWeek);
      await tester.pump();
      expect(s.showStableTimetable, isFalse);

      // Tabulka | Seznam: the list is one day by default.
      await tester.tap(find.text(Strings.get('view_list')));
      await tester.pumpAndSettle();
      expect(s.timetableView, 'list');
      expect(find.byType(DayTimeline), findsOneWidget);
      expect(find.text('Matematika'), findsOneWidget);
    });

    testWidgets('week list folds the finished days and opens them on tap',
        (tester) async {
      phoneView(tester);
      final s = weekState(DateTime(2026, 10, 12), view: 'list')
        ..config.data['timetable_list_style'] = 'week';
      await pumpPhone(tester, s, DateTime(2026, 10, 14, 10, 0));

      expect(find.byType(WeekList), findsOneWidget);
      // Monday and Tuesday are over: folded. Wednesday to Friday are open.
      expect(find.byIcon(Icons.expand_more), findsNWidgets(2));
      expect(find.byIcon(Icons.expand_less), findsNWidgets(3));
      await tester.tap(find.byIcon(Icons.expand_more).first);
      await tester.pump();
      expect(find.byIcon(Icons.expand_more), findsOneWidget);
      // Any day folds shut too.
      await tester.tap(find.byIcon(Icons.expand_less).last);
      await tester.pump();
      expect(find.byIcon(Icons.expand_more), findsNWidgets(2));
    });

    testWidgets('a substitution is blue, listed under the week, old → new',
        (tester) async {
      phoneView(tester);
      final s = weekState(DateTime(2026, 10, 12));
      final monday = (s.data['timetable'] as Map)['12.10.2026'] as List;
      (monday.first as Map)['teacher'] = 'Mgr. Petr Horák';
      await pumpPhone(tester, s, DateTime(2026, 10, 12, 7, 0));

      expect(find.text(Strings.get('tt_band_substitution')), findsOneWidget);
      expect(find.text(Strings.get('tt_week_changes')), findsOneWidget);
      final changedCell = find.ancestor(
          of: find.text(Strings.get('tt_band_substitution')),
          matching: find.byType(Container));
      final fills = tester
          .widgetList<Container>(changedCell)
          .map((c) => (c.decoration as BoxDecoration?)?.color)
          .whereType<Color>();
      final accent = AppTokens.dark().accent;
      expect(fills.any((c) => c.b > c.r && c.b > c.g), isTrue,
          reason: 'changed lessons are tinted with the blue accent $accent');

      await tester.tap(find.text('Horák').first);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.textContaining('Nováková'), findsWidgets);
      expect(find.textContaining('Horák'), findsWidgets);
    });
  });
}

class FixedAppStateController extends AppStateController {
  final AppState fixed;
  FixedAppStateController(this.fixed);

  @override
  AppState build() => fixed;
}

/// The ring around the running lesson, on the table's last row, isn't cut
/// off by the table's sideways scroll view.
void expectRingInside(WidgetTester tester, Finder table) {
  final ring = find.descendant(
      of: table,
      matching: find.byWidgetPredicate((w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).boxShadow != null));
  final view = find.descendant(of: table, matching: find.byType(Scrollable));
  final ringRect = tester.getRect(ring).inflate(2);
  expect(ringRect.bottom, lessThanOrEqualTo(tester.getRect(view.first).bottom));
}
