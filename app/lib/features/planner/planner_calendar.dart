part of 'planner_view.dart';

/// One-month-at-a-time interactive planner calendar.
///
/// Replaces both the multi-month semester strip and the separate custom picker
/// dialog: shows past days greyed and non-tappable, resolves each cell from its
/// owning term (S2), computes one month slot map (S7, today always live S11),
/// handles fully and partly planned days from M2 slots (M1), and supports both
/// single-day tap and *Vybrat více dní* multi-day selection.
class PlannerMonthCalendar extends StatefulWidget {
  final PlannerController controller;
  final YearPlanData? plan;
  final TermPlanData? term;
  final bool stravaOn;
  final List<PickerSlot> Function(DateTime day)? lessonsFor;
  final Map<DateTime, List<PickerSlot>> Function(DateTime month)? monthSlotsFor;
  final Set<DateTime> freeDays;
  final List<ImpactTerm> Function(Map<String, dynamic> entry)? impactOf;
  final List<ImpactTerm> Function(List<Map<String, dynamic>> entries)?
  impactOfEntries;
  final DateTime? initialMonth;
  final DateTime? firstMonth;
  final DateTime? lastMonth;

  const PlannerMonthCalendar({
    super.key,
    required this.controller,
    this.plan,
    this.term,
    this.stravaOn = false,
    this.lessonsFor,
    this.monthSlotsFor,
    this.freeDays = const {},
    this.impactOf,
    this.impactOfEntries,
    this.initialMonth,
    this.firstMonth,
    this.lastMonth,
  });

  @override
  State<PlannerMonthCalendar> createState() => _PlannerMonthCalendarState();
}

class _PlannerMonthCalendarState extends State<PlannerMonthCalendar> {
  late DateTime _month;
  bool _multiMode = false;
  final Set<DateTime> _selectedDays = {};
  final Map<DateTime, List<PickerSlot>> _selectedSlots = {};

  DateTime get _today => _d(widget.plan?.today ?? clock.now());

  DateTime? _firstMonthBound() {
    if (widget.firstMonth != null) return _m(widget.firstMonth!);
    final t = widget.term;
    if (t == null) return null;
    final schoolYear = t.start.month >= 8 ? t.start.year : t.start.year - 1;
    return DateTime(schoolYear, 9, 1);
  }

  DateTime? _lastMonthBound() {
    if (widget.lastMonth != null) return _m(widget.lastMonth!);
    final t = widget.term;
    if (t == null) return null;
    return _m(t.close);
  }

  DateTime _clampMonth(DateTime target, DateTime? minM, DateTime? maxM) {
    var out = _m(target);
    if (minM != null && out.isBefore(minM)) out = minM;
    if (maxM != null && out.isAfter(maxM)) out = maxM;
    return out;
  }

  @override
  void initState() {
    super.initState();
    final t = widget.term;
    if (widget.initialMonth != null) {
      _month = _m(widget.initialMonth!);
    } else if (t != null) {
      _month = _clampMonth(_m(_today), _m(t.start), _m(t.close));
    } else {
      _month = _m(_today);
    }
  }

  @override
  void didUpdateWidget(covariant PlannerMonthCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.term?.key != widget.term?.key && widget.term != null) {
      final t = widget.term!;
      _month = _clampMonth(_month, _m(t.start), _m(t.close));
      _selectedDays.clear();
      _selectedSlots.clear();
    }
  }

  TermPlanData? _owningTerm(DateTime day) {
    final p = widget.plan;
    if (p != null) {
      for (final t in p.terms) {
        if (!day.isBefore(_d(t.start)) && !day.isAfter(_d(t.close))) {
          return t;
        }
      }
    }
    final t = widget.term;
    if (t != null && !day.isBefore(_d(t.start)) && !day.isAfter(_d(t.close))) {
      return t;
    }
    return null;
  }

  DateTime? _earliestTermStart() {
    final p = widget.plan;
    if (p != null && p.terms.isNotEmpty) {
      var minStart = _d(p.terms.first.start);
      for (final t in p.terms.skip(1)) {
        final s = _d(t.start);
        if (s.isBefore(minStart)) minStart = s;
      }
      return minStart;
    }
    return widget.term != null ? _d(widget.term!.start) : null;
  }

  Map<DateTime, List<PickerSlot>>? _buildMonthSlots() {
    if (widget.monthSlotsFor != null) {
      return widget.monthSlotsFor!(_month);
    }
    if (widget.lessonsFor == null) return null;
    final out = <DateTime, List<PickerSlot>>{};
    var d = DateTime(_month.year, _month.month, 1);
    final end = monthAdd(_month, 1);
    while (d.isBefore(end)) {
      if (d.weekday <= DateTime.friday) {
        try {
          out[d] = widget.lessonsFor!(d);
        } catch (_) {
          out[d] = const [];
        }
      }
      d = core.addDays(d, 1);
    }
    return out;
  }

  void _toggleMultiDay(DateTime day, List<PickerSlot>? slots) {
    setState(() {
      if (_selectedDays.contains(day)) {
        _selectedDays.remove(day);
        _selectedSlots.remove(day);
      } else {
        _selectedDays.add(day);
        if (slots != null) {
          _selectedSlots[day] = slots;
        }
      }
    });
  }

  List<PickerSlot>? _slotsFor(
    DateTime day,
    Map<DateTime, List<PickerSlot>>? monthSlots,
  ) {
    if (monthSlots != null && monthSlots.containsKey(day)) {
      return monthSlots[day];
    }
    if (widget.monthSlotsFor != null) {
      return widget.monthSlotsFor!(DateTime(day.year, day.month, 1))[day];
    }
    if (widget.lessonsFor != null) {
      try {
        return widget.lessonsFor!(day);
      } catch (_) {
        return const [];
      }
    }
    return _selectedSlots[day];
  }

  Map<DateTime, Set<int>> _pickedPeriodsForSelected(
    Map<DateTime, List<PickerSlot>>? monthSlots,
  ) {
    final picked = <DateTime, Set<int>>{};
    final effectiveFree = {...widget.freeDays, ...?widget.plan?.holidays};
    final earliestStart = _earliestTermStart();
    final maxClose = widget.term != null ? _d(widget.term!.close) : null;
    final sorted = _selectedDays.toList()..sort();
    for (final day in sorted) {
      final outOfRange =
          (maxClose != null && day.isAfter(maxClose)) ||
          (earliestStart != null && day.isBefore(earliestStart));
      if (outOfRange || effectiveFree.contains(day)) continue;
      if (widget.plan != null && day.isBefore(_d(widget.plan!.firstDay))) {
        continue;
      }
      final slots = _slotsFor(day, monthSlots);
      if (slots != null) {
        final p = {for (final s in slots) if (s.pickable) s.period!};
        if (p.isNotEmpty) picked[day] = p;
      } else {
        final cellTerm = _owningTerm(day);
        final isFullyPlanned = cellTerm?.plannedDates.contains(day) ?? false;
        if (!isFullyPlanned && cellTerm?.options[day] != null) {
          picked[day] = {1};
        }
      }
    }
    return picked;
  }

  Map<DateTime, Set<int>> _taughtPeriodsForSelected(
    Map<DateTime, List<PickerSlot>>? monthSlots,
  ) {
    final lessons = <DateTime, Set<int>>{};
    final sorted = _selectedDays.toList()..sort();
    for (final day in sorted) {
      final slots = _slotsFor(day, monthSlots);
      if (slots != null) {
        final t = {
          for (final s in slots)
            if (s.taught && s.period != null) s.period!,
        };
        if (t.isNotEmpty) lessons[day] = t;
      } else {
        lessons[day] = {1};
      }
    }
    return lessons;
  }

  List<Map<String, dynamic>> _prospectiveMultiEntries(
    Map<DateTime, List<PickerSlot>>? monthSlots,
  ) {
    final picked = _pickedPeriodsForSelected(monthSlots);
    if (picked.isEmpty) return const [];
    final lessons = _taughtPeriodsForSelected(monthSlots);
    return core
        .entriesForSelection(
          picked: picked,
          lessons: lessons,
          template: '',
          cancelLunch: false,
        )
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  int _totalMultiHours(
    Map<DateTime, List<PickerSlot>>? monthSlots,
    List<DateTime> days,
  ) {
    var total = 0;
    for (final day in days) {
      final slots = _slotsFor(day, monthSlots);
      if (slots != null) {
        total += slots.where((s) => s.pickable).length;
      } else {
        final cellTerm = _owningTerm(day);
        final opt = cellTerm?.options[day];
        if (opt != null) {
          total += opt.budgetHours.round();
        } else if (widget.plan != null) {
          total += widget.plan!.lessonsOn(day);
        }
      }
    }
    return total;
  }

  String _monthHeaderLabel() {
    final names = Strings.get('pick_months').split(',');
    if (_month.month >= 1 && _month.month <= names.length) {
      return '${names[_month.month - 1]} ${_month.year}';
    }
    return '${_month.month}/${_month.year}';
  }

  String _cellTip(
    DateTime day,
    String label,
    DayOptionData? option, {
    required bool isFree,
    required bool isFullyPlanned,
    required bool isPartlyPlanned,
    required int remainingPickable,
    required bool past,
    required bool recommended,
  }) {
    final p = widget.plan;
    if (isFree) {
      final free = p?.freeLabels[day];
      return '$label · ${free == null || free.isEmpty ? Strings.get('cal_tip_free') : free}';
    }
    if (isFullyPlanned) return '$label · ${Strings.get('cal_tip_planned')}';
    if (isPartlyPlanned) {
      return '$label · ${Strings.get('cal_tip_planned')} · ${w.lessonsText(remainingPickable)}';
    }
    if (past) return '$label · ${Strings.get('cal_tip_past')}';
    if (option == null) {
      final n = p?.lessonsOn(day) ?? 0;
      return n > 0 ? '$label · ${w.lessonsText(n)}' : label;
    }
    if (!option.feasible) {
      final names = [
        for (final c in option.blockedBy) option.blockedNames[c] ?? c,
      ]..sort();
      return '$label · ${_costText(option)}\n${Strings.format('cal_tip_blocked', {'subjects': names.join(', ')})}';
    }
    final key = recommended ? 'cal_tip_recommended' : 'cal_tip_fits';
    return '$label · ${_costText(option)}\n${Strings.format(key, {'h': option.budgetHours.round()})}';
  }

  @override
  Widget build(BuildContext context) {
    final tok = tokensOf(context);
    final monthSlots = _buildMonthSlots();
    final fm = _firstMonthBound();
    final lm = _lastMonthBound();
    final canPrev = fm == null || _month.isAfter(fm);
    final canNext = lm == null || _month.isBefore(lm);
    final effectiveFree = {...widget.freeDays, ...?widget.plan?.holidays};
    final earliestStart = _earliestTermStart();
    final maxClose = widget.term != null ? _d(widget.term!.close) : null;

    // Weekday headers Mon..Fri (anchor on a known Monday: 2026-09-07).
    final mondayRef = DateTime(2026, 9, 7);
    final dayNames = [
      for (var i = 0; i < 5; i++) w.dayName(core.addDays(mondayRef, i), true),
    ];

    final first = DateTime(_month.year, _month.month, 1);
    var monday = core.addDays(first, -(first.weekday - 1));
    final end = monthAdd(_month, 1);
    final weekRows = <Widget>[
      Row(
        spacing: 4,
        children: [
          for (final n in dayNames)
            Expanded(
              child: Center(
                child: Text(
                  n,
                  style: TextStyle(color: tok.faint, fontSize: tok.fsTiny),
                ),
              ),
            ),
        ],
      ),
    ];
    while (monday.isBefore(end)) {
      final week = [for (var i = 0; i < 5; i++) core.addDays(monday, i)];
      if (week.any((d) => d.month == _month.month)) {
        weekRows.add(
          Row(
            spacing: 4,
            children: [
              for (final d in week)
                Expanded(
                  child: d.month == _month.month
                      ? _buildCell(
                          context,
                          tok,
                          d,
                          monthSlots: monthSlots,
                          effectiveFree: effectiveFree,
                          earliestStart: earliestStart,
                          maxClose: maxClose,
                        )
                      : const SizedBox(height: 44),
                ),
            ],
          ),
        );
      }
      monday = core.addDays(monday, 7);
    }

    Widget legend(Color? color, String label, {Color? border}) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
            border: border == null ? null : Border.all(color: border),
          ),
        ),
        Text(
          label,
          style: TextStyle(color: tok.muted, fontSize: tok.fsTiny),
        ),
      ],
    );

    return w.AppCard(
      tok: tok,
      children: [
        Row(
          children: [
            IconButton(
              key: const Key('cal:prev_month'),
              icon: const Icon(Icons.chevron_left),
              tooltip: Strings.get('pick_prev_month'),
              onPressed: canPrev
                  ? () => setState(() => _month = monthAdd(_month, -1))
                  : null,
            ),
            Expanded(
              child: Center(
                child: Text(
                  _monthHeaderLabel(),
                  style: TextStyle(
                    color: tok.text,
                    fontSize: tok.fsBody,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            IconButton(
              key: const Key('cal:next_month'),
              icon: const Icon(Icons.chevron_right),
              tooltip: Strings.get('pick_next_month'),
              onPressed: canNext
                  ? () => setState(() => _month = monthAdd(_month, 1))
                  : null,
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            key: const Key('plan:multi_toggle'),
            selected: _multiMode,
            label: Text(Strings.get('plan_select_multi')),
            onSelected: (on) {
              setState(() {
                _multiMode = on;
                if (!on) {
                  _selectedDays.clear();
                  _selectedSlots.clear();
                }
              });
            },
          ),
        ),
        Column(spacing: 4, children: weekRows),
        if (_multiMode) _buildMultiBar(context, tok, monthSlots),
        Wrap(
          spacing: tok.gap,
          runSpacing: 4,
          children: [
            legend(tok.overlay, Strings.get('legend_school')),
            legend(null, Strings.get('legend_free'), border: tok.border),
            legend(tok.green, Strings.get('legend_recommended')),
            legend(tok.accent, Strings.get('legend_planned')),
            legend(tintColor(tok.red, 0.35), Strings.get('legend_blocked')),
            legend(null, Strings.get('legend_today'), border: tok.text),
          ],
        ),
        Text(
          Strings.get('overview_hint'),
          style: TextStyle(color: tok.faint, fontSize: tok.fsSmall),
        ),
      ],
    );
  }

  Widget _buildMultiBar(
    BuildContext context,
    Tokens tok,
    Map<DateTime, List<PickerSlot>>? monthSlots,
  ) {
    final picked = _pickedPeriodsForSelected(monthSlots);
    final chosen = picked.keys.toList()..sort();
    if (chosen.isEmpty) {
      return Container(
        key: const Key('plan:multi_bar'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: tok.overlay,
          borderRadius: BorderRadius.circular(tok.radiusSm),
        ),
        child: Text(
          Strings.get('pick_empty'),
          style: TextStyle(color: tok.muted, fontSize: tok.fsSmall),
        ),
      );
    }
    final prospective = _prospectiveMultiEntries(monthSlots);
    final impacts = widget.impactOfEntries?.call(prospective) ?? const [];
    final totalHours = _totalMultiHours(monthSlots, chosen);
    return Container(
      key: const Key('plan:multi_bar'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tok.overlay,
        borderRadius: BorderRadius.circular(tok.radiusSm),
        border: Border.all(color: tok.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            Strings.format('plan_multi_summary', {
              'days': daysText(chosen.length),
              'h': totalHours,
            }),
            style: TextStyle(
              color: tok.text,
              fontSize: tok.fsSmall,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (impacts.isNotEmpty) _PlanDayDialogStaticImpact(impacts: impacts),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: 8,
            children: [
              TextButton(
                key: const Key('plan:multi_clear'),
                onPressed: () {
                  setState(() {
                    _selectedDays.clear();
                    _selectedSlots.clear();
                  });
                },
                child: Text(Strings.get('plan_multi_clear')),
              ),
              FilledButton(
                key: const Key('plan:multi_confirm'),
                onPressed: () async {
                  final freshSlots = _buildMonthSlots();
                  final freshPicked = _pickedPeriodsForSelected(freshSlots);
                  final validDays = freshPicked.keys.toList()..sort();
                  if (validDays.isEmpty) {
                    setState(() {
                      _selectedDays.clear();
                      _selectedSlots.clear();
                    });
                    return;
                  }
                  final taught = _taughtPeriodsForSelected(freshSlots);
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => PlanMultiDialog(
                      controller: widget.controller,
                      days: validDays,
                      pickedByDay: freshPicked,
                      taughtByDay: taught,
                      stravaOn: widget.stravaOn,
                      impactOfEntries: widget.impactOfEntries,
                    ),
                  );
                  if (confirmed == true && mounted) {
                    setState(() {
                      _selectedDays.clear();
                      _selectedSlots.clear();
                      _multiMode = false;
                    });
                  }
                },
                child: Text(Strings.get('plan_multi_btn')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCell(
    BuildContext context,
    Tokens tok,
    DateTime rawDay, {
    required Map<DateTime, List<PickerSlot>>? monthSlots,
    required Set<DateTime> effectiveFree,
    required DateTime? earliestStart,
    required DateTime? maxClose,
  }) {
    final day = _d(rawDay);
    final outOfRange =
        (maxClose != null && day.isAfter(maxClose)) ||
        (earliestStart != null && day.isBefore(earliestStart));
    final cellTerm = _owningTerm(day);
    final option = cellTerm?.options[day];
    final isFree = effectiveFree.contains(day);
    final isToday = day == _today;

    final slots = monthSlots?[day];
    final taughtSlots = slots
        ?.where((s) => s.taught && s.period != null)
        .toList();
    final plannedSlots = taughtSlots?.where((s) => s.planned).toList();
    final pickableSlots = taughtSlots?.where((s) => s.pickable).toList();

    final bool isPast;
    if (widget.plan != null) {
      isPast =
          day.isBefore(_d(widget.plan!.firstDay)) ||
          (isToday &&
              slots != null &&
              taughtSlots!.isNotEmpty &&
              pickableSlots!.isEmpty &&
              plannedSlots!.isEmpty);
    } else {
      isPast =
          slots != null &&
          taughtSlots!.isNotEmpty &&
          taughtSlots.every((s) => s.past);
    }

    final bool isFullyPlanned;
    final bool isPartlyPlanned;
    if (slots != null) {
      final hasPlanned = plannedSlots!.isNotEmpty;
      isFullyPlanned = hasPlanned && pickableSlots!.isEmpty;
      isPartlyPlanned = hasPlanned && pickableSlots!.isNotEmpty;
    } else {
      isFullyPlanned = cellTerm?.plannedDates.contains(day) ?? false;
      isPartlyPlanned = false;
    }
    final isPlanned = isFullyPlanned || isPartlyPlanned;

    final isOver =
        cellTerm != null &&
        cellTerm.planned.any((r) => r.over && r.days.any((x) => _d(x) == day));
    final isRecommended =
        cellTerm != null &&
        cellTerm.recommended.any((o) => _d(o.day) == day);
    final canPickInMulti =
        !outOfRange &&
        !isFree &&
        !isPast &&
        !isFullyPlanned &&
        ((slots != null && pickableSlots!.isNotEmpty) ||
            (slots == null && option != null));
    final isSelected =
        _multiMode && canPickInMulti && _selectedDays.contains(day);

    Color? fill;
    Color? border;
    if (outOfRange) {
      fill = null;
    } else if (isFree) {
      border = tok.border;
    } else if (isSelected) {
      fill = tok.accent;
      border = tok.accentText;
    } else if (isPlanned) {
      fill = isOver ? tok.red : tok.accent;
      if (isPast) fill = tintColor(fill, 0.45);
    } else if (isPast) {
      fill = tintColor(tok.overlay, 0.55);
    } else if (option == null) {
      fill = tok.overlay;
    } else if (!option.feasible) {
      fill = tintColor(tok.red, 0.35);
    } else if (isRecommended) {
      fill = tok.green;
    } else {
      fill = tok.overlay;
    }
    if (isToday && !outOfRange) {
      border = tok.text;
    }

    VoidCallback? onTap;
    if (!outOfRange && !isFree && !isPast) {
      if (_multiMode) {
        if (canPickInMulti) {
          onTap = () => _toggleMultiDay(day, slots);
        }
      } else {
        if (isFullyPlanned) {
          final entries = widget.controller.plannedEntriesFor(_iso(day));
          if (entries.isNotEmpty) {
            onTap = () => showPlannedDialog(context, widget.controller, entries);
          }
        } else if (isPartlyPlanned ||
            (slots != null && pickableSlots!.isNotEmpty) ||
            (slots == null && option != null)) {
          onTap = () => showDialog<void>(
            context: context,
            builder: (ctx) => PlanDayDialog(
              controller: widget.controller,
              day: day,
              stravaOn: widget.stravaOn,
              isLunchOpen: widget.controller.isLunchOpen,
              impactOf: widget.impactOf,
              impactOfEntries: widget.impactOfEntries,
              slots: slots,
              existingEntries: widget.controller.plannedEntriesFor(_iso(day)),
            ),
          );
        }
      }
    }

    final label = '${w.dayName(day, true)} ${w.czDay(day)}';
    var tip = outOfRange
        ? label
        : _cellTip(
            day,
            label,
            option,
            isFree: isFree,
            isFullyPlanned: isFullyPlanned,
            isPartlyPlanned: isPartlyPlanned,
            remainingPickable: pickableSlots?.length ?? 0,
            past: isPast,
            recommended: isRecommended,
          );
    if (!outOfRange && option != null && option.finalWeek && !isPlanned) {
      tip += '\n${Strings.get('cal_tip_final')}';
    }

    final solid =
        fill == tok.green ||
        fill == tok.accent ||
        fill == tok.red ||
        isSelected;
    final textColor = solid
        ? tok.accentText
        : (outOfRange || isPast || isFree ? tok.faint : tok.text);

    Widget content = Text(
      '${day.day}',
      style: TextStyle(
        fontSize: tok.fsSmall,
        fontWeight: FontWeight.w600,
        color: textColor,
      ),
    );
    if (isSelected) {
      content = Stack(
        fit: StackFit.expand,
        children: [
          Center(child: content),
          Positioned(
            top: 3,
            right: 4,
            child: Icon(Icons.check, size: 11, color: tok.accentText),
          ),
        ],
      );
    } else if (isPartlyPlanned && !isPast && !outOfRange) {
      content = Stack(
        fit: StackFit.expand,
        children: [
          Center(child: content),
          Positioned(
            bottom: 4,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: tok.accentText,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ],
      );
    } else {
      content = Center(child: content);
    }

    return Tooltip(
      message: tip,
      child: InkWell(
        key: ValueKey('day_${day.year}_${day.month}_${day.day}'),
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(6),
            border: border == null
                ? null
                : Border.all(color: border, width: isToday ? 2 : 1),
          ),
          child: content,
        ),
      ),
    );
  }
}

