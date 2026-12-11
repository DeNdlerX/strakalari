// Port of the safety-critical send-path tests.
//
// Covers test_excuse_generation.py, test_strava_ordering.py (order-selected
// path), test_strava_low_balance.py (ordering half), test_unconfirmed_excuses.py
// (TestSendPath, TestOutboxSettles), test_excuse_history.py (phase-4 cases:
// concurrent sends, covered-not-resent, example fallback),
// test_sent_excuses.py (sync half), test_excuse_ignore_list.py
// (TestIgnoredExcuses), test_models.py (2 engine cases), test_config.py
// (phase-4 cases), test_data_safety.py (history/write-log/blacklist/quarantine
// cases) and test_automation_safety.py (send/audit/count cases).
//
// Phase-3 hooks (resolveLunchCutoffHook etc.) are assigned fakes here —
// the Dart mirror of monkeypatching the module functions. Cases whose SUT
// lives in the Flutter UI or another phase are NOT here (see the
// delivery report): AppState/tray/dialog cases, the gemini fallback,
// and the pure excuse_history/config/cache cases already covered by
// excuse_history_test.dart, config_test.dart, cache_test.dart.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:test/test.dart';

import 'package:strakalari_core/src/automation/audit.dart' as audit;
import 'package:strakalari_core/src/automation/automation.dart';
import 'package:strakalari_core/src/automation/excuse_history.dart';
import 'package:strakalari_core/src/automation/refresh.dart';
import 'package:strakalari_core/src/bakalari/client.dart';
import 'package:strakalari_core/src/bakalari/events.dart'
    show SchoolEvent, SchoolEventKind;
import 'package:strakalari_core/src/bakalari/http_session.dart';
import 'package:strakalari_core/src/models.dart';
import 'package:strakalari_core/src/platform/packaging.dart';
import 'package:strakalari_core/src/storage/cache.dart';
import 'package:strakalari_core/src/storage/helpers.dart';
import 'package:strakalari_core/src/storage/secret_store.dart';
import 'package:strakalari_core/src/strava/client.dart';

import 'fake_bakalari.dart';

/// Scripted Bakaláři client (mirrors the MagicMock clients in Python).
class FakeBak extends BakalariClient {
  FakeBak({Map<String, Object?> cfg = const {}}) : super(cfg);

  int loginCalls = 0;
  int executeCalls = 0;
  bool executeResult = true;
  bool executeUncertain = false;
  Duration executeDelay = Duration.zero;
  Completer<void>? executeGate;
  void Function()? onExecute;
  List<List<Object?>> executeArgs = [];
  List<Map<String, Object?>>? sentExcusesResult = [];

  @override
  Future<void> login() async {
    loginCalls++;
  }

  @override
  Future<bool> executeExcuse(String dayStart, String dayEnd,
      [Object? startLesson,
      Object? endLesson,
      String? customText,
      bool isDays = false,
      String? excuseType]) async {
    executeCalls++;
    executeArgs.add(
        [dayStart, dayEnd, startLesson, endLesson, customText, isDays, excuseType]);
    final gate = executeGate;
    if (gate != null) await gate.future;
    if (executeDelay > Duration.zero) {
      await Future<void>.delayed(executeDelay);
    }
    onExecute?.call();
    lastSubmitUncertain = executeUncertain;
    return executeResult;
  }

  @override
  Future<List<Map<String, Object?>>?> fetchSentExcuses(
      {int limit = 100, bool useCachedForm = false}) async {
    return sentExcusesResult;
  }
}

/// Scripted Strava client (mirrors the hand fakes in Python).
class FakeStrava extends StravaClient {
  FakeStrava({Map<String, Object?> cfg = const {}}) : super(cfg);

  Map<String, bool> orderOk = {};
  List<bool> orderScript = [];
  bool clickOnOrder = true;

  /// null = missing (like the Python hand fakes): the persisted check
  /// falls back to "not immediate".
  bool? saveButton;
  bool saveResult = true;
  List<String>? saved;
  List<String>? restoredDays;
  int orderCalls = 0;

  @override
  Future<void> login() async {}

  @override
  Future<Map<String, Object?>> fetchData() async => {};

  @override
  bool order(Object? mealId, [List<Object?>? allDayIds]) {
    orderCalls++;
    final m = '$mealId';
    final ok = orderScript.isNotEmpty
        ? orderScript.removeAt(0)
        : (orderOk[m] ?? false);
    if (clickOnOrder && !orderedDict.values.contains(m)) {
      clicksMade++;
    }
    return ok;
  }

  Set<String>? verifiedIds;

  @override
  bool verified(Object? mealId) =>
      verifiedIds == null ? true : verifiedIds!.contains('$mealId');

  @override
  String noticeSuffix() => '';

  @override
  void restoreOriginal(
      List<Object?> failed, Map<String, Object?> originalOrdered) {
    restoredDays = [
      for (final p in failed) '${(p as Map)['day']}'
    ];
  }

  @override
  Future<bool> saveConfirm([List<String>? verifyIds]) async {
    saved = verifyIds == null ? null : List<String>.of(verifyIds);
    return saveResult;
  }

  @override
  bool findSaveButton([int timeoutMs = 0]) {
    final b = saveButton;
    if (b == null) throw UnimplementedError('no save button seam');
    return b;
  }
}

/// Orders the first meal, then Strava refuses everything for lack of money.
class BrokeStrava extends StravaClient {
  BrokeStrava(this.seedMenu) : super(const {});

  final Map<String, Map<String, String>> seedMenu;
  final List<String> ordered = [];

  @override
  Future<void> login() async {}

  @override
  Future<Map<String, Object?>> fetchData() async {
    foodDict.clear();
    foodDict.addAll(seedMenu);
    return {};
  }

  @override
  bool order(Object? mealId, [List<Object?>? allDayIds]) {
    final m = '$mealId';
    if (m.contains('&-1&')) {
      ordered.add(m);
      return true;
    }
    if (ordered.isNotEmpty && !insufficientBalance) {
      insufficientBalance = true;
      return false;
    }
    if (insufficientBalance) {
      throw StateError('no meal order may be tried after a low-balance refusal');
    }
    clicksMade++;
    ordered.add(m);
    return true;
  }

  @override
  bool verified(Object? mealId) => ordered.contains('$mealId');

  @override
  bool findSaveButton([int timeoutMs = 0]) => true;

  @override
  void restoreOriginal(
      List<Object?> failed, Map<String, Object?> originalOrdered) {
    throw StateError('a refused (unchanged) day needs no restore');
  }

  @override
  Future<bool> saveConfirm([List<String>? verifyIds]) async => true;
}

Strakalari realApp(Directory tmp,
    [Map<String, Object?> configData = const {}]) {
  return Strakalari(
      configFile: '${tmp.path}/config.json', configData: configData);
}

/// Strakalari with a stubbed timetable (mirrors monkeypatching
/// `timetableData` plus a failing `_send_excuse` tripwire in Python).
class _PendingApp extends Strakalari {
  _PendingApp(this.raw,
      {required super.configFile, super.configData, super.onLog, super.dataDir})
      : super();

  final Map<String, Object?> raw;

  @override
  Map<String, Object?> get timetableData => raw;

  @override
  Future<String> sendExcuse(Map<String, Object?> excuse,
      String? customText, {String source = 'manual'}) async {
    throw StateError('ignored absence was sent');
  }
}

/// Strakalari with a stubbed pending list (mirrors monkeypatching
/// `Strakalari.generate_excuses` in Python).
class _PendingLessonApp extends Strakalari {
  _PendingLessonApp(this.pending,
      {required super.configFile, super.configData})
      : super();

  @override
  List<Map<String, Object?>> pendingExcuses() => pending;

  final List<Map<String, Object?>> pending;
}

/// Strakalari with a stubbed excuse text (mirrors monkeypatching
/// `default_excuse_text` in Python).
class _TextApp extends Strakalari {
  _TextApp({required super.configFile, super.configData}) : super();

  @override
  String defaultExcuseText(Map<String, Object?> excuse) => 'x';
}

Map<String, Object?> absentLesson(
        {String time = '1 (8:00-8:45)',
        String absType = 'Absent',
        String absText = 'Absence',
        String notice = ''}) =>
    {
      'teacher': 'T',
      'subject': 'M',
      'time': time,
      'absenceType': absType,
      'absencetext': absText,
      'notice': notice,
    };

String dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

void main() {
  late Directory tmp;

  final defaultResolve = resolveLunchCutoffHook;
  final defaultCalendar = effectiveCalendarFreeHook;
  final defaultIsOpen = isLunchOrderOpenHook;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('automation_test_');
    setEnvironmentOverride({
      'STRAKALARI_DATA_DIR': tmp.path,
      'STRAKALARI_NO_KEYRING': '1',
    });
    clearKeyCache();
    // Open future days; past days stay closed (mirrors the real cutoff
    // for the far-future/past dates the tests use).
    resolveLunchCutoffHook = (_) => '12:00';
    effectiveCalendarFreeHook = (_) => <DateTime>{};
    isLunchOrderOpenHook = (day, now, cutoff, free) =>
        !dateOnly(day).isBefore(dateOnly(now));
  });

  tearDown(() {
    resolveLunchCutoffHook = defaultResolve;
    effectiveCalendarFreeHook = defaultCalendar;
    isLunchOrderOpenHook = defaultIsOpen;
    setEnvironmentOverride(null);
    clearKeyCache();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  // -- generate_excuses --------------------------------------------------------

  group('weekendBridging', () {
    test('gapDaysAreNotMerged', () {
      final Map<String, Object?> raw = {
        '07.09.2026': [absentLesson()],
        '09.09.2026': [absentLesson()],
      };
      final excuses = Strakalari.generateExcuses(raw,
          delayDays: 0, overrideToday: DateTime(2026, 9, 20));
      final ranges = [
        for (final e in excuses)
          if (e['type'] == 'pure days') (e['starting_day'], e['ending_day'])
      ];
      expect(ranges, contains(('07.09.2026', '07.09.2026')));
      expect(ranges, contains(('09.09.2026', '09.09.2026')));
      expect(ranges.every((r) => r.$1 == r.$2), isTrue);
    });

    test('trulyConsecutiveDaysStillMerge', () {
      final Map<String, Object?> raw = {
        '07.09.2026': [absentLesson()],
        '08.09.2026': [absentLesson()],
      };
      final excuses = Strakalari.generateExcuses(raw,
          delayDays: 0, overrideToday: DateTime(2026, 9, 20));
      expect(
          excuses.map(jsonEncode).toList(),
          contains(jsonEncode({
            'type': 'pure days',
            'starting_day': '07.09.2026',
            'ending_day': '08.09.2026',
          })));
    });
  });

  group('negatedCancelNotice', () {
    for (final notice in [
      'Neodpadá - beze změny',
      'NEODPADÁ',
      'Nezrušeno',
      'nezruseno',
      'Hodina nevyjmuta ze suplování',
      'ne odpadá',
    ]) {
      test('stillExcuses $notice', () {
        final Map<String, Object?> raw = {
          '10.09.2026': [absentLesson(notice: notice)]
        };
        expect(
            Strakalari.generateExcuses(raw,
                delayDays: 0,
                overrideToday: DateTime(2026, 9, 20)),
            hasLength(1));
      });
    }
    for (final notice in [
      'Odpadá',
      'Hodina odpadá',
      'Zrušeno',
      'Zruseno',
      'Vyjmuto ze suplování',
      'Vyňato',
    ]) {
      test('staysCancelled $notice', () {
        final Map<String, Object?> raw = {
          '10.09.2026': [absentLesson(notice: notice)]
        };
        expect(
            Strakalari.generateExcuses(raw,
                delayDays: 0,
                overrideToday: DateTime(2026, 9, 20)),
            isEmpty);
      });
    }
  });

  group('absenceCaseInsensitive', () {
    final bugfixToday = DateTime(2026, 9, 15);
    for (final v in [
      ('absent', 'neomluveno'),
      ('ABSENT', 'NEOMLUVENO'),
      ('Absent', 'Neomluvena'),
      ('Absent', 'Neomluvená'),
      ('Unexcused', 'Absence'),
      ('unexcused', 'absence'),
    ]) {
      test('variantsGenerate ${v.$1}/${v.$2}', () {
        final Map<String, Object?> raw = {
          '10.09.2026': [absentLesson(absType: v.$1, absText: v.$2)]
        };
        expect(
            generateExcuses(raw,
                delayDays: 0, overrideToday: bugfixToday),
            hasLength(1));
      });
    }
    for (final v in [
      ('AbsentLate', 'Pozdni prichod'),
      ('absentlate', 'pozdní příchod'),
    ]) {
      test('lateVariantsAreIncome ${v.$1}', () {
        final Map<String, Object?> raw = {
          '10.09.2026': [absentLesson(absType: v.$1, absText: v.$2)]
        };
        final excuses = generateExcuses(raw,
            delayDays: 0, overrideToday: bugfixToday);
        expect(excuses, hasLength(1));
        expect(excuses[0]['type'], 'income');
      });
    }

    test('cutoffIsDateBasedNotHourBased', () {
      final Map<String, Object?> raw = {
        '13.09.2026': [absentLesson()]
      };
      final morning = DateTime(2026, 9, 15, 0, 30);
      final night = DateTime(2026, 9, 15, 23, 30);
      expect(
          generateExcuses(raw, delayDays: 2, overrideToday: morning),
          generateExcuses(raw, delayDays: 2, overrideToday: night));
    });
  });

  group('excusedLessonsSkipped', () {
    Map<String, Object?> lesson(String teacher, String subject, String time,
            {String absText = '', String absType = ''}) =>
        {
          'teacher': teacher,
          'subject': subject,
          'time': time,
          'absencetext': absText,
          'absenceType': absType,
        };
    final today = DateTime(2026, 9, 15);

    test('excusedTypeSkipped', () {
      final Map<String, Object?> raw = {
        '10.09.2026': [
          lesson('T1', 'M', '1', absText: 'Omluveno', absType: 'Excused'),
          lesson('T2', 'F', '2', absText: 'Absence', absType: 'Absent'),
        ]
      };
      final excuses =
          generateExcuses(raw, delayDays: 1, overrideToday: today);
      expect(excuses, hasLength(1));
      expect(excuses[0]['starting_lesson'], 2);
      expect(excuses[0]['ending_lesson'], 2);
    });

    test('excusedTextWithAbsentTypeSkipped', () {
      final Map<String, Object?> raw = {
        '10.09.2026': [
          lesson('T1', 'M', '1', absText: 'Omluvená', absType: 'Absent'),
        ]
      };
      expect(generateExcuses(raw, delayDays: 1, overrideToday: today),
          isEmpty);
    });

    test('fullyExcusedDayProducesNothing', () {
      final Map<String, Object?> raw = {
        '10.09.2026': [
          lesson('T1', 'M', '1', absText: 'Omluveno'),
          lesson('T2', 'F', '2', absText: 'Omluveno'),
        ]
      };
      expect(generateExcuses(raw, delayDays: 1, overrideToday: today),
          isEmpty);
    });
  });

  group('holidayBridging', () {
    Map<String, Object?> lesson(String t, String s, String time,
            {String absText = '', String absType = ''}) =>
        {
          'teacher': t,
          'subject': s,
          'time': time,
          'absencetext': absText,
          'absenceType': absType,
        };
    final today = DateTime(2026, 9, 15);

    test('fridayAndTuesdayDoNotBridge', () {
      final Map<String, Object?> raw = {
        '04.09.2026': [
          lesson('T1', 'M', '1', absText: 'Absence'),
          lesson('T2', 'F', '2', absText: 'Absence')
        ],
        '08.09.2026': [
          lesson('T1', 'M', '1', absText: 'Absence'),
          lesson('T2', 'F', '2', absText: 'Absence')
        ],
      };
      final excuses =
          generateExcuses(raw, delayDays: 1, overrideToday: today);
      expect(excuses, hasLength(2));
      expect(excuses.every((e) => e['type'] == 'pure days'), isTrue);
      expect(excuses[0]['starting_day'], '04.09.2026');
      expect(excuses[0]['ending_day'], '04.09.2026');
      expect(excuses[1]['starting_day'], '08.09.2026');
      expect(excuses[1]['ending_day'], '08.09.2026');
    });

    test('presentDayStillBreaksChain', () {
      final Map<String, Object?> raw = {
        '07.09.2026': [
          lesson('T1', 'M', '1', absText: 'Absence'),
          lesson('T2', 'F', '2', absText: 'Absence')
        ],
        '08.09.2026': [lesson('T1', 'M', '1'), lesson('T2', 'F', '2')],
        '09.09.2026': [
          lesson('T1', 'M', '1', absText: 'Absence'),
          lesson('T2', 'F', '2', absText: 'Absence')
        ],
      };
      final excuses =
          generateExcuses(raw, delayDays: 1, overrideToday: today);
      expect(excuses, hasLength(2));
      expect(excuses[0]['starting_day'], '07.09.2026');
      expect(excuses[1]['starting_day'], '09.09.2026');
    });
  });

  group('templatePick', () {
    test('firstMode', () {
      expect(Strakalari.pickTemplate(['a', 'b'], 'first'), 'a');
    });

    test('randomModePicksFromList', () {
      for (var i = 0; i < 20; i++) {
        expect(Strakalari.pickTemplate(['a', 'b', 'c'], 'random'),
            isIn(['a', 'b', 'c']));
      }
    });

    test('emptyTemplates', () {
      expect(Strakalari.pickTemplate([], 'random'), '');
    });
  });

  group('excuseDelayConfig', () {
    test('defaultDelay', () {
      expect(realApp(tmp).excuseDelayDays, 2);
    });

    test('customDelay', () {
      expect(
          realApp(tmp, {'excuse_delay_days': 5}).excuseDelayDays, 5);
    });
  });

  group('generateExcusesCases', () {
    final today = DateTime(2026, 9, 15);

    test('multiGroupStatusPrioritization', () {
      final Map<String, Object?> raw = {
        '10.09.2026': [
          {
            'teacher': 'Mgr. Jan Novák',
            'subject': 'Matematika',
            'time': '1 (8:00 - 8:45)',
            'absencetext': '',
            'absenceType': '',
          },
          {
            'teacher': 'Mgr. Eva Bílá',
            'subject': 'Německý jazyk (sk. 1)',
            'time': '2 (8:55 - 9:40)',
            'absencetext': 'Absence',
            'absenceType': 'Absent',
          },
          {
            'teacher': 'Mgr. Petr Černý',
            'subject': 'Francouzský jazyk (sk. 2)',
            'time': '2 (8:55 - 9:40)',
            'absencetext': '',
            'absenceType': '',
          },
        ]
      };
      final excuses =
          generateExcuses(raw, delayDays: 1, overrideToday: today);
      expect(excuses, hasLength(1));
      expect(excuses[0]['type'], 'days and hours');
      expect(excuses[0]['starting_day'], '10.09.2026');
      expect(excuses[0]['starting_lesson'], 2);
      expect(excuses[0]['ending_lesson'], 2);
    });

    test('pureDaysConsecutive', () {
      Map<String, Object?> l(String t, String s, String time) =>
          {'teacher': t, 'subject': s, 'time': time, 'absencetext': 'Absence'};
      final Map<String, Object?> raw = {
        '07.09.2026': [l('T1', 'M', '1'), l('T2', 'F', '2')],
        '08.09.2026': [l('T1', 'M', '1'), l('T2', 'F', '2')],
      };
      final excuses =
          generateExcuses(raw, delayDays: 1, overrideToday: today);
      expect(excuses, hasLength(1));
      expect(excuses[0]['type'], 'pure days');
      expect(excuses[0]['starting_day'], '07.09.2026');
      expect(excuses[0]['ending_day'], '08.09.2026');
    });

    test('lateIncomeExcuse', () {
      final Map<String, Object?> raw = {
        '10.09.2026': [
          {
            'teacher': 'T1',
            'subject': 'M',
            'time': '1',
            'absencetext': 'Pozdní příchod',
            'absenceType': 'AbsentLate',
          },
          {'teacher': 'T2', 'subject': 'F', 'time': '2', 'absencetext': ''},
        ]
      };
      final excuses =
          generateExcuses(raw, delayDays: 1, overrideToday: today);
      expect(excuses, hasLength(1));
      expect(excuses[0]['type'], 'income');
      expect(excuses[0]['starting_lesson'], 1);
      expect(excuses[0]['ending_lesson'], 1);
    });

    test('pureDaysAcrossWeekend', () {
      Map<String, Object?> l(String t, String s, String time) =>
          {'teacher': t, 'subject': s, 'time': time, 'absencetext': 'Absence'};
      final Map<String, Object?> raw = {
        '04.09.2026': [l('T1', 'M', '1'), l('T2', 'F', '2')],
        '07.09.2026': [l('T1', 'M', '1'), l('T2', 'F', '2')],
      };
      final excuses =
          generateExcuses(raw, delayDays: 1, overrideToday: today);
      expect(excuses, hasLength(2));
      expect(excuses.every((e) => e['type'] == 'pure days'), isTrue);
      expect(excuses[0]['starting_day'], '04.09.2026');
      expect(excuses[0]['ending_day'], '04.09.2026');
      expect(excuses[1]['starting_day'], '07.09.2026');
      expect(excuses[1]['ending_day'], '07.09.2026');
    });

    test('delayDaysCutoff', () {
      Map<String, Object?> l(String t, String s, String time) =>
          {'teacher': t, 'subject': s, 'time': time, 'absencetext': 'Absence'};
      final Map<String, Object?> raw = {
        '10.09.2026': [l('T1', 'M', '1')],
        '14.09.2026': [l('T1', 'M', '1')],
      };
      final excuses =
          generateExcuses(raw, delayDays: 2, overrideToday: today);
      expect(excuses, hasLength(1));
      expect(excuses[0]['starting_day'], '10.09.2026');
    });

    test('fragmentedSameDayAbsences', () {
      final Map<String, Object?> raw = {
        '10.09.2026': [
          {
            'teacher': 'T1',
            'subject': 'M',
            'time': '1 (8:00 - 8:45)',
            'absencetext': 'Absence'
          },
          {
            'teacher': 'T2',
            'subject': 'ČJ',
            'time': '2 (8:55 - 9:40)',
            'absencetext': ''
          },
          {
            'teacher': 'T3',
            'subject': 'AJ',
            'time': '3 (10:00 - 10:45)',
            'absencetext': ''
          },
          {
            'teacher': 'T4',
            'subject': 'D',
            'time': '4 (10:55 - 11:40)',
            'absencetext': 'Absence'
          },
        ]
      };
      final excuses =
          generateExcuses(raw, delayDays: 1, overrideToday: today);
      expect(excuses, hasLength(2));
      expect(excuses[0]['starting_lesson'], 1);
      expect(excuses[0]['ending_lesson'], 1);
      expect(excuses[1]['starting_lesson'], 4);
      expect(excuses[1]['ending_lesson'], 4);
    });

    test('genericEarlyLeaveIsAutoExcusedLikeUi', () {
      expect(absenceKind('AbsentEarly', 'Předčasný odchod'), 'early');
      final Map<String, Object?> raw = {
        '10.09.2026': [
          {
            'teacher': 'T',
            'subject': 'M',
            'time': '1',
            'absencetext': '',
            'absenceType': ''
          },
          {
            'teacher': 'T',
            'subject': 'F',
            'time': '2',
            'absencetext': 'Předčasný odchod',
            'absenceType': 'AbsentEarly'
          },
        ]
      };
      final excuses =
          generateExcuses(raw, delayDays: 1, overrideToday: today);
      expect(
          excuses
              .map((e) => (e['type'], e['starting_lesson']))
              .toList(),
          [('soon', 2)]);
    });

    test('notCountedAbsenceIsNeverExcused', () {
      expect(absenceKind('NotCounted', 'Nezapočtená absence'), '');
      expect(absenceKind('', 'Nezapočtená absence'), '');
      expect(absenceKind('School', 'Školní akce'), '');
      expect(absenceKind('Absent', 'Absence'), 'absent');
      final Map<String, Object?> raw = {
        '10.09.2026': [
          {
            'teacher': 'T',
            'subject': 'M',
            'time': '1',
            'absencetext': 'Nezapočtená absence',
            'absenceType': 'NotCounted'
          },
          {
            'teacher': 'T',
            'subject': 'F',
            'time': '2',
            'absencetext': 'Nezapočtená absence',
            'absenceType': 'NotCounted'
          },
        ]
      };
      expect(generateExcuses(raw, delayDays: 1, overrideToday: today),
          isEmpty);
    });
  });

  group('engineCases', () {
    Map<String, Object?> l({String absText = 'Absence', String absType = 'Absent'}) =>
        absentLesson(time: '1 (8:00-8:45)', absType: absType, absText: absText);

    test('engineExcusesNeomluvenoDay', () {
      final Map<String, Object?> raw = {
        '07.09.2026': [l(absText: 'Neomluveno')]
      };
      expect(
          Strakalari.generateExcuses(raw,
                  delayDays: 0,
                  overrideToday: DateTime(2026, 9, 20))
              .map(jsonEncode)
              .toList(),
          contains(jsonEncode({
            'type': 'pure days',
            'starting_day': '07.09.2026',
            'ending_day': '07.09.2026',
          })));
    });

    test('engineExcusesUnexcusedType', () {
      final Map<String, Object?> raw = {
        '07.09.2026': [l(absType: 'Unexcused')]
      };
      expect(
          Strakalari.generateExcuses(raw,
              delayDays: 0,
              overrideToday: DateTime(2026, 9, 20)),
          hasLength(1));
    });
  });

  group('ignoredExcuses', () {
    Map<String, Object?> absent(String time) => absentLesson(time: time);
    final today = DateTime(2026, 9, 20);

    String uiKey(Map<String, Object?> raw, int period) {
      final tasks = excuseTasksFromLessons(
          lessonsFromTimetable(Map<String, Object?>.of(raw)));
      return tasks.firstWhere((t) => t.period == period).key;
    }

    test('ignoredLessonIsNeverAutoExcused', () {
      final Map<String, Object?> raw = {
        '08.09.2026': [
          absent('1 (8:00-8:45)'),
          absent('2 (8:55-9:40)'),
          absent('3 (10:00-10:45)')
        ]
      };
      final key = uiKey(raw, 2);
      final excuses = generateExcuses(raw,
          delayDays: 0, overrideToday: today, ignored: [key]);
      expect(
          excuses
              .map((e) =>
                  (e['type'], e['starting_lesson'], e['ending_lesson']))
              .toSet(),
          {('days and hours', 1, 1), ('days and hours', 3, 3)});
    });

    test('ignoredDayBreaksFullDayChain', () {
      final Map<String, Object?> raw = {
        '07.09.2026': [absent('1 (8:00-8:45)')],
        '08.09.2026': [absent('1 (8:00-8:45)')],
        '09.09.2026': [absent('1 (8:00-8:45)')],
      };
      final key = uiKey(
          <String, Object?>{'08.09.2026': raw['08.09.2026']!}, 1);
      final excuses = generateExcuses(raw,
          delayDays: 0, overrideToday: today, ignored: [key]);
      expect(
          excuses
              .map((e) => (e['starting_day'], e['ending_day']))
              .toList(),
          [('07.09.2026', '07.09.2026'), ('09.09.2026', '09.09.2026')]);
    });

    test('excuseAbsencePassesConfigIgnoreList', () async {
      final day = dmy(clock.now().subtract(const Duration(days: 1)));
      final Map<String, Object?> raw = {
        day: [absent('1 (8:00-8:45)')]
      };
      final key = uiKey(raw, 1);
      final app = _PendingApp(raw,
          configFile: '${tmp.path}/config.json',
          configData: {
            'excuse_mode': 'auto',
            'excuse_delay_days': 0,
            'ignored_excuses': [key],
          });
      app.bakalariClient = FakeBak();
      expect(await app.excusePending(), 0);
    });

    group('notCountedEventLessons', () {
      // Lesson 2 of yesterday is taken by an event without the class.
      (List<Map<String, Object?>>, List<String>) pendingWith(
              String absType, String absText) =>
          withClock(Clock.fixed(DateTime(2026, 11, 20, 10)), () {
        final day = DateTime(2026, 11, 19);
        saveDataCache({
          'school_events': [
            SchoolEvent(
              id: '448',
              kind: SchoolEventKind.event,
              name: 'Turnaj',
              start: day,
              end: day,
              fromLesson: '2',
              toLesson: '2',
            ).toCache(),
          ],
        }, dataDir: tmp.path);
        final logs = <String>[];
        final app = _PendingApp({
          dmy(day): [
            absent('1 (8:00-8:45)'),
            absentLesson(
                time: '2 (8:55-9:40)', absType: absType, absText: absText),
          ],
        },
            configFile: '${tmp.path}/config.json',
            configData: {'excuse_mode': 'auto', 'excuse_delay_days': 0},
            onLog: logs.add,
            dataDir: tmp.path);
        return (app.pendingExcuses(), logs);
      });

      test('stillAbsentIsLoggedNotSent', () {
        final (pending, logs) = pendingWith('Absent', 'Absence');
        expect(
            pending
                .map((e) => (e['starting_lesson'], e['ending_lesson']))
                .toList(),
            [(1, 1)]);
        expect(logs.where((m) => m.contains('Not auto-excusing')), hasLength(1));
      });

      test('bookedByTheSchoolIsNotLogged', () {
        final (pending, logs) =
            pendingWith('NotCounted', 'Nezapočtená absence');
        expect(pending, hasLength(1));
        expect(logs.where((m) => m.contains('Not auto-excusing')), isEmpty);
      });
    });

    test('garbageKeysAreIgnoredSafely', () {
      final Map<String, Object?> raw = {
        '08.09.2026': [absent('1 (8:00-8:45)')]
      };
      expect(
          generateExcuses(raw,
              delayDays: 0,
              overrideToday: today,
              ignored: const ['nonsense', '2026-13-01|1|M', null]),
          generateExcuses(raw, delayDays: 0, overrideToday: today));
    });
  });

  // -- the send path -----------------------------------------------------------

  group('sendPath', () {
    Map<String, Object?> lesson() => {
          'type': 'days and hours',
          'starting_day': '21.09.2026',
          'ending_day': '21.09.2026',
          'starting_lesson': 3,
          'ending_lesson': 4,
        };

    (Strakalari, FakeBak) app({bool uncertain = true}) {
      final client = FakeBak()
        ..executeUncertain = uncertain
        ..executeResult = false;
      final a = realApp(tmp, {
        'already_excused_file': '${tmp.path}/history.json',
      });
      a.bakalariClient = client;
      return (a, client);
    }

    test('uncertainSubmitIsRecordedNotFailed', () async {
      final (a, _) = app();
      expect(await a.sendExcuse(Map<String, Object?>.of(lesson()), 'x'),
          'unconfirmed');
      final pending =
          loadUnconfirmed('${tmp.path}/history.json', utf8);
      expect(pending, hasLength(1));
      expect(pending[0]['starting_lesson'], 3);
      expect(File('${tmp.path}/history.json').existsSync(), isFalse);
    });

    test('unconfirmedBlocksTheNextSend', () async {
      final (a, client) = app();
      await a.sendExcuse(Map<String, Object?>.of(lesson()), 'x');
      expect(await a.sendExcuse(Map<String, Object?>.of(lesson()), 'x'),
          'skipped');
      expect(client.executeCalls, 1);
    });

    test('corruptSidecarIsQuarantinedAndTheSendGoesOn', () async {
      final (a, client) = app(uncertain: false);
      final sidecar = unconfirmedPath('${tmp.path}/history.json');
      File(sidecar).writeAsStringSync('{not json');
      expect(await a.sendExcuse(Map<String, Object?>.of(lesson()), 'x'),
          'failed');
      // The send ran (it was not aborted by the FormatException) ...
      expect(client.executeCalls, 1);
      // ... and the bad file was moved aside, not left in place.
      expect(File(sidecar).existsSync(), isFalse);
      expect(
          tmp
              .listSync()
              .any((e) => e.path.contains('unconfirmed.json.corrupt-')),
          isTrue);
    });

    test('certainFailureIsRetryable', () async {
      final (a, client) = app(uncertain: false);
      expect(await a.sendExcuse(Map<String, Object?>.of(lesson()), 'x'),
          'failed');
      expect(loadUnconfirmed('${tmp.path}/history.json', utf8), isEmpty);
      expect(await a.sendExcuse(Map<String, Object?>.of(lesson()), 'x'),
          'failed');
      expect(client.executeCalls, 2);
    });

    test('sidecarWriteFailureFallsBackToHistory', () async {
      final (a, _) = app();
      // A directory at the sidecar path: the sidecar write fails like a
      // full disk, while the history write next to it still works.
      Directory(unconfirmedPath('${tmp.path}/history.json'))
          .createSync();
      expect(await a.sendExcuse(Map<String, Object?>.of(lesson()), 'x'),
          'unconfirmed');
      final decoded = jsonDecode(
          await File('${tmp.path}/history.json').readAsString()) as List;
      expect(
          decoded.any((h) =>
              h is Map &&
              h['type'] == 'days and hours' &&
              h['starting_lesson'] == 3),
          isTrue);
      // The fallback entry covers the absence: no second submit.
      expect(await a.sendExcuse(Map<String, Object?>.of(lesson()), 'x'),
          'covered');
    });

    test('autoCountsANewUnconfirmedAsAFailure', () async {
      final (a, _) = app();
      final app2 = _PendingLessonApp(
          [Map<String, Object?>.of(lesson())],
          configFile: '${tmp.path}/config.json',
          configData: {
            'excuse_mode': 'auto',
            'excuse_delay_days': 0,
          });
      app2.bakalariClient =
          (a.bakalariClient as FakeBak)..executeResult = false;
      expect(await app2.excusePending(), 0);
      expect(app2.lastExcuseFailures, 1);
    });

    test('concurrentSyncWaitsForSendAndKeepsBoth', () async {
      // A-M1: a send blocked mid-submit plus a concurrent web sync. The
      // sync must wait for the send's history lock (not rewrite the
      // history mid-send), and afterwards the history holds both.
      final gate = Completer<void>();
      final (a, client) = app(uncertain: false);
      client.executeResult = true;
      client.executeGate = gate;
      client.sentExcusesResult = [
        {
          'type': 'pure days',
          'starting_day': '22.09.2026',
          'ending_day': '22.09.2026',
        },
      ];
      client.sentExcusesFrom = DateTime(2026, 8, 26);
      final sendFuture =
          a.sendExcuse(Map<String, Object?>.of(lesson()), 'x');
      // Wait until the send holds the lock inside the submit.
      final spinDeadline = DateTime.now().add(const Duration(seconds: 5));
      while (client.executeCalls == 0) {
        if (!DateTime.now().isBefore(spinDeadline)) {
          throw StateError('the send never reached the submit');
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      var syncDone = false;
      final syncFuture =
          a.syncWebExcusesToHistory().whenComplete(() => syncDone = true);
      // The sync must still be waiting while the submit is gated.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(syncDone, isFalse);
      gate.complete();
      final results = await Future.wait([sendFuture, syncFuture]);
      expect(results[0], 'sent');
      expect(results[1], 1);
      expect(client.executeCalls, 1);
      final stored = (jsonDecode(
              await File('${tmp.path}/history.json').readAsString())
          as List)
          .whereType<Map<String, Object?>>()
          .toList();
      expect(
          stored.any((h) =>
              h['type'] == 'days and hours' &&
              h['starting_day'] == '21.09.2026'),
          isTrue);
      expect(
          stored.any((h) =>
              h['type'] == 'pure days' &&
              h['starting_day'] == '22.09.2026'),
          isTrue);
    });
  });

  group('outboxSettles', () {
    (Strakalari, FakeBak) syncApp(List<Map<String, Object?>> discovered) {
      final client = FakeBak()
        ..sentExcusesResult = discovered
        ..sentExcusesFrom = DateTime(2026, 8, 26);
      final a = realApp(tmp, {
        'already_excused_file': '${tmp.path}/history.json',
      });
      a.bakalariClient = client;
      return (a, client);
    }

    void seed(Strakalari a, Map<String, Object?> entry) {
      File(unconfirmedPath(a.alreadyExcusedFile))
          .writeAsStringSync(jsonEncode([entry]));
    }

    Map<String, Object?> lesson() => {
          'type': 'days and hours',
          'starting_day': '21.09.2026',
          'ending_day': '21.09.2026',
          'starting_lesson': 3,
          'ending_lesson': 4,
        };
    test('foundInOutboxIsConfirmed', () async {
      final (a, _) = syncApp([Map<String, Object?>.of(lesson())]);
      seed(a, unconfirmedEntry(lesson(), clock.now()));
      await a.syncWebExcusesToHistory();
      expect(a.lastOutboxSyncOk, isTrue);
      expect(loadUnconfirmed(a.alreadyExcusedFile, utf8), isEmpty);
    });

    test('absentFromOutboxAfterGraceIsReleased', () async {
      final logs = <String>[];
      final (a, _) = syncApp([]);
      a.onLog = logs.add;
      seed(
          a,
          unconfirmedEntry(lesson(),
              clock.now().subtract(const Duration(hours: 1))));
      await a.syncWebExcusesToHistory();
      expect(a.lastOutboxSyncOk, isTrue);
      expect(loadUnconfirmed(a.alreadyExcusedFile, utf8), isEmpty);
      expect(logs.any((m) => m.contains('NOT sent')), isTrue);
    });

    test('freshSubmitIsKept', () async {
      final (a, _) = syncApp([]);
      seed(a, unconfirmedEntry(lesson(), clock.now()));
      await a.syncWebExcusesToHistory();
      expect(loadUnconfirmed(a.alreadyExcusedFile, utf8), hasLength(1));
    });

    test('failedReadSettlesNothing', () async {
      final (a, _) = syncApp(const []);
      (a.bakalariClient as FakeBak).sentExcusesResult = null;
      seed(
          a,
          unconfirmedEntry(lesson(),
              clock.now().subtract(const Duration(hours: 1))));
      await a.syncWebExcusesToHistory();
      expect(a.lastOutboxSyncOk, isFalse);
      expect(loadUnconfirmed(a.alreadyExcusedFile, utf8), hasLength(1));
    });
  });

  group('syncPath', () {
    test('syncWithoutCredentialsIsNoop', () async {
      final hist = File('${tmp.path}/already_excused_lessons.json')
        ..writeAsStringSync('[]');
      final app = realApp(tmp, {'already_excused_file': hist.path});
      try {
        // No Bakaláři URL/username: the read fails, nothing is written.
        expect(await app.syncWebExcusesToHistory(), 0);
      } finally {
        app.close();
      }
      expect(hist.readAsStringSync().trim(), '[]');
    });

    test('syncTreatsNoneAsUnknown', () async {
      final app = realApp(tmp);
      final fake = FakeBak()..sentExcusesResult = null;
      app.bakalariClient = fake;
      expect(await app.syncWebExcusesToHistory(), 0);
    });
  });

  group('completeExcuseHistoryF2', () {
    test('pendingExcusesFollowsSemesterWindowAndOutboxBounds', () {
      withClock(Clock.fixed(DateTime(2026, 11, 20, 10, 0)), () {
        final raw = <String, Object?>{
          // Before Sep 1 semester start -> excluded even with full school-year outbox.
          '28.08.2026': [absentLesson()],
          // > 30 days ago inside 1st semester -> included when outbox covers from Aug 20.
          '10.09.2026': [absentLesson()],
          // Inside rolling 30-day window -> included.
          '10.11.2026': [absentLesson()],
        };

        final fullOutboxApp = realApp(tmp, {'excuse_delay_days': 2})
          ..bakalariClient = (FakeBak()
            ..timetableData = raw
            ..sentExcusesFrom = DateTime(2026, 8, 20));
        final fullDays = [
          for (final e in fullOutboxApp.pendingExcuses()) e['starting_day']
        ];
        expect(fullDays, ['10.09.2026', '10.11.2026']);

        final narrowOutboxApp = realApp(tmp, {'excuse_delay_days': 2})
          ..bakalariClient = (FakeBak()
            ..timetableData = raw
            ..sentExcusesFrom = DateTime(2026, 10, 21));
        final narrowDays = [
          for (final e in narrowOutboxApp.pendingExcuses()) e['starting_day']
        ];
        expect(narrowDays, ['10.11.2026']);
      });
    });

    test('syncReadsOver100PagedExcusesAndReusesDetailCacheAcrossInstances',
        () async {
      const total = 105;
      final ids = [for (var i = 1; i <= total; i++) '${6000 + i}'];
      final server = FakeBakalari({
        'GET /next/komens.aspx': '<html><body><form id="formbaka">'
            '<input type="hidden" name="ctl00\$cphmain\$hfListType" id="hfListType" value="odeslane">'
            '<span id="cphmain_obdobiLabel">20.8.2026 - 31.8.2027</span>'
            '</form></body></html>',
        'POST /next/komens.aspx': (FakeRequest req) {
          final form = Uri.splitQueryString(utf8.decode(req.body));
          final cb = jsonDecode(form['__CALLBACKPARAM']!.substring(3)) as Map;
          final pageNumber = cb['pageNumber'] as int;
          final size = cb['pageSize'] as int;
          final reload = cb['reloadMessages'] as bool;
          final slice = reload ? ids.take(size) : ids.take(pageNumber * size);
          final html = [
            for (final id in slice)
              '<table data-idmsg="$id" data-sortdate="0:2026-09-05T08:00:00" data-msgtype="OMLUVENKA"></table>',
          ].join();
          return dxReply('<div class="komens-messages-wrapper">$html</div>');
        },
        'POST /Komens/GetMessageDataAsync': (FakeRequest req) {
          final id =
              int.parse('${(jsonDecode(utf8.decode(req.body)) as Map)['idmsg']}');
          final idx = id - 6001;
          final day = addDays(DateTime(2026, 9, 1), idx % 90);
          return {
            'success': true,
            'error': null,
            'data': {
              'Kind': 'OMLUVENKA',
              'DateFrom': dmy(day),
              'DateTo': dmy(day),
              'TimeFrom': '',
              'TimeTo': '',
            },
          };
        },
        'POST /Timetable/GetContentData': (FakeRequest req) {
          final payload = jsonDecode(utf8.decode(req.body)) as Map;
          final d = DateTime.tryParse('${payload['date'] ?? ''}') ??
              DateTime(2026, 11, 16);
          return weekContent([
            {
              'day': dmy(d),
              'teacher': 'T',
              'subjecttext': 'M',
              'time': '1 (8:00 - 8:45)',
            }
          ]);
        },
        'GET /Absence/Continuous':
            '<script>DatesInformations = ko.mapping.fromJS({"DefaultDateFrom":{"DefaultValue":"2026-09-01T00:00:00+02:00"},"DefaultDateTo":{"DefaultValue":"2026-09-15T00:00:00+02:00"}});</script>',
        'GET /Absence/Continuous/GetAbsenceBySubjects': [
          {'Name': 'Matematika', 'LessonCount': 10, 'Count': 0, 'Percent': 0},
        ],
        'POST /Teaching/Subjects': {'data': <Object?>[]},
        'POST /Timetable/substitutions/dates': {'success': true, 'data': <Object?>[]},
      });

      final cfg = {
        ...fakeConfig,
        'bakalari_url': 'https://bakalari.test/login',
        'already_excused_file': '${tmp.path}/history.json',
        'use_strava': false,
        'go_back_weeks': 1,
        'go_forward_weeks': 0,
      };
      final app1 = Strakalari(configFile: '${tmp.path}/config.json', configData: cfg);
      app1.bakalariClient = BakalariClient(app1.configManager.data,
          logger: app1.writeLog, transport: server)
        ..outboxPageSize = 40;

      // Full refresh syncs all 105 excuses (exceeding old limit 100) and saves detail cache.
      await withClock(Clock.fixed(DateTime(2026, 11, 20, 10, 0)), () async {
        await runRefresh(app1, app1.configData, scope: 'bakalari');
      });
      expect(app1.lastOutboxSyncOk, isTrue);
      expect(server.calls('POST', '/next/komens.aspx'), hasLength(3));
      expect(server.calls('POST', '/Komens/GetMessageDataAsync'), hasLength(total));
      final history = app1.loadHistory().$1;
      expect(history, hasLength(90));
      final cache = loadDataCache();
      expect(cache[sentExcusesFromKey], '2026-08-20');
      expect((cache[outboxDetailsKey] as Map).length, total);

      // Fresh Strakalari instance seeds knownOutboxDetails from cache -> 0 detail calls.
      final app2 =
          Strakalari(configFile: '${tmp.path}/config.json', configData: cfg);
      app2.bakalariClient = BakalariClient(app2.configManager.data,
          logger: app2.writeLog, transport: server)
        ..outboxPageSize = 40;
      final added = await app2.syncWebExcusesToHistory();
      expect(added, 0);
      expect(app2.lastOutboxSyncOk, isTrue);
      expect(app2.bakalariClient!.knownOutboxDetails, hasLength(total));
      expect(server.calls('POST', '/Komens/GetMessageDataAsync'), hasLength(total));
    });

    test('pageTwoFailureBlocksAutoExcuseAndLeavesHistoryAndUnconfirmedUntouched',
        () async {
      var listCalls = 0;
      final server = FakeBakalari({
        'GET /next/komens.aspx': '<html><body><form id="formbaka">'
            '<input type="hidden" name="ctl00\$cphmain\$hfListType" id="hfListType" value="odeslane">'
            '<span id="cphmain_obdobiLabel">20.8.2026 - 31.8.2027</span>'
            '</form></body></html>',
        'POST /next/komens.aspx': (_) {
          listCalls++;
          if (listCalls == 1) {
            return dxReply(
                '<div class="komens-messages-wrapper">'
                '<table data-idmsg="501" data-msgtype="OMLUVENKA"></table>'
                '<table data-idmsg="502" data-msgtype="OMLUVENKA"></table>'
                '</div>');
          }
          return HttpResponseData(statusCode: 500, url: Uri.parse(fakeRoot));
        },
        'POST /Komens/GetMessageDataAsync': (_) => {
              'success': true,
              'error': null,
              'data': {
                'Kind': 'OMLUVENKA',
                'DateFrom': '03.09.2026',
                'DateTo': '03.09.2026',
                'TimeFrom': '',
                'TimeTo': '',
              },
            },
        'POST /Timetable/GetContentData': (FakeRequest req) {
          final payload = jsonDecode(utf8.decode(req.body)) as Map;
          final d = DateTime.tryParse('${payload['date'] ?? ''}') ??
              DateTime(2026, 11, 16);
          return weekContent([
            {
              'day': dmy(d),
              'teacher': 'T',
              'subjecttext': 'M',
              'time': '1 (8:00 - 8:45)',
              'absenceType': 'Absent',
              'absencetext': 'Absence',
            }
          ]);
        },
        'GET /Absence/Continuous':
            '<script>DatesInformations = ko.mapping.fromJS({"DefaultDateFrom":{"DefaultValue":"2026-09-01T00:00:00+02:00"},"DefaultDateTo":{"DefaultValue":"2026-09-15T00:00:00+02:00"}});</script>',
        'GET /Absence/Continuous/GetAbsenceBySubjects': [
          {'Name': 'Matematika', 'LessonCount': 10, 'Count': 1, 'Percent': 0.1},
        ],
        'POST /Teaching/Subjects': {'data': <Object?>[]},
        'POST /Timetable/substitutions/dates': {'success': true, 'data': <Object?>[]},
      });
      final histFile = '${tmp.path}/history.json';
      File(histFile).writeAsStringSync('[]');
      final sidecarEntry = unconfirmedEntry({
        'type': 'pure days',
        'starting_day': '15.11.2026',
        'ending_day': '15.11.2026',
      }, DateTime(2026, 11, 16, 10, 0));
      saveUnconfirmed(histFile, [sidecarEntry], utf8);

      final app = Strakalari(
        configFile: '${tmp.path}/config.json',
        configData: {
          ...fakeConfig,
          'bakalari_url': 'https://bakalari.test/login',
          'already_excused_file': histFile,
          'excuse_mode': 'auto',
          'use_strava': false,
          'go_back_weeks': 1,
          'go_forward_weeks': 0,
        },
      );
      app.bakalariClient = BakalariClient(app.configManager.data,
          logger: app.writeLog, transport: server)
        ..outboxPageSize = 2;

      final result = await withClock(
          Clock.fixed(DateTime(2026, 11, 20, 10, 0)),
          () => runRefresh(app, app.configData, scope: 'bakalari'));

      expect(result.bakalariFetched, isTrue);
      expect(server.calls('POST', '/next/komens.aspx'), hasLength(2));
      expect(app.lastOutboxSyncOk, isFalse);
      expect(result.errors.any((e) => e.$1 == 'auto_excuse'), isTrue);
      expect(result.excusesSent, 0);
      expect(File(histFile).readAsStringSync().trim(), '[]');
      expect(loadUnconfirmed(histFile, utf8), hasLength(1));
      expect(server.calls('GET', '/next/komens_zprava.aspx'), isEmpty);
      expect(server.calls('POST', '/next/komens_zprava.aspx'), isEmpty);
    });

    test('markupChangeDroppingAllExcusesKeepsUnconfirmedAndBlocksAutoSend',
        () async {
      final histFile = '${tmp.path}/history.json';
      File(histFile).writeAsStringSync('[]');
      final sidecarEntry = unconfirmedEntry({
        'type': 'pure days',
        'starting_day': '15.11.2026',
        'ending_day': '15.11.2026',
      }, DateTime(2026, 11, 16, 10, 0));
      saveUnconfirmed(histFile, [sidecarEntry], utf8);
      final cachedOutbox = {
        '501|0:2026-10-05T08:00:00': [
          {
            'type': 'pure days',
            'starting_day': '04.10.2026',
            'ending_day': '04.10.2026',
          }
        ],
      };
      saveDataCache({outboxDetailsKey: cachedOutbox});

      final server = FakeBakalari({
        'GET /next/komens.aspx': '<html><body><form id="formbaka">'
            '<input type="hidden" name="ctl00\$cphmain\$hfListType" id="hfListType" value="odeslane">'
            '<span id="cphmain_obdobiLabel">20.8.2026 - 31.8.2027</span>'
            '</form></body></html>',
        // Message rows exist, but data-msgtype changed so 0 excuses are parsed.
        'POST /next/komens.aspx': dxReply(
            '<div class="komens-messages-wrapper">'
            '<table data-idmsg="501" data-msgtype="EXCUSE_RENAMED"></table>'
            '<table data-idmsg="502" data-msgtype="OBECNA"></table>'
            '</div>'),
        'POST /Timetable/GetContentData': (FakeRequest req) {
          final payload = jsonDecode(utf8.decode(req.body)) as Map;
          final d = DateTime.tryParse('${payload['date'] ?? ''}') ??
              DateTime(2026, 11, 16);
          return weekContent([
            {
              'day': dmy(d),
              'teacher': 'T',
              'subjecttext': 'M',
              'time': '1 (8:00 - 8:45)',
              'absenceType': 'Absent',
              'absencetext': 'Absence',
            }
          ]);
        },
        'GET /Absence/Continuous':
            '<script>DatesInformations = ko.mapping.fromJS({"DefaultDateFrom":{"DefaultValue":"2026-09-01T00:00:00+02:00"},"DefaultDateTo":{"DefaultValue":"2026-09-15T00:00:00+02:00"}});</script>',
        'GET /Absence/Continuous/GetAbsenceBySubjects': [
          {'Name': 'Matematika', 'LessonCount': 10, 'Count': 1, 'Percent': 0.1},
        ],
        'POST /Teaching/Subjects': {'data': <Object?>[]},
        'POST /Timetable/substitutions/dates': {
          'success': true,
          'data': <Object?>[],
        },
      });

      final app = Strakalari(
        configFile: '${tmp.path}/config.json',
        configData: {
          ...fakeConfig,
          'bakalari_url': 'https://bakalari.test/login',
          'already_excused_file': histFile,
          'excuse_mode': 'auto',
          'use_strava': false,
          'go_back_weeks': 1,
          'go_forward_weeks': 0,
        },
      );
      app.bakalariClient = BakalariClient(app.configManager.data,
          logger: app.writeLog, transport: server);

      final result = await withClock(
          Clock.fixed(DateTime(2026, 11, 20, 10, 0)),
          () => runRefresh(app, app.configData, scope: 'bakalari'));

      expect(result.bakalariFetched, isTrue);
      expect(app.lastOutboxSyncOk, isFalse);
      expect(result.errors.any((e) => e.$1 == 'auto_excuse'), isTrue);
      expect(result.excusesSent, 0);
      expect(loadUnconfirmed(histFile, utf8), hasLength(1));
      expect(loadDataCache()[outboxDetailsKey], equals(cachedOutbox));
      expect(server.calls('POST', '/next/komens_zprava.aspx'), isEmpty);
    });

    test('outboxDetailCacheIgnoresOtherVersionsAndReadsAgain (R4 S4)', () async {
      final stale = {
        '501': [
          {
            'type': 'pure days',
            'starting_day': '01.09.2026',
            'ending_day': '01.09.2026',
          }
        ],
      };
      saveDataCache({
        'komens_outbox_details': stale,
        'komens_outbox_details_v0': stale,
      });
      final histFile = '${tmp.path}/history.json';
      File(histFile).writeAsStringSync('[]');
      final server = FakeBakalari({
        'GET /next/komens.aspx': '<html><body><form id="formbaka">'
            '<input type="hidden" name="ctl00\$cphmain\$hfListType" id="hfListType" value="odeslane">'
            '<span id="cphmain_obdobiLabel">20.8.2026 - 31.8.2027</span>'
            '</form></body></html>',
        'POST /next/komens.aspx': dxReply(
            '<div class="komens-messages-wrapper">'
            '<table data-idmsg="501" data-msgtype="OMLUVENKA"></table>'
            '</div>'),
        'POST /Komens/GetMessageDataAsync': (_) => {
              'success': true,
              'error': null,
              'data': {
                'Kind': 'OMLUVENKA',
                'DateFrom': '03.09.2026',
                'DateTo': '03.09.2026',
                'TimeFrom': '',
                'TimeTo': '',
              },
            },
      });
      final app = Strakalari(
        configFile: '${tmp.path}/config.json',
        configData: {
          ...fakeConfig,
          'bakalari_url': 'https://bakalari.test/login',
          'already_excused_file': histFile,
          'use_strava': false,
        },
      );
      app.bakalariClient = BakalariClient(app.configManager.data,
          logger: app.writeLog, transport: server);

      await app.syncWebExcusesToHistory();
      expect(app.lastOutboxSyncOk, isTrue);
      expect(server.calls('POST', '/Komens/GetMessageDataAsync'), hasLength(1));
      expect(app.loadHistory().$1, [
        {
          'type': 'pure days',
          'starting_day': '03.09.2026',
          'ending_day': '03.09.2026',
        }
      ]);
      expect(outboxDetailsKey, 'komens_outbox_details_v1');
    });

    test('positiveLimitNarrowsPendingWindowInsteadOfStopping (R4 Q1)', () async {
      final rows = [
        ('606', '0:2026-11-10T08:00:00', '09.11.2026'),
        ('605', '0:2026-11-05T08:00:00', '04.11.2026'),
        ('604', '0:2026-10-28T08:00:00', '27.10.2026'),
        ('603', '0:2026-10-20T08:00:00', '19.10.2026'),
        ('602', '0:2026-10-15T08:00:00', '14.10.2026'),
        ('601', '0:2026-09-10T08:00:00', '09.09.2026'),
      ];
      final html = [
        for (final r in rows)
          '<table class="message" data-idmsg="${r.$1}" data-sortdate="${r.$2}" data-msgtype="OMLUVENKA"></table>',
      ].join();
      final details = {
        for (final r in rows)
          r.$1: {
            'Kind': 'OMLUVENKA',
            'DateFrom': r.$3,
            'DateTo': r.$3,
            'TimeFrom': '',
            'TimeTo': '',
          }
      };

      final histFile = '${tmp.path}/history.json';
      File(histFile).writeAsStringSync('[]');
      final olderUnconfirmed = unconfirmedEntry({
        'type': 'pure days',
        'starting_day': '10.10.2026',
        'ending_day': '10.10.2026',
      }, DateTime(2026, 10, 10, 9, 0));
      saveUnconfirmed(histFile, [olderUnconfirmed], utf8);

      final server = FakeBakalari({
        'GET /next/komens.aspx': '<html><body><form id="formbaka">'
            '<input type="hidden" name="ctl00\$cphmain\$hfListType" id="hfListType" value="odeslane">'
            '<span id="cphmain_obdobiLabel">20.8.2026 - 31.8.2027</span>'
            '</form></body></html>',
        'POST /next/komens.aspx':
            dxReply('<div class="komens-messages-wrapper">$html</div>'),
        'POST /Komens/GetMessageDataAsync': (FakeRequest req) {
          final id = '${(jsonDecode(utf8.decode(req.body)) as Map)['idmsg']}';
          return {'success': true, 'error': null, 'data': details[id]!};
        },
      });
      final app = Strakalari(
        configFile: '${tmp.path}/config.json',
        configData: {
          ...fakeConfig,
          'bakalari_url': 'https://bakalari.test/login',
          'already_excused_file': histFile,
          'sent_excuses_limit': 5,
          'excuse_mode': 'auto',
          'excuse_delay_days': 2,
          'use_strava': false,
        },
      );
      app.bakalariClient = BakalariClient(app.configManager.data,
          logger: app.writeLog, transport: server)
        ..timetableData = {
          '10.10.2026': [absentLesson()],
          '22.10.2026': [absentLesson()],
        };

      await withClock(Clock.fixed(DateTime(2026, 11, 20, 10, 0)), () async {
        await app.syncWebExcusesToHistory();
        expect(app.lastOutboxSyncOk, isTrue);
        expect(server.calls('POST', '/Komens/GetMessageDataAsync'), hasLength(5));
        expect(app.sentExcusesFrom, DateTime(2026, 10, 15));
        expect(loadUnconfirmed(histFile, utf8), hasLength(1));

        final pending = app.pendingExcuses();
        expect(
          [for (final e in pending) e['starting_day']],
          ['22.10.2026'],
        );
      });
    });

    test('limitCutInsideADayKeepsThatDaysUnconfirmedSubmitBlocked (R4 S5)',
        () async {
      // Newest first. Limit 2 reads 603 and 602; 601 (sent 5.11. 09:00,
      // the app's own unconfirmed submit) is left out although 602 was
      // sent the same day.
      final rows = [
        ('603', '0:2026-11-10T10:00:00', '10.11.2026'),
        ('602', '0:2026-11-05T12:00:00', '04.11.2026'),
        ('601', '0:2026-11-05T09:00:00', '05.11.2026'),
      ];
      final html = [
        for (final r in rows)
          '<table class="message" data-idmsg="${r.$1}" data-sortdate="${r.$2}" data-msgtype="OMLUVENKA"></table>',
      ].join();
      final details = {
        for (final r in rows)
          r.$1: {
            'Kind': 'OMLUVENKA',
            'DateFrom': r.$3,
            'DateTo': r.$3,
            'TimeFrom': '',
            'TimeTo': '',
          }
      };
      final histFile = '${tmp.path}/history.json';
      File(histFile).writeAsStringSync('[]');
      saveUnconfirmed(histFile, [
        unconfirmedEntry({
          'type': 'pure days',
          'starting_day': '05.11.2026',
          'ending_day': '05.11.2026',
        }, DateTime(2026, 11, 5, 9, 0))
      ], utf8);
      final server = FakeBakalari({
        'GET /next/komens.aspx': '<html><body><form id="formbaka">'
            '<input type="hidden" name="ctl00\$cphmain\$hfListType" id="hfListType" value="odeslane">'
            '<span id="cphmain_obdobiLabel">20.8.2026 - 31.8.2027</span>'
            '</form></body></html>',
        'POST /next/komens.aspx':
            dxReply('<div class="komens-messages-wrapper">$html</div>'),
        'POST /Komens/GetMessageDataAsync': (FakeRequest req) {
          final id = '${(jsonDecode(utf8.decode(req.body)) as Map)['idmsg']}';
          return {'success': true, 'error': null, 'data': details[id]!};
        },
      });
      final app = Strakalari(
        configFile: '${tmp.path}/config.json',
        configData: {
          ...fakeConfig,
          'bakalari_url': 'https://bakalari.test/login',
          'already_excused_file': histFile,
          'sent_excuses_limit': 2,
          'excuse_mode': 'auto',
          'excuse_delay_days': 2,
          'use_strava': false,
        },
      );
      app.bakalariClient = BakalariClient(app.configManager.data,
          logger: app.writeLog, transport: server)
        ..timetableData = {
          '05.11.2026': [absentLesson()],
          '09.11.2026': [absentLesson()],
        };

      await withClock(Clock.fixed(DateTime(2026, 11, 20, 10, 0)), () async {
        await app.syncWebExcusesToHistory();
        expect(app.lastOutboxSyncOk, isTrue);
        expect(app.sentExcusesFrom, DateTime(2026, 11, 6));
        expect(loadUnconfirmed(histFile, utf8), [
          unconfirmedEntry({
            'type': 'pure days',
            'starting_day': '05.11.2026',
            'ending_day': '05.11.2026',
          }, DateTime(2026, 11, 5, 9, 0))
        ]);
        expect(
          [for (final e in app.pendingExcuses()) e['starting_day']],
          ['09.11.2026'],
        );
      });
    });
  });

  // -- strava_order_selected -----------------------------------------------------

  group('orderSelected', () {
    const day1 = '05.10.2099';
    const day2 = '06.10.2099';

    FakeStrava client(Map<String, bool> orderOk,
        {bool clickOnOrder = true}) {
      final c = FakeStrava()
        ..orderOk = orderOk
        ..clickOnOrder = clickOnOrder;
      c.foodDict.addAll({
        day1: {'a&1&0': 'A', 'a&2&0': 'B'},
        day2: {'b&1&0': 'C', 'b&2&0': 'D'},
      });
      c.orderedDict.addAll({day1: 'a&1&0', day2: 'b&1&0'});
      return c;
    }

    Strakalari app(FakeStrava c, [String mode = 'auto']) {
      final a = realApp(tmp, {'strava_order_mode': mode});
      a.stravaClient = c;
      return a;
    }

    test('failedDayWithoutClicksIsNotSuccess', () async {
      final c = client({'a&1&0': true}, clickOnOrder: false);
      final a = app(c);
      expect(await a.stravaOrderSelected({day1: 'a&1&0', day2: 'b&2&0'}),
          isFalse);
      // DAY1 already held the pick: web truth, reported even though
      // DAY2 failed.
      expect(a.lastOrderedDays, {day1});
    });

    test('failedRunReportsDaysSavedByImmediateFrontend', () async {
      final c = client({'a&2&0': true})..saveButton = false;
      final a = app(c);
      expect(await a.stravaOrderSelected({day1: 'a&2&0', day2: 'b&2&0'}),
          isFalse);
      expect(c.restoredDays, [day2]);
      expect(a.lastOrderedDays, {day1});
      expect(c.orderedDict[day1], 'a&2&0');
    });

    test('failedRunOnSaveButtonFrontendReportsNothingClicked', () async {
      final c = client({'a&2&0': true})..saveButton = true;
      final a = app(c);
      expect(await a.stravaOrderSelected({day1: 'a&2&0', day2: 'b&2&0'}),
          isFalse);
      expect(c.restoredDays, [day2]);
      expect(a.lastOrderedDays, isEmpty);
      expect(c.orderedDict[day1], 'a&1&0');
    });

    test('failedRunWithDefaultClientReportsNothingClicked', () async {
      final c = client({'a&2&0': true});
      final a = app(c);
      expect(await a.stravaOrderSelected({day1: 'a&2&0', day2: 'b&2&0'}),
          isFalse);
      expect(c.restoredDays, [day2]);
      expect(a.lastOrderedDays, isEmpty);
      expect(c.orderedDict[day1], 'a&1&0');
    });

    test('allFailedAfterClicksRestoresOriginals', () async {
      final c = client({});
      final a = app(c);
      expect(await a.stravaOrderSelected({day2: 'b&2&0'}), isFalse);
      expect(c.restoredDays, [day2]);
      expect(c.saved, isNull);
    });

    test('lostSelectionFailsAndRestores', () async {
      final c = client({'a&2&0': true, 'b&2&0': true})
        ..verifiedIds = {'a&2&0'};
      final a = app(c);
      expect(await a.stravaOrderSelected({day1: 'a&2&0', day2: 'b&2&0'}),
          isFalse);
      expect(c.restoredDays, [day2]);
      expect(c.saved, isNull);
    });

    test('mealNotOnMenuIsReportedButOthersPlaced', () async {
      final c = client({'a&2&0': true})..saveButton = true;
      final a = app(c);
      expect(await a.stravaOrderSelected({day1: 'a&2&0', day2: 'zzz&9&0'}),
          isFalse);
      expect(a.lastOrderedDays, {day1});
      expect(c.saved, ['a&2&0']);
    });

    test('fullSuccessSubmitsAndRecords', () async {
      final c = client({'a&2&0': true, 'b&2&0': true});
      final a = app(c);
      expect(await a.stravaOrderSelected({day1: 'a&2&0', day2: 'b&2&0'}),
          isTrue);
      expect(c.saved, ['a&2&0', 'b&2&0']);
      expect(c.orderedDict, {day1: 'a&2&0', day2: 'b&2&0'});
      expect(a.lastOrderedDays, {day1, day2});
    });
  });

  group('orderCutoffAndSubmit', () {
    test('orderingSkippedWithoutCutoff', () async {
      resolveLunchCutoffHook = (_) =>
          throw StateError('boom');
      final c = FakeStrava();
      c.foodDict.addAll({
        '20.09.2030': {'m1': 'A'}
      });
      final a = realApp(tmp);
      a.stravaClient = c;
      expect(
          await a.stravaOrderSelected({'20.09.2030': 'm1'}), isFalse);
      expect(c.orderCalls, 0);
    });

    test('partialOrderIsNotSuccess', () async {
      final c = FakeStrava()..orderOk = {'m1': true};
      c.foodDict.addAll({
        'd1': {'m1': 'A'},
        'd2': {'m2': 'B'},
      });
      final a = realApp(tmp, {'strava_order_mode': 'confirm'});
      a.stravaClient = c;
      expect(
          await a.stravaOrderSelected({'d1': 'm1', 'd2': 'm2'}), isFalse);
    });

    test('successSubmits', () async {
      final c = FakeStrava()
        ..orderScript = [true]
        ..saveButton = true;
      c.foodDict.addAll({
        '01.01.2030': {'m1': 'A'},
        '02.01.2030': {'m2': 'B'},
      });
      final a = realApp(tmp, {'strava_order_mode': 'confirm'});
      a.stravaClient = c;
      expect(await a.stravaOrderSelected({'01.01.2030': 'm1'}), isTrue);
      expect(c.saved, ['m1']);
    });

    test('failedDayAbortsSubmit', () async {
      final c = FakeStrava()
        ..orderScript = [true, false]
        ..saveButton = true;
      c.foodDict.addAll({
        '01.01.2030': {'m1': 'A'},
        '02.01.2030': {'m2': 'B'},
      });
      final a = realApp(tmp, {'strava_order_mode': 'confirm'});
      a.stravaClient = c;
      expect(
          await a.stravaOrderSelected(
              {'01.01.2030': 'm1', '02.01.2030': 'm2'}),
          isFalse);
      expect(c.saved, isNull);
    });

    test('closedDayIsSkipped', () async {
      final c = FakeStrava()
        ..orderScript = [true]
        ..saveButton = true;
      c.foodDict.addAll({
        '01.01.2030': {'m1': 'A'},
        '01.01.2020': {'m0': 'X'},
      });
      final a = realApp(tmp, {'strava_order_mode': 'confirm'});
      a.stravaClient = c;
      expect(await a.stravaOrderSelected({'01.01.2020': 'm0'}), isFalse);
      expect(c.saved, isNull);
    });
  });

  group('lowBalanceOrdering', () {
    Map<String, Map<String, String>> menu(
        String day1, String day2, String day3) {
      return {
        day1: {'a&1&0': 'Guláš', 'a&2&0': 'Kuře', 'a&-1&0': 'x'},
        day2: {'b&1&0': 'Řízek', 'b&2&0': 'Rizoto', 'b&-1&0': 'x'},
        day3: {'c&1&0': 'Polévka', 'c&2&0': 'Těstoviny', 'c&-1&0': 'x'},
      };
    }

    List<String> futureDays(int count) {
      final start = dateOnly(clock.now()).add(const Duration(days: 30));
      return [
        for (var i = 0; i < count; i++) dmy(start.add(Duration(days: i)))
      ];
    }

    Strakalari app(BrokeStrava c) {
      final a = realApp(tmp, {'strava_order_mode': 'auto'});
      a.stravaClient = c;
      return a;
    }

    test('orderingStopsAtLowBalance', () async {
      final days = futureDays(3);
      final c = BrokeStrava(menu(days[0], days[1], days[2]));
      final a = app(c);
      expect(
          await a.stravaOrderSelected({
            days[0]: 'a&1&0',
            days[1]: 'b&1&0',
            days[2]: 'c&1&0',
          }),
          isFalse);
      expect(a.lastOrderLowBalance, isTrue);
      expect(a.lastUnfundedDays, [days[1], days[2]]);
      expect(a.lastOrderedDays, {days[0]});
    });

    test('cancellationsGoFirstAndStillWorkWhenBroke', () async {
      final days = futureDays(2);
      final c = BrokeStrava(menu(days[0], days[1], days[0]));
      final a = app(c);
      await a.stravaOrderSelected({days[0]: 'a&1&0', days[1]: 'b&-1&0'});
      expect(c.ordered.first, 'b&-1&0');
    });

    test('cancellationsBeforeOrdersPreservesRelativeOrderOver32Days', () async {
      final days = futureDays(36);
      final c = FakeStrava()
        ..clickOnOrder = true
        ..saveButton = true
        ..verifiedIds = {
          for (var i = 0; i < days.length; i++)
            if (i.isEven) 'm$i&1&0',
        };
      for (var i = 0; i < days.length; i++) {
        c.foodDict[days[i]] = {
          'm$i&1&0': 'Meal $i',
          'm$i&-1&0': 'x',
        };
        c.orderOk['m$i&1&0'] = true;
        c.orderOk['m$i&-1&0'] = true;
      }
      final a = realApp(tmp, {'strava_order_mode': 'auto'});
      a.stravaClient = c;
      final orders = <String, String>{
        for (var i = 0; i < days.length; i++)
          days[i]: i.isOdd ? 'm$i&-1&0' : 'm$i&1&0',
      };
      expect(await a.stravaOrderSelected(orders), isTrue);
      final expected = <String>[
        for (var i = 0; i < days.length; i++)
          if (i.isOdd) 'm$i&-1&0',
        for (var i = 0; i < days.length; i++)
          if (i.isEven) 'm$i&1&0',
      ];
      expect(c.saved, expected);
    });
  });

  group('autoExcuse', () {
    Map<String, Object?> day(String d, int first, int last,
            [String kind = 'days and hours']) =>
        {
          'type': kind,
          'starting_day': d,
          'ending_day': d,
          'starting_lesson': first,
          'ending_lesson': last,
        };

    (Strakalari, FakeBak) app() {
      final client = FakeBak();
      final a = realApp(tmp, {
        'already_excused_file': '${tmp.path}/history.json',
      });
      a.bakalariClient = client;
      return (a, client);
    }

    test('excuseOutcomesAreRecorded', () async {
      final (a, client) = app();
      final excuse = day('21.09.2026', 3, 3);
      expect(await a.sendExcuse(Map<String, Object?>.of(excuse), 'x',
          source: 'auto'), 'sent');
      expect(
          await a.sendExcuse(Map<String, Object?>.of(excuse), 'x'),
          'covered');
      client.executeResult = false;
      expect(await a.sendExcuse(day('22.09.2026', 1, 1), 'x'),
          'failed');
      final items = audit.recent();
      expect(items.map((i) => i['outcome']).toList(),
          ['failed', 'covered', 'sent']);
      expect(items.last['source'], 'auto');
      // Only dates/lessons are stored — never the excuse wording.
      expect(items.every((i) => 'x' != i['summary']), isTrue);
    });

    test('autoExcuseCountsFailures', () async {
      final (_, client) = app();
      client.executeResult = false;
      client.timetableData = {
        dmy(clock.now().subtract(const Duration(days: 1))): [
          {
            'teacher': 'T',
            'subject': 'M',
            'time': '1 (8:00)',
            'absenceType': 'absent',
          },
        ]
      };
      final app2 = _TextApp(
          configFile: '${tmp.path}/config.json',
          configData: {'excuse_mode': 'auto', 'excuse_delay_days': 0});
      app2.bakalariClient = client;
      expect(await app2.excusePending(), 0);
      expect(app2.lastExcuseFailures, 1);
    });

    test('coveredExcuseIsNotResent', () async {
      final (a, client) = app();
      File('${tmp.path}/history.json').writeAsStringSync(jsonEncode([
        {
          'type': 'pure days',
          'starting_day': '07.09.2026',
          'ending_day': '11.09.2026',
        }
      ]));
      expect(
          await a.excuseSingle({
            'type': 'pure days',
            'starting_day': '08.09.2026',
            'ending_day': '08.09.2026',
          }),
          isTrue);
      expect(client.executeCalls, 0);
    });

    test('historyWriteFailureAfterConfirmedSubmitBlocksResendViaSidecar',
        () async {
      final histFile = '${tmp.path}/history.json';
      final client = FakeBak();
      final a = realApp(tmp, {
        'already_excused_file': histFile,
      })
        ..bakalariClient = client;
      // Block atomicWriteJson(histFile, ...) after executeExcuse succeeds by
      // placing a directory at the target file path.
      client.onExecute = () {
        Directory(histFile).createSync();
      };
      final excuse = day('21.09.2026', 3, 3);
      expect(
        await a.sendExcuse(Map<String, Object?>.of(excuse), 'x'),
        'sent',
      );
      expect(client.executeCalls, 1);
      expect(loadUnconfirmed(histFile, utf8), hasLength(1));

      // Remove the blocking directory so the next send can read history again.
      Directory(histFile).deleteSync();
      client.onExecute = null;

      expect(
        await a.sendExcuse(Map<String, Object?>.of(excuse), 'x'),
        'skipped',
      );
      expect(client.executeCalls, 1);
    });
  });

  group('concurrentSends', () {
    test('concurrentSendsSubmitOnce', () async {
      final client = FakeBak()
        ..executeDelay = const Duration(milliseconds: 200);
      final a = realApp(tmp, {
        'excuse_mode': 'auto',
        'already_excused_file': '${tmp.path}/history.json',
      });
      a.bakalariClient = client;
      final excuse = {
        'type': 'days and hours',
        'starting_day': '21.09.2026',
        'ending_day': '21.09.2026',
        'starting_lesson': 3,
        'ending_lesson': 3,
      };
      final results = await Future.wait([
        a.sendExcuse(Map<String, Object?>.of(excuse), 'x'),
        a.sendExcuse(Map<String, Object?>.of(excuse), 'x'),
      ]);
      expect(results..sort(), ['covered', 'sent']);
      expect(client.executeCalls, 1);
    });

    test('automationFiltersExampleFallback', () async {
      final histExample = File('${tmp.path}/hist.example.json')
        ..writeAsStringSync(jsonEncode([
          {
            'type': 'pure days',
            'starting_day': 'VAS_DEMO_DEN',
            'ending_day': 'VAS_DEMO_DEN'
          },
          {
            'type': 'pure days',
            'starting_day': '01.09.2026',
            'ending_day': '02.09.2026'
          },
          'junk',
          {'no': 'days'},
        ]));
      expect(histExample.existsSync(), isTrue);
      final a = realApp(tmp, {
        'already_excused_file': '${tmp.path}/hist.json',
      });
      final (history, _) = a.loadHistory();
      expect(history, isNotEmpty);
      for (final item in history) {
        expect(item, isA<Map<String, Object?>>());
        expect('$item', isNot(contains('VAS_DEMO')));
      }
      expect(history.any((h) => h['starting_day'] == '01.09.2026'),
          isTrue);
    });
  });

  group('configBehavior', () {
    test('plaintextOverrideEncrypts', () async {
      final app = realApp(
          tmp, {'bakalari_password': 'tajneheslo123'});
      try {
        final stored = app.configManager.data['bakalari_password'];
        expect(app.configManager.data['bakalari_password_encrypted'],
            isTrue);
        expect(decryptStrict('$stored'), 'tajneheslo123');
      } finally {
        app.close();
      }
    });

    test('integerStravaIdHandling', () {
      final app = realApp(tmp,
          {'strava_canteen_id': 9876, 'use_strava': false});
      try {
        expect(app.stravaId, '9876');
        expect(app.stravaId, isA<String>());
      } finally {
        app.close();
      }
    });

    test('partialConfigWithoutUseStravaStaysEnabled', () {
      final app = Strakalari(
          configFile: '${tmp.path}/config.json',
          configData: {'bakalari_url': 'https://example.test'});
      try {
        expect(app.stravaEnable, isTrue);
        expect(app.stravaClient!.stravaEnable, isTrue);
      } finally {
        app.close();
      }
    });
  });

  group('dataSafety', () {
    test('missingFileReturnsEmpty', () {
      expect(quarantineCorruptFile('${tmp.path}/nope.json'), '');
    });

    test('corruptFilePreserved', () {
      final target = File('${tmp.path}/data.json')
        ..writeAsStringSync('{broken');
      final backup = quarantineCorruptFile(target.path);
      expect(backup, isNotEmpty);
      expect(File(backup).existsSync(), isTrue);
      expect(target.existsSync(), isFalse);
      expect(File(backup).readAsStringSync(), '{broken');
    });

    test('corruptHistoryBackedUp', () {
      final bad = File('${tmp.path}/already_excused_lessons.json')
        ..writeAsStringSync('{oops');
      final app = realApp(tmp, {'already_excused_file': bad.path});
      final (history, path) = app.loadHistory();
      expect(history, isEmpty);
      expect(path, bad.path);
      expect(bad.existsSync(), isFalse);
      final backups = Directory(tmp.path)
          .listSync()
          .where((e) => e.path.contains('.corrupt-'))
          .toList();
      expect(backups, hasLength(1));
      expect((backups.first as File).readAsStringSync(), '{oops');
    });

    test('corruptBlacklistDisablesAutoOrder', () {
      final bad = File('${tmp.path}/strava_blacklist.json')
        ..writeAsStringSync('["unclosed');
      final logs = <String>[];
      final client = StravaClient({
        'strava_order_mode': 'auto',
        'use_strava': true,
        'strava_blacklist': bad.path,
      }, logger: logs.add);
      try {
        expect(client.blacklistBroken, isTrue);
        expect(logs.any((m) => m.toLowerCase().contains('blacklist')),
            isTrue);
        expect(bad.existsSync(), isFalse);
        expect(
            Directory(tmp.path)
                .listSync()
                .where((e) => e.path.contains('.corrupt-'))
                .isNotEmpty,
            isTrue);
      } finally {
        client.close();
      }
    });

    test('writeLogLinesAreTimestamped', () {
      final app = realApp(tmp, {'log_file': '${tmp.path}/log.txt'});
      app.writeLog('hello');
      // Python reads in text mode (CRLF -> LF); normalize the same way.
      final text = File('${tmp.path}/log.txt')
          .readAsStringSync()
          .replaceAll('\r\n', '\n');
      expect(
          text,
          matches(RegExp(
              r'^\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\] hello\n')));
    });

    test('failedLogRotationStillAppendsTheLine', () {
      final logPath = '${tmp.path}/log.txt';
      // Past the 2 MB rotation size, and `log.txt.old` is a folder, so the
      // rename of the log fails (another program holding it open does the
      // same on Windows). The line must still be appended.
      File(logPath).writeAsStringSync('x' * (2 * 1024 * 1024 + 1));
      Directory('$logPath.old').createSync();
      final app = realApp(tmp, {'log_file': logPath});
      app.writeLog('after failed rotation');
      expect(File(logPath).readAsStringSync(),
          contains('after failed rotation'));
    });

    test('excuseLogLinesUsePythonMapRepr', () async {
      final logPath = '${tmp.path}/log.txt';
      final client = FakeBak();
      final app = realApp(tmp, {
        'log_file': logPath,
      })
        ..bakalariClient = client;
      await app.sendExcuse({
        'type': 'days and hours',
        'starting_day': '05.10.2099',
        'starting_lesson': 3,
      }, 'x');
      final logText = File(logPath).readAsStringSync();
      expect(
        logText,
        contains(
            "{'type': 'days and hours', 'starting_day': '05.10.2099', 'starting_lesson': 3}"),
      );
    });
  });
}
