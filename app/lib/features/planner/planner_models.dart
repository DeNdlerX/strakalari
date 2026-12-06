part of 'planner_view.dart';

/// Impact preview row for one subject (port of core planner ImpactRow).
class ImpactRowData {
  final String name;
  final double cost;
  final double freeAfter;
  final double projectedAfter;
  final String level; // ok | reserve | over

  const ImpactRowData({
    required this.name,
    required this.cost,
    required this.freeAfter,
    required this.projectedAfter,
    required this.level,
  });
}

/// One term of an impact preview: (term label, rows).
class ImpactTerm {
  final String label;
  final List<ImpactRowData> rows;

  const ImpactTerm(this.label, this.rows);
}

/// One per-subject budget bar (port of core planner budget rows).
class BudgetRowData {
  final String name;
  final double missed;
  final double planned;
  final double free;
  final double buffer;
  final double schoolCap;
  final double schoolLeft;
  final double projectedPct;
  final double limitPct;
  final String status; // ok | tight | reserve | over

  /// Lessons still ahead until the term closes (null = unknown).
  final double? future;

  /// 2 = the subject is taught only in double lessons.
  final int block;

  const BudgetRowData({
    required this.name,
    required this.missed,
    required this.planned,
    required this.free,
    required this.buffer,
    required this.schoolCap,
    required this.schoolLeft,
    required this.projectedPct,
    required this.limitPct,
    required this.status,
    this.future,
    this.block = 1,
  });
}

/// One recommended / overview day.
class DayOptionData {
  final DateTime day;
  final int lessonsCount;
  final double cost;
  final double budgetHours;
  final List<String>
  tags; // bridge | long_weekend | light | free | final_week | late_week
  final int streak;
  final bool feasible;
  final Map<String, String> blockedNames;
  final List<String> blockedBy;
  final List<String> lessons;
  final bool finalWeek;
  final bool lateWeek;

  const DayOptionData({
    required this.day,
    this.lessonsCount = 0,
    this.cost = 0,
    this.budgetHours = 0,
    this.tags = const [],
    this.streak = 0,
    this.feasible = true,
    this.blockedNames = const {},
    this.blockedBy = const [],
    this.lessons = const [],
    this.finalWeek = false,
    this.lateWeek = false,
  });
}

/// One planned entry row with its computed cost.
class PlannedRowData {
  final Map<String, dynamic> entry;
  final List<DateTime> days;
  final int costHours;
  final bool over;
  final bool reserve;

  /// Sum of the per-subject hours it costs (Python `sum(row.cost.values())`).
  final int costSum;

  /// Display names of the subjects past the limit / eating the buffer.
  final List<String> overNames;
  final List<String> reserveNames;

  const PlannedRowData({
    required this.entry,
    required this.days,
    this.costHours = 0,
    this.over = false,
    this.reserve = false,
    this.costSum = 0,
    this.overNames = const [],
    this.reserveNames = const [],
  });
}

/// One semester of the year plan.
class TermPlanData {
  final String key;
  final DateTime start;
  final DateTime close;
  final int capacity;
  final Set<DateTime> plannedDates;
  final List<DateTime> remainingDays;
  final List<String> fastPace;
  final TightestData? tightest;
  final List<BudgetRowData> budgets;
  final List<DayOptionData> recommended;
  final Map<DateTime, DayOptionData> options;
  final List<PlannedRowData> planned;
  final bool hasData;
  final bool active;

  const TermPlanData({
    required this.key,
    required this.start,
    required this.close,
    this.capacity = 0,
    this.plannedDates = const {},
    this.remainingDays = const [],
    this.fastPace = const [],
    this.tightest,
    this.budgets = const [],
    this.recommended = const [],
    this.options = const {},
    this.planned = const [],
    this.hasData = false,
    this.active = false,
  });
}

class TightestData {
  final String name;
  final double free;
  final String status;

  const TightestData({
    required this.name,
    required this.free,
    required this.status,
  });
}

/// Whole-year plan (core-backed later; tests hand-build it).
class YearPlanData {
  final DateTime today;
  final DateTime firstDay;
  final Set<DateTime> holidays;
  final Map<DateTime, String> freeLabels;
  final List<TermPlanData> terms;
  final int Function(DateTime day) lessonsOn;

  const YearPlanData({
    required this.today,
    required this.firstDay,
    this.holidays = const {},
    this.freeLabels = const {},
    this.terms = const [],
    required this.lessonsOn,
  });

  TermPlanData? term(String? key) {
    for (final t in terms) {
      if (t.key == key) return t;
    }
    return null;
  }

  TermPlanData? get defaultTerm {
    for (final t in terms) {
      if (t.active) return t;
    }
    return terms.isEmpty ? null : terms.first;
  }
}

/// One lesson slot in the planner calendar / day dialog.
class PickerSlot {
  final int? period;
  final String subject;
  final String detail;
  final bool taught;
  final bool past;
  final bool planned;
  final bool changed;

  const PickerSlot({
    this.period,
    this.subject = '?',
    this.detail = '',
    this.taught = true,
    this.past = false,
    this.planned = false,
    this.changed = false,
  });

  bool get pickable => taught && period != null && !past && !planned;
}

