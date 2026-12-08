import '../../l10n/strings.dart';
import 'package:flutter/material.dart';

import '../../widgets/app_widgets.dart' as w;
import '../../widgets/marks_bands_card.dart';

import '../../tutorial/tutorial_ui.dart';
import '../common/app_tokens.dart';
import '../common/format.dart' hide parseCzDate;
import 'package:strakalari_core/strakalari_core.dart';
import 'marks_controller.dart';

part 'marks_detail.dart';

/// Marks (Známky) screen.
///
/// Left: one card per subject (average, estimated final grade, trend,
/// newest marks). Right: an overview (latest and planned marks, the
/// percent → grade bands) or, once a subject is picked, its detail:
/// every mark with topic and weight, the running-average trend, a
/// "what do I need" solver and the predictor. Scales (1–5 vs percent)
/// are autodetected per subject and can be switched globally or per
/// subject. Stateless; state lives in [MarksController] via
/// [ListenableBuilder].
class MarksView extends StatelessWidget {
  final MarksController controller;
  final AppTokens tokens;
  final bool narrow;

  static const double panelWidth = 380;
  static const int maxChips = 14;

  const MarksView({
    super.key,
    required this.controller,
    required this.tokens,
    this.narrow = false,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final c = controller;
    final t = tokens;
final hasGrades = c.grades.isNotEmpty;
    if (!hasGrades) {
      return ListView(
        padding: EdgeInsets.zero,
        children: [
          _headerRow(context, false),
          SizedBox(height: t.gap),
          w.EmptyState(text: Strings.get('no_data'), tok: t),
          if (c.demoMode)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(Strings.get('need_credentials'),
                  style: TextStyle(
                      color: t.faint, fontSize: t.fsSmall)),
            ),
        ],
      );
    }
    final bands = c.marksBands();
    final items = c.summaries();
    final selected = c.selected();
    if (narrow) {
      // Phone: a picked subject replaces the list (its close button
      // returns to it) instead of a side panel.
      final blocks = <Widget>[_headerRow(context, true)];
      if (selected != null) {
        blocks.addAll(_detail(context, selected, bands));
      } else {
        if (!c.hasPresetScale) blocks.add(_scaleToggle());
        blocks.add(_stats(items, bands));
        final banner = _predictionBanner(context);
        if (banner != null) blocks.add(banner);
        blocks.add(Wrap(
          spacing: t.gap,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(Strings.format('marks_subjects_n', {'n': items.length}),
                style: TextStyle(
                    color: t.text,
                    fontSize: t.fsSmall,
                    fontWeight: FontWeight.bold)),
            _sortToggle(),
          ],
        ));
        final sortedItems = c.sorted(items, c.marksSort(), bands);
        final cards = [
          for (var i = 0; i < sortedItems.length; i++)
            if (i == 0)
              TutorialAnchor(
                anchorKey: 'marks_subject',
                child: _subjectCard(context, sortedItems[i], bands),
              )
            else
              _subjectCard(context, sortedItems[i], bands),
        ];
        blocks.addAll(cards);
        blocks.addAll(_overview(context, items, bands));
      }
      blocks.add(const SizedBox(height: 24));
      return ListView(
        // The list and a subject's detail scroll on their own: the detail
        // opens at its top, and the list keeps its place for the way back.
        key: selected == null
            ? const PageStorageKey('marks_phone_list')
            : ValueKey('marks_phone_detail:${selected.name}'),
        padding: EdgeInsets.zero,
        children: [
          for (var i = 0; i < blocks.length; i++) ...[
            blocks[i],
            if (i != blocks.length - 1)
              SizedBox(height: t.gap / 2 + 2),
          ],
        ],
      );
    }
    final sortedItems = c.sorted(items, c.marksSort(), bands);
    final cards = [
      for (var i = 0; i < sortedItems.length; i++)
        if (i == 0)
          TutorialAnchor(
            anchorKey: 'marks_subject',
            child: _subjectCard(context, sortedItems[i], bands),
          )
        else
          _subjectCard(context, sortedItems[i], bands),
    ];
    return Padding(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _headerRow(context, true),
          SizedBox(height: t.gap),
          _stats(items, bands),
          if (_predictionBanner(context) != null) ...[
            SizedBox(height: t.gap / 2),
            _predictionBanner(context)!,
          ],
          SizedBox(height: t.gap / 2),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                              Strings.format('marks_subjects_n',
                                  {'n': items.length}),
                              style: TextStyle(
                                  color: t.text,
                                  fontSize: t.fsSmall,
                                  fontWeight: FontWeight.bold)),
                          _sortToggle(),
                        ],
                      ),
                      SizedBox(height: t.gap / 2),
                      Expanded(
                        child: ListView(
                          children: [
                            ...cards,
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: t.gap),
                SizedBox(
                  width: w.sidePanelWidth(context, panelWidth),
                  child: ListView(
                    children: [
                      ...(selected != null
                          ? _detail(context, selected, bands)
                          : _overview(context, items, bands)),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // -- header ------------------------------------------------------------------

  Widget _headerRow(BuildContext context, bool hasGrades) {
    return w.HeaderRow(
      heading: Strings.get('marks_title'),
      updated: controller.updatedLabel,
      tok: tokens,
      actions: [
        if (hasGrades && !narrow && !controller.hasPresetScale) _scaleToggle(),
      ],
    );
  }

  Widget _scaleToggle() {
    final c = controller;
    return TutorialAnchor(
      anchorKey: 'marks_scale',
      child: SegmentedButton<String>(
        segments: [
          ButtonSegment(
              value: 'auto',
              icon: const Icon(Icons.auto_awesome_outlined),
              label: Text(Strings.get('marks_scale_auto'))),
          ButtonSegment(
              value: 'grade',
              label: Text(Strings.get('marks_scale_grade'))),
          ButtonSegment(
              value: 'percent',
              label: Text(Strings.get('marks_scale_percent'))),
        ],
        selected: {c.marksScale()},
        onSelectionChanged: (sel) =>
            c.setMarksScale(sel.first),
        showSelectedIcon: false,
      ),
    );
  }

  Widget _sortToggle() {
    final c = controller;
return SegmentedButton<String>(
      segments: [
        ButtonSegment(
            value: 'name', label: Text(Strings.get('marks_sort_name'))),
        ButtonSegment(
            value: 'average',
            label: Text(Strings.get('marks_sort_average'))),
        ButtonSegment(
            value: 'recent',
            label: Text(Strings.get('marks_sort_recent'))),
      ],
      selected: {c.marksSort()},
      onSelectionChanged: (sel) =>
          c.setMarksSort(sel.first),
      showSelectedIcon: false,
    );
  }

  Widget _stats(List<SubjectSummary> items, List<double> bands) {
    final c = controller;
final predicting = items.any((x) => x.predicting);
    final (avg, avgScale) = c.overall(items, bands);
    final report = c.reportEstimate(items, bands);
    final nMarks =
        items.map((x) => x.realCount).fold(0, (a, b) => a + b);
    final nNew = items.map((x) => x.newCount).fold(0, (a, b) => a + b);
    final suffix = predicting
        ? ' · ${Strings.get('marks_predicted_short')}'
        : '';
    final cards = [
      w.StatCard(
          label: '${Strings.get('marks_average')}$suffix',
          value: formatValue(avg, avgScale),
          tok: tokens,
          kind: kindFor(avg, avgScale, bands)),
      w.StatCard(
          label: '${Strings.get('marks_report')}$suffix',
          value: report == null ? '—' : report.toStringAsFixed(2),
          tok: tokens,
          kind: kindFor(report, 'grade', bands)),
      w.StatCard(
          label: Strings.get('marks_total'), value: '$nMarks', tok: tokens),
      w.StatCard(
          label: Strings.get('marks_new'),
          value: '$nNew',
          tok: tokens,
          kind: nNew > 0 ? 'ok' : 'info'),
    ];
    // Port of `components.stat_row`: side by side, two per line on a
    // phone (four across leave no room for their labels).
    final Widget row;
    if (!narrow || cards.length <= 3) {
      row = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: tokens.gap,
          children: cards);
    } else {
      final half = tokens.gap ~/ 2;
      row = Column(
        spacing: half.toDouble(),
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < cards.length; i += 2)
            Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: half.toDouble(),
                children: cards.sublist(i, i + 2)),
        ],
      );
    }
    return TutorialAnchor(anchorKey: 'marks_stats', child: row);
  }

  Widget? _predictionBanner(BuildContext context) {
    final c = controller;
    final t = tokens;
final changed = [
      for (final x in c.summaries())
        if (x.predicting) x
    ];
    if (changed.isEmpty) return null;
    return Card(
      color: tintColor(t.accent, 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radiusMd),
        side: BorderSide(color: tintColor(t.accent, 0.5)),
      ),
      child: Padding(
        padding:
            EdgeInsets.symmetric(horizontal: t.pad, vertical: 10),
        child: Row(
          children: [
            Icon(Icons.science_outlined,
                color: t.accent, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      Strings.format('marks_prediction_on',
                          {'n': changed.length}),
                      style: TextStyle(
                          color: t.text,
                          fontWeight: FontWeight.bold)),
                  Text(Strings.get('marks_prediction_hint'),
                      style: TextStyle(
                          color: t.muted,
                          fontSize: t.fsSmall)),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: () => c.predictReset(),
              icon: const Icon(Icons.restart_alt, size: 18),
              label: Text(Strings.get('marks_reset_all')),
            ),
          ],
        ),
      ),
    );
  }

  // -- subject list ---------------------------------------------------------------

  Widget _subjectCard(BuildContext context, SubjectSummary summary,
      List<double> bands) {
    final c = controller;
    final t = tokens;
final selected = c.selectedSubject == summary.name;
    final avgKind = kindFor(summary.current, summary.scale, bands);

    final subParts = [
      Strings.format('marks_count', {'n': summary.realCount})
    ];
    if (summary.lastDate != null) {
      subParts.add(Strings.format(
          'marks_last', {'day': czDay(summary.lastDate)}));
    }
    // A school preset forces every subject's scale: nothing to point out.
    if (summary.forced && !controller.hasPresetScale) {
      subParts.add(Strings.get(summary.scale == 'grade'
          ? 'marks_scale_grade'
          : 'marks_scale_percent'));
    }
    final quarterly = _quarterlyBadge(summary);
    final titleRow = Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(summary.name,
            style: TextStyle(
                color: t.text,
                fontWeight: FontWeight.bold,
                fontSize: t.fsBody)),
        ?quarterly,
        if (summary.newCount > 0)
          _badge(
              Strings.format(
                  summary.newCount == 1
                      ? 'marks_new_badge_one'
                      : summary.newCount <= 4
                          ? 'marks_new_badge'
                          : 'marks_new_badge_many',
                  {'n': summary.newCount}),
              'ok'),
      ],
    );
    final titleCol = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          titleRow,
          Text(subParts.join(' · '),
              style:
                  TextStyle(color: t.faint, fontSize: t.fsSmall)),
        ],
      ),
    );

    final right = <Widget>[];
    final up = c.improving(summary);
    if (up != null) {
      right.add(Tooltip(
        message: Strings.get(up ? 'marks_trend_up' : 'marks_trend_down'),
        child: Icon(
          up ? Icons.trending_up : Icons.trending_down,
          size: 18,
          color: up ? t.green : t.red,
        ),
      ));
    }
    if (summary.predicting && summary.average != null) {
      right.add(Text(formatValue(summary.average, summary.scale),
          style:
              TextStyle(color: t.faint, fontSize: t.fsSmall)));
      right.add(Icon(Icons.arrow_forward,
          size: 14, color: t.faint));
    }
    right.add(_badge(
        formatValue(summary.current, summary.scale), avgKind));
    right.add(Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: avgKind != 'info'
            ? tintColor(statusColor(avgKind, t), 0.14)
            : t.overlay,
      ),
      child: Text(c.finalText(summary, bands),
          style: TextStyle(
              fontSize: t.fsSection,
              fontWeight: FontWeight.bold,
              color: avgKind != 'info'
                  ? statusColor(avgKind, t)
                  : t.muted)),
    ));

    final hasPct = c.subjectHasPct(summary);
    final shown = [
      for (final r in summary.rows)
        if (r.state != 'removed') r
    ];
    final chips = <Widget>[];
    if (shown.length > maxChips) {
      chips.add(Text('+${shown.length - maxChips}',
          style:
              TextStyle(color: t.faint, fontSize: t.fsSmall)));
    }
    chips.addAll([
      for (final r in shown.skip(
          shown.length > maxChips ? shown.length - maxChips : 0))
        _chip(
            c.markLabel(r.mark, r.raw, summary.scale, hasPct),
            c.rowKind(summary, r, bands),
            c.rowKind(summary, r, bands) == 'info'
                ? null
                : _markTooltip(r),
            hypothetical:
                r.state == 'added' || r.state == 'edited'),
    ]);
    if (summary.planned.isNotEmpty) {
      chips.add(Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.event_outlined, size: 13, color: t.accent),
          const SizedBox(width: 3),
          Text(
              Strings.format('marks_planned_count',
                  {'n': summary.planned.length}),
              style:
                  TextStyle(color: t.accent, fontSize: t.fsTiny)),
        ],
      ));
    }

    return Card(
      key: ValueKey('marks:subject:${summary.name}'),
      color:
          selected ? tintColor(t.accent, 0.08) : t.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radiusMd),
        side: BorderSide(
            color: selected ? t.accent : t.border,
            width: selected ? 2 : 1),
      ),
      child: InkWell(
        onTap: () => c.selectSubject(summary.name),
        borderRadius: BorderRadius.circular(t.radiusMd),
        child: Padding(
          padding: EdgeInsets.all(t.pad - (selected ? 1 : 0)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [titleCol, ...right]),
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: chips),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget? _quarterlyBadge(SubjectSummary summary) {
    final c = controller;
final entry = c.quarterlyMarks[summary.name];
    if (entry == null) return null;
    final grade = '${entry['Grade'] ?? ''}'.trim();
    if (grade.isEmpty) return null;
    final raw = parseRaw(grade);
    final kind = raw != null && raw.kind != 'percent'
        ? kindFor(raw.value, 'grade')
        : 'info';
    final note = '${entry['Note'] ?? ''}'.trim();
    return Tooltip(
      message:
          '${Strings.get('marks_quarterly_tooltip')}${note.isNotEmpty ? '\n$note' : ''}',
      child: _badge(
          Strings.format('marks_quarterly', {'mark': grade}), kind),
    );
  }

  String _markTooltip(MarkRow row) {
final mark = row.mark;
    final parts = [
      '${mark['Caption'] ?? ''}'.trim(),
      '${Strings.get('marks_weight')} ${formatWeight(row.weight)}',
      if ('${mark['Date'] ?? ''}'.isNotEmpty)
        czDayYear(mark['Date']),
    ];
    return parts.where((p) => p.isNotEmpty).join(' · ');
  }

  Widget _chip(String text, String kind, String? tooltip,
      {bool hypothetical = false, bool faded = false}) {
    final t = tokens;
    final color =
        kind == 'info' ? t.muted : statusColor(kind, t);
    return Tooltip(
      message: tooltip ?? '',
      child: Opacity(
        opacity: faded ? 0.4 : 1.0,
        child: Container(
          padding: const EdgeInsets.symmetric(
              horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: tintColor(
                hypothetical ? t.accent : color, 0.10),
            border: Border.all(
                color: tintColor(
                    hypothetical ? t.accent : color, 0.45)),
            borderRadius: BorderRadius.circular(t.radiusSm),
          ),
          child: Text(text,
              style: TextStyle(
                  color: color,
                  fontSize: t.fsSmall,
                  fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }

  Widget _badge(String text, String kind) {
    return _chip(text, kind, null);
  }

  // -- right panel: overview ----------------------------------------------------------

  List<Widget> _overview(BuildContext context,
      List<SubjectSummary> items, List<double> bands) {
final out = <Widget>[
      Row(
        children: [
          Icon(Icons.touch_app_outlined,
              size: 18, color: tokens.faint),
          const SizedBox(width: 8),
          Expanded(
              child: Text(Strings.get('marks_pick_hint'),
                  style: TextStyle(
                      color: tokens.muted,
                      fontSize: tokens.fsSmall))),
        ],
      ),
      _recentMarks(context, items, bands),
    ];
    final planned = _plannedMarks(context, items);
    if (planned != null) out.add(planned);
    if (!controller.hasPresetBands) out.add(_bandsCard(context));
    return out;
  }

  Widget _recentMarks(BuildContext context,
      List<SubjectSummary> items, List<double> bands) {
    final c = controller;
    final t = tokens;
final entries = <(DateTime, SubjectSummary, MarkRow)>[];
    for (final summary in items) {
      for (final r in summary.rows) {
        if ((r.state == 'real' ||
                r.state == 'edited' ||
                r.state == 'removed') &&
            r.date != null) {
          entries.add((r.date!, summary, r));
        }
      }
    }
    entries.sort((a, b) => b.$1.compareTo(a.$1));
    final rows = <Widget>[];
    for (final (day, summary, r) in entries.take(8)) {
      final source =
          r.state == 'edited' && r.original != null
              ? r.original!
              : r.mark;
      final raw = parseRaw(
          source['Grade'], source['Points']);
      final hasPct = c.subjectHasPct(summary);
      final value = resolve(
          raw, summary.scale, hasPct, bands);
      final caption = '${source['Caption'] ?? ''}'.trim();
      rows.add(InkWell(
        onTap: () => c.selectSubject(summary.name),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                child: _chip(
                    c.markLabel(source, raw, summary.scale, hasPct),
                    kindFor(value, summary.scale, bands),
                    null),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(summary.name,
                        style: TextStyle(
                            color: t.text,
                            fontSize: t.fsSmall,
                            fontWeight: FontWeight.bold)),
                    Text(
                        [
                          caption,
                          czDay(day),
                          '${Strings.get('marks_weight')} ${formatWeight(r.weight)}'
                        ].where((p) => p.isNotEmpty).join(' · '),
                        style: TextStyle(
                            color: t.faint,
                            fontSize: t.fsTiny)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ));
    }
    if (rows.isEmpty) {
      rows.add(Text(Strings.get('marks_no_recent'),
          style: TextStyle(
              color: t.muted, fontSize: t.fsSmall)));
    }
    return _section(Strings.get('marks_recent'), rows,
        icon: Icons.history);
  }

  Widget? _plannedMarks(
      BuildContext context, List<SubjectSummary> items) {
    final c = controller;
    final t = tokens;
final entries = <(DateTime?, SubjectSummary, Map<String, Object?>)>[];
    for (final summary in items) {
      for (final m in summary.planned) {
        entries.add((_plannedDate(m), summary, m));
      }
    }
    if (entries.isEmpty) return null;
    entries.sort((a, b) {
      final da = a.$1 ?? DateTime(9999);
      final db = b.$1 ?? DateTime(9999);
      return da.compareTo(db);
    });
    return _section(
        Strings.get('marks_planned'),
        [
          for (final (day, summary, m) in entries)
            InkWell(
              onTap: () => c.selectSubject(summary.name),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(
                      width: 52,
                      child: Text(
                          day == null ? '?' : czDay(day),
                          style: TextStyle(
                              color: t.accent,
                              fontSize: t.fsSmall,
                              fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(summary.name,
                              style: TextStyle(
                                  color: t.text,
                                  fontSize: t.fsSmall,
                                  fontWeight: FontWeight.bold)),
                          Text(
                              '${'${m['Caption'] ?? ''}'.trim().isEmpty ? Strings.get('marks_planned_test') : '${m['Caption'] ?? ''}'.trim()} · ${Strings.get('marks_weight')} ${formatWeight(parseWeight(m['Weight']))}',
                              style: TextStyle(
                                  color: t.faint,
                                  fontSize: t.fsTiny)),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => c.usePlannedWeight(
                          summary.name,
                          formatWeight(
                              parseWeight(m['Weight']))),
                      child: Text(Strings.get('marks_use_weight'),
                          style: TextStyle(
                              color: t.accent,
                              fontSize: t.fsSmall)),
                    ),
                  ],
                ),
              ),
            ),
        ],
        icon: Icons.event_outlined);
  }

  DateTime? _plannedDate(Map<String, Object?> mark) =>
      parseCzDate(mark['TestDate'] ?? mark['Date']);

  Widget _bandsCard(BuildContext context) {
    final c = controller;
    final (bands, source) = c.marksBandsSource();
    return MarksBandsCard(
      tokens: tokens,
      bands: bands,
      source: source,
      presetBands: c.presetBands,
      presetTitle: c.presetTitle,
      readDraft: c.draft,
      writeDraft: c.setDraft,
      clearDrafts: c.clearDrafts,
      onSaveBands: (b) => c.setMarksBands(b),
      currentBands: c.marksBands,
      onSnack: _snack,
      sectionBuilder: _section,
    );
  }

  Widget _section(String title, List<Widget> controls,
      {IconData? icon}) {
    final t = tokens;
    return _card(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (icon != null)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(icon,
                    size: 16, color: t.faint),
              ),
            Expanded(
              child: Text(title.toUpperCase(),
                  style: TextStyle(
                      color: t.text,
                      fontSize: t.fsSmall,
                      fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...controls,
      ],
    ));
  }

  Widget _card(Widget child) {
    final t = tokens;
    return Card(
      color: t.card,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.radiusMd),
          side: BorderSide(color: t.border)),
      child: Padding(padding: EdgeInsets.all(t.pad), child: child),
    );
  }

  void _snack(BuildContext context, String message) {
    if (message.isEmpty) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
