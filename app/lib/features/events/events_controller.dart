// Plán akcí screen state: the school's events from today to the end of
// the school year, the student's own or all of them. The work with
// Bakaláři goes through [EventsSource], so tests need no server.
import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:strakalari_core/strakalari_core.dart' as core;

import '../../l10n/strings.dart';

/// What the events screen asks Bakaláři. Returns null when another refresh
/// or submit holds the session, and throws on failure.
abstract class EventsSource {
  Future<List<core.SchoolEvent>?> load({
    required DateTime from,
    required DateTime to,
    required bool onlyMine,
  });
}

/// The day after the school year that [today] falls in ends (1 September).
DateTime schoolYearEnd(DateTime today) => core.schoolYearOf(today).$2;

/// A stable key of [e] for expanding it in the list.
String eventKey(core.SchoolEvent e) =>
    '${e.id}|${e.start.toIso8601String()}|${e.kind.name}|${e.name}';

/// [events] by day, each under its first day (one already running, under
/// [today]).
List<(DateTime, List<core.SchoolEvent>)> eventDays(
    List<core.SchoolEvent> events, DateTime today) {
  today = DateTime(today.year, today.month, today.day);
  final days = <DateTime, List<core.SchoolEvent>>{};
  for (final e in events) {
    if (e.lastDay.isBefore(today)) continue;
    final day = e.firstDay.isBefore(today) ? today : e.firstDay;
    days.putIfAbsent(day, () => []).add(e);
  }
  final keys = days.keys.toList()..sort();
  return [for (final day in keys) (day, days[day]!)];
}

class EventsController extends ChangeNotifier {
  final EventsSource source;

  /// The refresh's copy of the student's events, shown until they load.
  final List<core.SchoolEvent>? cachedMine;
  EventsController(this.source, {this.cachedMine});

  /// The student's own events (and holidays), or every event.
  bool onlyMine = true;

  final Map<bool, List<core.SchoolEvent>> _lists = {};
  final Set<bool> _loading = {};
  final Map<bool, String> _errors = {};

  /// The expanded event ([eventKey]), null when none is.
  String? expanded;

  List<core.SchoolEvent>? get events {
    final loaded = _lists[onlyMine];
    final cached = cachedMine;
    if (loaded != null || !onlyMine || cached == null) return loaded;
    final now = clock.now();
    final today = DateTime(now.year, now.month, now.day);
    return [
      for (final e in cached)
        if (!e.lastDay.isBefore(today)) e,
    ];
  }
  bool get loading => _loading.contains(onlyMine);
  String get error => _errors[onlyMine] ?? '';

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  /// Loads the shown list when it has not been loaded yet.
  Future<void> ensureLoaded() async {
    if (_lists[onlyMine] == null && !loading && error.isEmpty) await load();
  }

  Future<void> setOnlyMine(bool mine) async {
    if (onlyMine == mine) return;
    onlyMine = mine;
    expanded = null;
    _emit();
    await ensureLoaded();
  }

  /// Loads (again) the shown list.
  Future<void> load() async {
    final mine = onlyMine;
    if (_loading.contains(mine)) return;
    _loading.add(mine);
    _errors.remove(mine);
    _emit();
    try {
      final now = clock.now();
      final today = DateTime(now.year, now.month, now.day);
      final list = await source.load(
          from: today, to: schoolYearEnd(today), onlyMine: mine);
      if (list == null) {
        _errors[mine] = Strings.get('session_busy');
      } else {
        _lists[mine] = [
          for (final e in list)
            if (!e.lastDay.isBefore(today)) e,
        ];
      }
    } catch (e) {
      _errors[mine] = Strings.get('events_load_failed');
      debugPrint('Warning: Plán akcí failed: $e');
    } finally {
      _loading.remove(mine);
      _emit();
    }
  }

  void toggle(core.SchoolEvent e) {
    final key = eventKey(e);
    expanded = expanded == key ? null : key;
    _emit();
  }
}
