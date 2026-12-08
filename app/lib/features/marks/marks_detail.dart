part of 'marks_view.dart';

extension _MarksDetail on MarksView {
  List<Widget> _detail(BuildContext context, SubjectSummary summary,
      List<double> bands) {
    final c = controller;
    final t = tokens;
    final head = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(summary.name,
                  style: TextStyle(
                      color: t.text,
                      fontSize: t.fsSection,
                      fontWeight: FontWeight.bold)),
              Text(
                  Strings.format('marks_count',
                      {'n': summary.realCount}),
                  style: TextStyle(
                      color: t.faint, fontSize: t.fsSmall)),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close, size: 18),
          tooltip: Strings.get('close'),
          onPressed: () => c.selectSubject(null),
        ),
      ],
    );
    final top = <Widget>[
      head,
      if (!c.hasPresetScale) _scalePicker(summary),
      _detailStats(summary, bands)
    ];
    final chart = _trendChart(summary, bands);
    if (chart != null) top.add(chart);
    final out = <Widget>[
      _card(Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < top.length; i++) ...[
              top[i],
              if (i != top.length - 1)
                const SizedBox(height: 8),
            ],
          ])),
      TutorialAnchor(
        anchorKey: 'marks_need',
        child: _neededCard(context, summary, bands),
      ),
    ];

    final rows = [
      for (final r in summary.rows)
        if (r.state != 'added') r
    ].reversed.toList();
    final added = [
      for (final r in summary.rows)
        if (r.state == 'added') r
    ];
    final markControls = <Widget>[
      for (final r in [...added, ...rows])
        _markRow(context, summary, r, bands),
    ];
    if (markControls.isEmpty) {
      markControls.add(Text(Strings.get('marks_none_yet'),
          style: TextStyle(
              color: t.muted, fontSize: t.fsSmall)));
    }
    out.add(TutorialAnchor(
      anchorKey: 'marks_predict',
      child: _card(Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.science_outlined,
                  size: 16, color: t.faint),
              const SizedBox(width: 6),
              Expanded(
                  child: Text(Strings.get('marks_predictor').toUpperCase(),
                      style: TextStyle(
                          color: t.text,
                          fontSize: t.fsSmall,
                          fontWeight: FontWeight.bold))),
              if (summary.predicting)
                TextButton(
                    onPressed: () =>
                        c.predictReset(summary.name),
                    child: Text(Strings.get('marks_reset'),
                        style: TextStyle(
                            color: t.accent,
                            fontSize: t.fsSmall))),
            ],
          ),
          Text(Strings.get('marks_predictor_hint'),
              style: TextStyle(
                  color: t.muted, fontSize: t.fsSmall)),
          const SizedBox(height: 8),
          _addForm(context, summary),
          const Divider(height: 16),
          ...markControls,
        ],
      )),
    ));
    final planned = _detailPlanned(summary);
    if (planned.isNotEmpty) {
      out.add(_section(Strings.get('marks_planned'), planned,
          icon: Icons.event_outlined));
    }
    return out;
  }

  Widget _scalePicker(SubjectSummary summary) {
    final c = controller;
    final t = tokens;
    final current =
        c.marksSubjectScales()[summary.name] ?? 'auto';
    String name(String scale) => scale == 'grade'
        ? Strings.get('marks_scale_grade')
        : Strings.get('marks_scale_percent');
    final String hint;
    if (current == 'auto' && summary.forced) {
      hint = Strings.format('marks_scale_global',
          {'scale': name(summary.scale)});
    } else {
      hint = Strings.format('marks_detected',
          {'scale': name(summary.detected)});
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<String>(
          segments: [
            ButtonSegment(
                value: 'auto',
                label: Text(Strings.get('marks_scale_auto'))),
            ButtonSegment(
                value: 'grade',
                label: Text(Strings.get('marks_scale_grade'))),
            ButtonSegment(
                value: 'percent',
                label: Text(Strings.get('marks_scale_percent'))),
          ],
          selected: {current},
          onSelectionChanged: (sel) =>
              c.setSubjectScale(summary.name, sel.first),
          showSelectedIcon: false,
        ),
        Text(hint,
            style: TextStyle(
                color: t.faint, fontSize: t.fsTiny)),
      ],
    );
  }

  Widget _detailStats(SubjectSummary summary, List<double> bands) {
    final t = tokens;
    Widget tile(String label, String value, String kind) {
      final color =
          kind == 'info' ? t.text : statusColor(kind, t);
      return Expanded(
        child: Container(
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(t.radiusSm),
          ),
          padding: const EdgeInsets.symmetric(
              horizontal: 10, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      color: t.muted, fontSize: t.fsTiny)),
              Text(value,
                  style: TextStyle(
                      color: color,
                      fontSize: t.fsSection,
                      fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      );
    }

    return Row(
      spacing: 6,
      children: [
        tile(
            Strings.get('marks_average'),
            formatValue(summary.average, summary.scale),
            kindFor(summary.average, summary.scale, bands)),
        if (summary.predicting)
          tile(
              Strings.get('marks_predicted'),
              formatValue(
                  summary.predicted, summary.scale),
              kindFor(summary.predicted, summary.scale, bands)),
        tile(
            Strings.get('marks_final'),
            controller.finalText(summary, bands),
            kindFor(summary.current, summary.scale, bands)),
      ],
    );
  }

  Widget? _trendChart(SubjectSummary summary, List<double> bands) {
    final t = tokens;
    final history = summary.history;
    if (history.length < 2) return null;
    final points = history
        .skip(history.length > 24 ? history.length - 24 : 0)
        .toList();
    final isPct = summary.scale == 'percent';
    final yLabels = isPct ? const ['100 %', '50 %', '0 %'] : const ['1', '3', '5'];
    final ratios = <double>[];
    final dotColors = <Color>[];
    final tooltips = <Widget>[];
    for (final (day, avg) in points) {
      final raw = isPct ? avg / 100.0 : (5.0 - avg) / 4.0;
      ratios.add(raw.clamp(0.0, 1.0));
      dotColors.add(statusColor(kindFor(avg, summary.scale, bands), t));
      tooltips.add(Expanded(
        child: Tooltip(
          message:
              '${day == null ? '?' : czDay(day)} · ${formatValue(avg, summary.scale)}',
          child: const SizedBox.expand(),
        ),
      ));
    }
    String dayLabel(int i) {
      final day = points[i].$1;
      return day == null ? '${i + 1}.' : czDay(day);
    }

    final firstLabel = dayLabel(0);
    final midIdx = points.length >= 5 ? points.length ~/ 2 : -1;
    final midLabel = midIdx >= 0 ? dayLabel(midIdx) : '';
    final lastLabel = dayLabel(points.length - 1);
    final axisStyle = TextStyle(color: t.faint, fontSize: t.fsTiny);
    const chartH = 84.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(Strings.get('marks_trend'),
            style: TextStyle(color: t.muted, fontSize: t.fsSmall)),
        const SizedBox(height: 4),
        Container(
          key: const ValueKey('marks:trend_chart'),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(t.radiusSm),
          ),
          padding: const EdgeInsets.fromLTRB(8, 8, 10, 6),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    height: chartH,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final lbl in yLabels) Text(lbl, style: axisStyle),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: chartH,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _TrendChartPainter(
                                ratios: ratios,
                                dotColors: dotColors,
                                lineColor: t.accent,
                                fillColor: tintColor(t.accent, 0.12),
                                gridColor: t.border,
                                surfaceColor: t.surface,
                              ),
                            ),
                          ),
                          Positioned.fill(child: Row(children: tooltips)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Padding(
                padding: EdgeInsets.only(left: isPct ? 42 : 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(firstLabel, style: axisStyle),
                    if (midLabel.isNotEmpty) Text(midLabel, style: axisStyle),
                    Text(lastLabel, style: axisStyle),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _neededCard(BuildContext context, SubjectSummary summary,
      List<double> bands) {
    final c = controller;
    final t = tokens;
    final target = c.needTarget(summary, bands);
    final fallbackWeight = defaultWeight(summary);
    final weightText =
        c.marksCalc(summary.name)['weight'] ??
            formatWeight(fallbackWeight);
    final weight = double.tryParse(
            weightText.replaceAll(',', '.').trim()) ??
        fallbackWeight;
    final w = weight > 0 ? weight : fallbackWeight;

    final need = neededFor(summary.rows, summary.scale, target, w, bands);
    final String msg;
    String kind;
    if (need.status == 'any') {
      msg = Strings.format('marks_need_any', {'grade': target});
      kind = 'ok';
    } else if (need.status == 'need') {
      final mark = summary.scale == 'percent'
          ? '${gFormat(need.value!)} %'
          : formatGradeStep(need.value!);
      final key = summary.scale == 'percent'
          ? 'marks_need_pct'
          : 'marks_need_grade';
      msg = Strings.format(key, {'mark': mark, 'grade': target});
      kind = 'warning';
      if ((summary.scale == 'grade' && need.value! >= 3) ||
          (summary.scale == 'percent' && need.value! <= bands[2])) {
        kind = 'ok';
      }
    } else if (need.count > 0) {
      final best =
          summary.scale == 'percent' ? '100 %' : '1';
      msg = Strings.format('marks_need_many', {
        'n': need.count,
        'mark': best,
        'weight': formatWeight(w),
        'grade': target,
      });
      kind = 'critical';
    } else {
      msg = Strings.format('marks_need_impossible', {'grade': target});
      kind = 'critical';
    }
    return _section(
        Strings.get('marks_need_title'),
        [
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: '$target',
                  decoration: InputDecoration(
                    labelText: Strings.get('marks_target'),
                    isDense: true,
                    filled: true,
                    fillColor: t.surface,
                  ),
                  items: [
                    for (final g in [1, 2, 3, 4])
                      DropdownMenuItem(
                          value: '$g',
                          child: Text(Strings.format(
                              'marks_target_option',
                              {'grade': g}))),
                  ],
                  onChanged: (v) => c.setMarksCalc(
                      summary.name,
                      target: v ?? '$target'),
                ),
              ),
              SizedBox(
                width: 90,
                child: TextFormField(
                  key: ValueKey('need-weight:${summary.name}'),
                  initialValue: weightText,
                  decoration: InputDecoration(
                    labelText: Strings.get('marks_weight'),
                    isDense: true,
                    filled: true,
                    fillColor: t.surface,
                  ),
                  keyboardType:
                      const TextInputType.numberWithOptions(
                          decimal: true),
                  // Live: phone number pads have no Enter key.
                  onChanged: (v) =>
                      c.setMarksCalc(summary.name, weight: v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: tintColor(statusColor(kind, t), 0.10),
              borderRadius: BorderRadius.circular(t.radiusSm),
            ),
            padding: const EdgeInsets.symmetric(
                horizontal: 10, vertical: 8),
            child: Text(msg,
                style: TextStyle(
                    color: statusColor(kind, t),
                    fontSize: t.fsSmall)),
          ),
        ],
        icon: Icons.flag_outlined);
  }

  Widget _markRow(BuildContext context, SubjectSummary summary,
      MarkRow row, List<double> bands) {
    final c = controller;
    final t = tokens;
    if (c.editingKey == row.key) {
      return _editRow(context, summary, row);
    }
    final mark = row.mark;
    final hasPct = c.subjectHasPct(summary);
    final caption = '${mark['Caption'] ?? ''}'.trim();
    final note = '${mark['Note'] ?? ''}'.trim();

    final title = caption.isNotEmpty
        ? caption
        : (row.state == 'added'
            ? Strings.get('marks_hypothetical')
            : Strings.get('marks_no_topic'));
    final details = <String>[];
    if (row.state != 'added') {
      details.add(czDayYear(mark['Date']));
      if ('${mark['TestDate'] ?? ''}'.isNotEmpty) {
        details.add(Strings.format('marks_written',
            {'day': czDayYear(mark['TestDate'])}));
      }
    }
    details.add(
        '${Strings.get('marks_weight')} ${formatWeight(row.weight)}');
    if (row.raw != null && row.value != null) {
      final native = (row.raw!.kind == 'percent' ||
              (row.raw!.kind == 'small' &&
                  summary.scale == 'percent' &&
                  hasPct))
          ? 'percent'
          : 'grade';
      if (native != summary.scale) {
        details.add('≈ ${formatValue(row.value, summary.scale)}');
      }
    } else if (row.state != 'removed') {
      details.add(Strings.get('marks_not_counted'));
    }
    if (row.state == 'edited' && row.original != null) {
      final orig = row.original!;
      details.add(Strings.format('marks_was', {
        'mark': c.markLabel(
            orig,
            parseRaw(orig['Grade'], orig['Points']),
            summary.scale,
            hasPct),
        'weight': formatWeight(parseWeight(orig['Weight'])),
      }));
    }

    final actions = <Widget>[];
    if (row.state == 'removed') {
      actions.add(IconButton(
          icon: const Icon(Icons.restore, size: 18),
          tooltip: Strings.get('restore'),
          onPressed: () =>
              c.predictRestore(summary.name, row.key)));
    } else {
      if (row.state == 'edited') {
        actions.add(IconButton(
            icon: const Icon(Icons.restore, size: 18),
            tooltip: Strings.get('marks_restore_real'),
            onPressed: () =>
                c.predictRestore(summary.name, row.key)));
      }
      actions.add(IconButton(
          icon: const Icon(Icons.edit_outlined, size: 18),
          tooltip: Strings.get('marks_edit'),
          onPressed: () {
            c.clearDrafts('marks:edit:');
            c.setEditing(row.key);
          }));
      actions.add(IconButton(
          icon: const Icon(Icons.delete_outline, size: 18),
          tooltip: row.state == 'added'
              ? Strings.get('marks_delete')
              : Strings.get('marks_leave_out'),
          onPressed: () =>
              c.predictRemove(summary.name, row.key)));
    }
    return Opacity(
      opacity: row.state == 'removed' ? 0.45 : 1.0,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            SizedBox(
              width: 58,
              child: _chip(
                  c.markLabel(
                      mark, row.raw, summary.scale, hasPct),
                  c.rowKind(summary, row, bands),
                  _markTooltip(row),
                  hypothetical: row.state == 'added' ||
                      row.state == 'edited'),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          color: row.state == 'added'
                              ? t.accent
                              : t.text,
                          fontSize: t.fsSmall,
                          fontWeight: caption.isNotEmpty ||
                                  row.state == 'added'
                              ? FontWeight.bold
                              : FontWeight.normal)),
                  Text(
                      details
                          .where((d) => d.isNotEmpty)
                          .join(' · '),
                      style: TextStyle(
                          color: t.faint,
                          fontSize: t.fsTiny)),
                  if (note.isNotEmpty)
                    Text(note,
                        style: TextStyle(
                            color: t.muted,
                            fontSize: t.fsTiny)),
                ],
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }

  Widget _editRow(BuildContext context, SubjectSummary summary,
      MarkRow row) {
    final c = controller;
    final t = tokens;
    const gKey = 'marks:edit:grade';
    const wKey = 'marks:edit:weight';
    final gradeFallback = row.text;
    final weightFallback = formatWeight(row.weight);

    void save() {
      final typed =
          (c.draft(gKey, gradeFallback), c.draft(wKey, weightFallback));
      c.clearDrafts('marks:edit:');
      if (!c.predictEdit(
          summary.name, row.key, typed.$1, typed.$2)) {
        c.setDraft(gKey, typed.$1);
        c.setDraft(wKey, typed.$2);
        _snack(context, Strings.get('marks_invalid'));
      }
    }

    void cancel() {
      c.clearDrafts('marks:edit:');
      c.setEditing(null);
    }

    return Container(
      decoration: BoxDecoration(
        color: tintColor(t.accent, 0.08),
        borderRadius: BorderRadius.circular(t.radiusSm),
      ),
      padding:
          const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(
        children: [
          Expanded(
              child: _DraftField(
            controller: c,
            draftKey: gKey,
            fallback: gradeFallback,
            autofocus: true,
            decoration: InputDecoration(
              labelText: Strings.get('marks_mark'),
              isDense: true,
              filled: true,
              fillColor: t.surface,
            ),
            onSubmitted: save,
          )),
          const SizedBox(width: 4),
          SizedBox(
              width: 80,
              child: _DraftField(
                controller: c,
                draftKey: wKey,
                fallback: weightFallback,
                decoration: InputDecoration(
                  labelText: Strings.get('marks_weight'),
                  isDense: true,
                  filled: true,
                  fillColor: t.surface,
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(
                        decimal: true),
                onSubmitted: save,
              )),
          IconButton(
              icon: Icon(Icons.check,
                  color: t.green, size: 18),
              tooltip: Strings.get('marks_save'),
              onPressed: save),
          IconButton(
              icon: const Icon(Icons.close, size: 18),
              tooltip: Strings.get('cancel'),
              onPressed: cancel),
        ],
      ),
    );
  }

  Widget _addForm(
      BuildContext context, SubjectSummary summary) {
    final c = controller;
    final t = tokens;
    final gKey = 'marks:add:grade:${summary.name}';
    final wKey = 'marks:add:weight:${summary.name}';
    final weightFallback = formatWeight(defaultWeight(summary));

    void add() {
      final typed = c.draft(gKey);
      // Cleared before the add re-renders, so the fresh field is empty.
      c.setDraft(gKey, '');
      if (!c.predictAdd(
          summary.name, typed, c.draft(wKey, weightFallback))) {
        c.setDraft(gKey, typed);
        _snack(context, Strings.get('marks_invalid'));
      }
    }

    return Row(
      children: [
        Expanded(
            child: _DraftField(
          controller: c,
          draftKey: gKey,
          decoration: InputDecoration(
            labelText: Strings.get('marks_mark'),
            hintText: summary.scale == 'percent'
                ? '85 %'
                : '1, 2-, 3',
            isDense: true,
            filled: true,
            fillColor: t.surface,
          ),
          onSubmitted: add,
        )),
        const SizedBox(width: 6),
        SizedBox(
            width: 80,
            child: _DraftField(
              controller: c,
              draftKey: wKey,
              fallback: weightFallback,
              decoration: InputDecoration(
                labelText: Strings.get('marks_weight'),
                isDense: true,
                filled: true,
                fillColor: t.surface,
              ),
              keyboardType:
                  const TextInputType.numberWithOptions(
                      decimal: true),
              onSubmitted: add,
            )),
        const SizedBox(width: 6),
        ElevatedButton.icon(
            onPressed: add,
            icon: const Icon(Icons.add, size: 18),
            label: Text(Strings.get('marks_add'))),
      ],
    );
  }

  List<Widget> _detailPlanned(SubjectSummary summary) {
    final t = tokens;
    final rows = <Widget>[];
    final sorted = summary.planned.toList()
      ..sort((a, b) {
        final da = _plannedDate(a) ?? DateTime(9999);
        final db = _plannedDate(b) ?? DateTime(9999);
        return da.compareTo(db);
      });
    for (final m in sorted) {
      final day = _plannedDate(m);
      final weight = formatWeight(parseWeight(m['Weight']));
      final caption = '${m['Caption'] ?? ''}'.trim().isEmpty
          ? Strings.get('marks_planned_test')
          : '${m['Caption'] ?? ''}'.trim();
      rows.add(Row(
        children: [
          Icon(Icons.event_outlined,
              size: 16, color: t.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(caption,
                    style: TextStyle(
                        color: t.text,
                        fontSize: t.fsSmall,
                        fontWeight: FontWeight.bold)),
                Text(
                    '${day == null ? '?' : czDayYear(day)} · ${Strings.get('marks_weight')} $weight',
                    style: TextStyle(
                        color: t.faint,
                        fontSize: t.fsTiny)),
              ],
            ),
          ),
          TextButton(
              onPressed: () => controller.usePlannedWeight(
                  summary.name, weight),
              child: Text(Strings.get('marks_use_weight'),
                  style: TextStyle(
                      color: t.accent,
                      fontSize: t.fsSmall))),
        ],
      ));
    }
    return rows;
  }
}

class _TrendChartPainter extends CustomPainter {
  final List<double> ratios;
  final List<Color> dotColors;
  final Color lineColor;
  final Color fillColor;
  final Color gridColor;
  final Color surfaceColor;

  const _TrendChartPainter({
    required this.ratios,
    required this.dotColors,
    required this.lineColor,
    required this.fillColor,
    required this.gridColor,
    required this.surfaceColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (ratios.isEmpty || size.width <= 0 || size.height <= 0) return;
    const padH = 6.0;
    const padV = 8.0;
    final plotW = (size.width - padH * 2).clamp(1.0, double.infinity);
    final plotH = (size.height - padV * 2).clamp(1.0, double.infinity);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;
    for (final frac in [0.0, 0.5, 1.0]) {
      final y = padV + plotH * frac;
      canvas.drawLine(Offset(padH, y), Offset(padH + plotW, y), gridPaint);
    }

    final pts = <Offset>[];
    for (var i = 0; i < ratios.length; i++) {
      final x = ratios.length == 1
          ? padH + plotW / 2
          : padH + (i * plotW / (ratios.length - 1));
      final y = padV + plotH * (1.0 - ratios[i]);
      pts.add(Offset(x, y));
    }

    if (pts.length >= 2) {
      final bottomY = padV + plotH;
      final fillPath = Path()
        ..moveTo(pts.first.dx, bottomY)
        ..lineTo(pts.first.dx, pts.first.dy);
      final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final p in pts.skip(1)) {
        fillPath.lineTo(p.dx, p.dy);
        linePath.lineTo(p.dx, p.dy);
      }
      fillPath
        ..lineTo(pts.last.dx, bottomY)
        ..close();
      canvas.drawPath(fillPath, Paint()..color = fillColor);
      canvas.drawPath(
        linePath,
        Paint()
          ..color = lineColor
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    final bgPaint = Paint()..color = surfaceColor;
    for (var i = 0; i < pts.length; i++) {
      canvas.drawCircle(pts[i], 5.0, bgPaint);
      canvas.drawCircle(pts[i], 3.5, Paint()..color = dotColors[i]);
    }
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter old) {
    if (old.lineColor != lineColor ||
        old.fillColor != fillColor ||
        old.gridColor != gridColor ||
        old.surfaceColor != surfaceColor ||
        old.ratios.length != ratios.length ||
        old.dotColors.length != dotColors.length) {
      return true;
    }
    for (var i = 0; i < ratios.length; i++) {
      if (old.ratios[i] != ratios[i] || old.dotColors[i] != dotColors[i]) {
        return true;
      }
    }
    return false;
  }
}

/// A text field whose text lives in the marks drafts: typing survives
/// rebuilds (one controller per field, disposed with it), and a draft set
/// elsewhere (the "use planned weight" button, a cleared form) shows up.
class _DraftField extends StatefulWidget {
  final MarksController controller;
  final String draftKey;
  final String fallback;
  final InputDecoration decoration;
  final TextInputType? keyboardType;
  final bool autofocus;
  final VoidCallback onSubmitted;

  const _DraftField({
    required this.controller,
    required this.draftKey,
    this.fallback = '',
    required this.decoration,
    this.keyboardType,
    this.autofocus = false,
    required this.onSubmitted,
  });

  @override
  State<_DraftField> createState() => _DraftFieldState();
}

class _DraftFieldState extends State<_DraftField> {
  late final TextEditingController _text = TextEditingController(
      text: widget.controller.draft(widget.draftKey, widget.fallback));

  @override
  void didUpdateWidget(_DraftField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final want = widget.controller.draft(widget.draftKey, widget.fallback);
    if (want != _text.text) {
      _text.value = TextEditingValue(
          text: want, selection: TextSelection.collapsed(offset: want.length));
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _text,
        autofocus: widget.autofocus,
        decoration: widget.decoration,
        keyboardType: widget.keyboardType,
        onChanged: (v) => widget.controller.setDraft(widget.draftKey, v),
        onSubmitted: (_) => widget.onSubmitted(),
      );
}
