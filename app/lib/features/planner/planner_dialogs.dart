part of 'planner_view.dart';


class _PlannedEntriesDialog extends StatefulWidget {
  final PlannerController controller;
  final List<Map<String, dynamic>> entries;

  const _PlannedEntriesDialog({
    required this.controller,
    required this.entries,
  });

  @override
  State<_PlannedEntriesDialog> createState() => _PlannedEntriesDialogState();
}

class _PlannedEntriesDialogState extends State<_PlannedEntriesDialog> {
  late final List<Map<String, dynamic>> _remaining = [
    for (final e in widget.entries) Map<String, dynamic>.of(e),
  ];

  @override
  Widget build(BuildContext context) {
    if (_remaining.length == 1) {
      final entry = _remaining.first;
      return AlertDialog(
        title: Text(entryLabel(entry)),
        content: Text('${entry['template'] ?? ''}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(Strings.get('cancel')),
          ),
          TextButton(
            onPressed: () {
              final ok = widget.controller.unplanEntry(entry);
              Navigator.of(context).pop();
              appSnack(
                context,
                ok ? Strings.get('plan_removed') : Strings.get('save_failed'),
              );
            },
            child: Text(Strings.get('unplan')),
          ),
        ],
      );
    }
    return AlertDialog(
      title: Text(Strings.get('planned_title')),
      content: SizedBox(
        width: w.dialogWidth(context, 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              for (var i = 0; i < _remaining.length; i++)
                _entryCard(context, i, _remaining[i]),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(Strings.get('close')),
        ),
      ],
    );
  }

  Widget _entryCard(
    BuildContext context,
    int index,
    Map<String, dynamic> entry,
  ) {
    final tpl = '${entry['template'] ?? ''}'.trim();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    entryLabel(entry),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (tpl.isNotEmpty) Text(tpl),
                ],
              ),
            ),
            TextButton(
              onPressed: () {
                final ok = widget.controller.unplanEntry(entry);
                appSnack(
                  context,
                  ok ? Strings.get('plan_removed') : Strings.get('save_failed'),
                );
                if (!ok) return;
                if (_remaining.length <= 1) {
                  Navigator.of(context).pop();
                } else {
                  setState(() => _remaining.removeAt(index));
                }
              },
              child: Text(Strings.get('unplan')),
            ),
          ],
        ),
      ),
    );
  }
}


/// Single-day plan dialog: template picker + optional per-lesson checkboxes +
/// lunch toggle + impact preview + existing partial entries (O3, M1, S3).
class PlanDayDialog extends StatefulWidget {
  final PlannerController controller;
  final DateTime day;
  final bool stravaOn;
  final bool Function(String dayLabel)? isLunchOpen;
  final List<ImpactTerm> Function(Map<String, dynamic> entry)? impactOf;
  final List<ImpactTerm> Function(List<Map<String, dynamic>> entries)?
  impactOfEntries;
  final List<PickerSlot>? slots;
  final List<Map<String, dynamic>> existingEntries;

  const PlanDayDialog({
    super.key,
    required this.controller,
    required this.day,
    required this.stravaOn,
    this.isLunchOpen,
    this.impactOf,
    this.impactOfEntries,
    this.slots,
    this.existingEntries = const [],
  });

  @override
  State<PlanDayDialog> createState() => _PlanDayDialogState();
}

class _PlanDayDialogState extends State<PlanDayDialog> {
  int picked = 0;
  late bool cancelLunch;
  bool _lunchTouched = false;
  late bool _chooseLessonsExpanded;
  late Set<int> _selectedPeriods;
  late List<Map<String, dynamic>> _existingEntries;

  Set<int> get _taughtPeriods => {
    for (final s in widget.slots ?? const <PickerSlot>[])
      if (s.taught && s.period != null) s.period!,
  };

  Set<int> get _pickablePeriods => {
    for (final s in widget.slots ?? const <PickerSlot>[])
      if (s.pickable) s.period!,
  };

  bool get _hasSlots =>
      widget.slots != null &&
      widget.slots!.any((s) => s.period != null);

  bool get _isWholeDay {
    if (!_hasSlots) return true;
    final taught = _taughtPeriods;
    return taught.isNotEmpty &&
        _selectedPeriods.length == taught.length &&
        _selectedPeriods.containsAll(taught);
  }

  @override
  void initState() {
    super.initState();
    final hasPlannedSlot = (widget.slots ?? const <PickerSlot>[]).any(
      (s) => s.taught && s.planned,
    );
    _chooseLessonsExpanded = hasPlannedSlot;
    _selectedPeriods = Set<int>.of(_pickablePeriods);
    _existingEntries = [
      for (final e in widget.existingEntries) Map<String, dynamic>.of(e),
    ];
    // S3: default cancelLunch on for whole-day plans, off for partial-day plans.
    cancelLunch = _isWholeDay;
  }

  void _syncDefaultCancelLunch() {
    if (!_lunchTouched) {
      cancelLunch = _isWholeDay;
    }
  }

  List<Map<String, dynamic>> _buildEntries(String tpl) {
    final day = _d(widget.day);
    final dayIso = _iso(day);
    if (!_hasSlots || _isWholeDay) {
      return [
        {
          'start_date': dayIso,
          'end_date': dayIso,
          'start_period': null,
          'end_period': null,
          'template': tpl,
          'cancel_lunch': cancelLunch,
        },
      ];
    }
    if (_selectedPeriods.isEmpty) return const [];
    return core
        .entriesForSelection(
          picked: {day: _selectedPeriods},
          lessons: {day: _taughtPeriods},
          template: tpl,
          cancelLunch: cancelLunch,
        )
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// The day's lunch cancel cutoff (`d.m. HH:MM`), '—' when unknown.
  String _lunchDeadline() {
    try {
      final cfg = widget.controller.config.cast<String, Object?>();
      final at = core.lunchOrderDeadline(
          _d(widget.day),
          core.resolveLunchCutoff(cfg),
          core.effectiveCalendar(cfg, clip: false).dates);
      String two(int n) => n.toString().padLeft(2, '0');
      return '${at.day}.${at.month}. ${two(at.hour)}:${two(at.minute)}';
    } catch (_) {
      return '—';
    }
  }

  String _slotSubtitle(PickerSlot slot) {
    final parts = <String>[];
    if (slot.past) {
      parts.add(Strings.get('pick_started'));
    } else if (!slot.taught) {
      parts.add(Strings.get('status_lesson_cancelled'));
    } else if (slot.planned) {
      parts.add(Strings.get('cal_tip_planned'));
    } else if (slot.changed) {
      parts.add(Strings.get('pick_change'));
    }
    if (slot.detail.isNotEmpty) {
      parts.add(slot.detail);
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final named = templateOptions(
      widget.controller.config,
      kind: 'day',
      signature: '${widget.controller.get('your_signature', '')}',
    );
    final options = [for (final e in named) e.value];
    final labels = templateLabels(named);
    final tpl = options[picked.clamp(0, options.length - 1)];
    final dayIso = _iso(widget.day);
    final cz = _cz(widget.day);
    var orderOpen = true;
    if (widget.stravaOn) {
      try {
        orderOpen = widget.isLunchOpen?.call(cz) ?? true;
      } catch (_) {
        orderOpen = true;
      }
    }
    final prospective = _buildEntries(tpl);
    final List<ImpactTerm> impacts;
    if (!_isWholeDay && widget.impactOfEntries != null) {
      impacts = prospective.isEmpty
          ? const []
          : widget.impactOfEntries!(prospective);
    } else {
      impacts =
          widget.impactOf?.call({'start_date': dayIso, 'end_date': dayIso}) ??
          const [];
    }
    final canConfirm = !_hasSlots || _selectedPeriods.isNotEmpty;
    final pickable = _pickablePeriods;
    final allPickableChecked =
        pickable.isNotEmpty &&
        _selectedPeriods.length == pickable.length &&
        _selectedPeriods.containsAll(pickable);

    return AlertDialog(
      title: Text(
        "${Strings.get('plan_skip')}: ${w.dayName(widget.day)} ${_cz(widget.day)}",
      ),
      content: SizedBox(
        width: w.dialogWidth(context, 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_existingEntries.isNotEmpty) ...[
                for (var i = 0; i < _existingEntries.length; i++)
                  Row(
                    children: [
                      Expanded(child: Text(entryLabel(_existingEntries[i]))),
                      TextButton(
                        onPressed: () {
                          final ok = widget.controller.unplanEntry(
                            _existingEntries[i],
                          );
                          appSnack(
                            context,
                            ok
                                ? Strings.get('plan_removed')
                                : Strings.get('save_failed'),
                          );
                          if (ok) {
                            setState(() => _existingEntries.removeAt(i));
                          }
                        },
                        child: Text(Strings.get('unplan')),
                      ),
                    ],
                  ),
                const Divider(),
              ],
              if (_hasSlots) ...[
                TextButton.icon(
                  key: const Key('plan:choose_lessons'),
                  onPressed: () => setState(
                    () => _chooseLessonsExpanded = !_chooseLessonsExpanded,
                  ),
                  icon: Icon(
                    _chooseLessonsExpanded
                        ? Icons.expand_less
                        : Icons.expand_more,
                  ),
                  label: Text(Strings.get('pick_choose_lessons')),
                ),
                if (_chooseLessonsExpanded) ...[
                  CheckboxListTile(
                    key: const Key('plan:whole_day_check'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(Strings.get('whole_day')),
                    value: allPickableChecked,
                    onChanged: pickable.isEmpty
                        ? null
                        : (_) => setState(() {
                            if (allPickableChecked) {
                              _selectedPeriods.clear();
                            } else {
                              _selectedPeriods = Set<int>.of(pickable);
                            }
                            _syncDefaultCancelLunch();
                          }),
                  ),
                  for (final slot in widget.slots!)
                    if (slot.period != null)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${slot.period}. ${slot.subject}'),
                        subtitle: () {
                          final sub = _slotSubtitle(slot);
                          return sub.isEmpty ? null : Text(sub);
                        }(),
                        value: _selectedPeriods.contains(slot.period),
                        onChanged: !slot.pickable
                            ? null
                            : (v) => setState(() {
                                if (v == true) {
                                  _selectedPeriods.add(slot.period!);
                                } else {
                                  _selectedPeriods.remove(slot.period!);
                                }
                                _syncDefaultCancelLunch();
                              }),
                      ),
                  const Divider(),
                ],
              ],
              Text(Strings.get('choose_template')),
              DropdownButton<int>(
                value: picked.clamp(0, options.length - 1),
                items: [
                  for (var i = 0; i < labels.length; i++)
                    DropdownMenuItem(value: i, child: Text(labels[i].value)),
                ],
                onChanged: (v) => setState(() => picked = v ?? 0),
              ),
              Text(tpl),
              if (widget.stravaOn && orderOpen)
                CheckboxListTile(
                  title: Text(Strings.get('plan_cancel_lunch')),
                  value: cancelLunch,
                  onChanged: (v) => setState(() {
                    _lunchTouched = true;
                    cancelLunch = v ?? true;
                  }),
                ),
              if (widget.stravaOn && !orderOpen)
                Text(Strings.format(
                    'lunch_cannot_cancel', {'deadline': _lunchDeadline()})),
              ...impactWidgets(impacts),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(Strings.get('cancel')),
        ),
        FilledButton(
          onPressed: !canConfirm
              ? null
              : () {
                  final bool ok;
                  if (_isWholeDay) {
                    ok = widget.controller.planSkip(
                      dayIso,
                      tpl,
                      cancelLunch: cancelLunch,
                    );
                  } else {
                    final entries = _buildEntries(tpl);
                    ok = widget.controller.planEntries(entries) > 0;
                  }
                  Navigator.of(context).pop();
                  appSnack(
                    context,
                    ok
                        ? Strings.get('skip_planned')
                        : Strings.get('skip_not_planned'),
                  );
                },
          child: Text(Strings.get('confirm')),
        ),
      ],
    );
  }

  List<Widget> impactWidgets(List<ImpactTerm> impacts) {
    if (impacts.isEmpty) return [];
    final out = <Widget>[Text(Strings.get('impact_title'))];
    var worst = 'ok';
    var anyRows = false;
    for (final term in impacts) {
      if (impacts.length > 1) out.add(Text(term.label));
      for (final row in term.rows) {
        anyRows = true;
        if (row.level == 'over' || (row.level == 'reserve' && worst == 'ok')) {
          worst = row.level;
        }
        out.add(
          Text(
            Strings.format('impact_row', {
              'name': row.name,
              'cost': row.cost,
              'left': hoursText(row.freeAfter),
              'p': row.projectedAfter.toStringAsFixed(1),
            }),
          ),
        );
      }
    }
    if (!anyRows) {
      out.add(Text(Strings.get('impact_none')));
      return out;
    }
    out.add(
      Text(
        Strings.get(
          worst == 'over'
              ? 'impact_over'
              : worst == 'reserve'
              ? 'impact_reserve'
              : 'impact_ok',
        ),
      ),
    );
    return out;
  }
}

/// Multi-day confirmation dialog opened from [PlannerMonthCalendar]'s
/// selection bar (O3, S3).
class PlanMultiDialog extends StatefulWidget {
  final PlannerController controller;
  final List<DateTime> days;
  final Map<DateTime, Set<int>>? pickedByDay;
  final Map<DateTime, Set<int>>? taughtByDay;
  final bool stravaOn;
  final List<ImpactTerm> Function(List<Map<String, dynamic>> entries)?
  impactOfEntries;

  const PlanMultiDialog({
    super.key,
    required this.controller,
    required this.days,
    this.pickedByDay,
    this.taughtByDay,
    required this.stravaOn,
    this.impactOfEntries,
  });

  @override
  State<PlanMultiDialog> createState() => _PlanMultiDialogState();
}

class _PlanMultiDialogState extends State<PlanMultiDialog> {
  int picked = 0;
  late bool cancelLunch;

  bool get _anyPartial {
    final pMap = widget.pickedByDay;
    final tMap = widget.taughtByDay;
    if (pMap == null || tMap == null) return false;
    for (final raw in widget.days) {
      final d = _d(raw);
      final p = pMap[d];
      final t = tMap[d];
      if (p != null && t != null && t.isNotEmpty) {
        if (p.length < t.length || !p.containsAll(t)) return true;
      }
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    // S3: default cancelLunch off whenever any chosen day is partial.
    cancelLunch = !_anyPartial;
  }

  List<Map<String, dynamic>> _entries(String template) {
    final chosen = <DateTime, Set<int>>{};
    final lessons = <DateTime, Set<int>>{};
    final pMap = widget.pickedByDay;
    for (final raw in widget.days) {
      final d = _d(raw);
      if (pMap != null) {
        final p = pMap[d];
        if (p == null || p.isEmpty) continue;
        final t = widget.taughtByDay?[d];
        chosen[d] = p;
        lessons[d] = (t != null && t.isNotEmpty) ? t : p;
      } else {
        final t = widget.taughtByDay?[d];
        chosen[d] = {1};
        lessons[d] = (t != null && t.isNotEmpty) ? t : {1};
      }
    }
    if (chosen.isEmpty) return const [];
    return core
        .entriesForSelection(
          picked: chosen,
          lessons: lessons,
          template: template,
          cancelLunch: cancelLunch,
        )
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final named = templateOptions(
      widget.controller.config,
      kind: 'day',
      signature: '${widget.controller.get('your_signature', '')}',
    );
    final options = [for (final e in named) e.value];
    final labels = templateLabels(named);
    final tpl = options[picked.clamp(0, options.length - 1)];
    final entries = _entries(tpl);
    final impacts = widget.impactOfEntries?.call(entries) ?? const [];
    final pMap = widget.pickedByDay;
    final listedDays = pMap == null
        ? widget.days
        : [
            for (final raw in widget.days)
              if (pMap[_d(raw)] != null && pMap[_d(raw)]!.isNotEmpty) raw,
          ];
    final listing = listedDays.map(_cz).join(', ');

    return AlertDialog(
      title: Text(Strings.get('plan_multi_btn')),
      content: SizedBox(
        width: w.dialogWidth(context, 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Text(listing),
              Text(Strings.get('choose_template')),
              DropdownButton<int>(
                value: picked.clamp(0, options.length - 1),
                items: [
                  for (var i = 0; i < options.length; i++)
                    DropdownMenuItem(value: i, child: Text(labels[i].value)),
                ],
                onChanged: (v) => setState(() => picked = v ?? 0),
              ),
              Text(tpl),
              if (widget.stravaOn)
                CheckboxListTile(
                  title: Text(Strings.get('plan_cancel_lunch')),
                  value: cancelLunch,
                  onChanged: (v) => setState(() => cancelLunch = v ?? true),
                ),
              _PlanDayDialogStaticImpact(impacts: impacts),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(Strings.get('cancel')),
        ),
        FilledButton(
          onPressed: entries.isEmpty
              ? null
              : () {
                  final n = widget.controller.planEntries(entries);
                  Navigator.of(context).pop(n > 0);
                  appSnack(
                    context,
                    n > 0
                        ? (cancelLunch && widget.stravaOn
                              ? Strings.get('skip_planned')
                              : Strings.get('skip_planned_keep_lunch'))
                        : Strings.get('skip_not_planned'),
                  );
                },
          child: Text(Strings.get('confirm')),
        ),
      ],
    );
  }
}

/// Plan-all dialog: one template for every recommended day.
class _PlanAllDialog extends StatefulWidget {
  final PlannerController controller;
  final List<DateTime> days;
  final bool stravaOn;

  const _PlanAllDialog({
    required this.controller,
    required this.days,
    required this.stravaOn,
  });

  @override
  State<_PlanAllDialog> createState() => _PlanAllDialogState();
}

class _PlanAllDialogState extends State<_PlanAllDialog> {
  int picked = 0;
  bool cancelLunch = true;

  @override
  Widget build(BuildContext context) {
    final named = templateOptions(
      widget.controller.config,
      kind: 'day',
      signature: '${widget.controller.get('your_signature', '')}',
    );
    final options = [for (final e in named) e.value];
    final labels = templateLabels(named);
    final listing = widget.days.map(_cz).join(', ');
    return AlertDialog(
      title: Text(Strings.get('plan_all_title')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(Strings.format('plan_all_body', {'days': listing})),
            DropdownButton<int>(
              value: picked.clamp(0, options.length - 1),
              items: [
                for (var i = 0; i < options.length; i++)
                  DropdownMenuItem(value: i, child: Text(labels[i].value)),
              ],
              onChanged: (v) => setState(() => picked = v ?? 0),
            ),
            Text(options[picked.clamp(0, options.length - 1)]),
            if (widget.stravaOn)
              CheckboxListTile(
                title: Text(Strings.get('plan_cancel_lunch')),
                value: cancelLunch,
                onChanged: (v) => setState(() => cancelLunch = v ?? true),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(Strings.get('cancel')),
        ),
        FilledButton(
          onPressed: () {
            final n = widget.controller.planDays(
              [
                for (final d in widget.days) _iso(d),
              ],
              options[picked.clamp(0, options.length - 1)],
              cancelLunch: cancelLunch,
            );
            Navigator.of(context).pop();
            appSnack(
              context,
              n > 0
                  ? Strings.format('plan_all_done', {'n': n})
                  : Strings.get('skip_not_planned'),
            );
          },
          child: Text(Strings.get('confirm')),
        ),
      ],
    );
  }
}

class _PlanDayDialogStaticImpact extends StatelessWidget {
  final List<ImpactTerm> impacts;

  const _PlanDayDialogStaticImpact({required this.impacts});

  @override
  Widget build(BuildContext context) {
    if (impacts.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(Strings.get('impact_title')),
        for (final term in impacts)
          for (final row in term.rows)
            Text(
              Strings.format('impact_row', {
                'name': row.name,
                'cost': row.cost,
                'left': hoursText(row.freeAfter),
                'p': row.projectedAfter.toStringAsFixed(1),
              }),
            ),
      ],
    );
  }
}

/// Reserve editor dialog (the planner's reserve entry point).
class ReserveDialog extends StatefulWidget {
  final double current;
  final void Function(double value) onSave;

  const ReserveDialog({super.key, required this.current, required this.onSave});

  @override
  State<ReserveDialog> createState() => _ReserveDialogState();
}

class _ReserveDialogState extends State<ReserveDialog> {
  late final TextEditingController text;

  @override
  void initState() {
    super.initState();
    text = TextEditingController(text: '${widget.current}');
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(Strings.get('reserve_limit')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(Strings.get('reserve_hint')),
          TextField(
            controller: text,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(Strings.get('cancel')),
        ),
        FilledButton(
          onPressed: () {
            final v = double.tryParse(text.text.replaceAll(',', '.'));
            if (v == null || v < 0 || v > 99.9) {
              appSnack(context, Strings.get('save_failed'));
              return;
            }
            widget.onSave(v);
            Navigator.of(context).pop();
          },
          child: Text(Strings.get('confirm')),
        ),
      ],
    );
  }
}
