// Bridges [AppState] (Riverpod) to [TimetableController] / [TimetableView].
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/app_state.dart';

import '../common/app_tokens.dart';
import '../common/widget_tip.dart';
import 'timetable_controller.dart';
import 'timetable_view.dart';

/// Builds a [TimetableController] populated from [s] and wired so
/// week navigation, view toggles and expanded day cards mutate [s].
TimetableController timetableControllerFor(AppState s) {
  final c = TimetableController();
  c.timetable = {
    for (final e in s.timetable().entries)
      e.key: List<Object?>.of(e.value),
  };
  c.stableBaseline = s.stableBaseline();
  c.stableComplete = s.stableComplete();
  c.demoMode = s.demoMode;
  c.timetableMondayIso = s.timetableMondayIso;
  c.timetableView = s.timetableView == 'list' ? 'list' : 'table';
  c.showStableTimetable = s.showStableTimetable;
  c.listStyle =
      s.get('timetable_list_style', 'day') == 'week' ? 'week' : 'day';
  c.tableStyle = s.get('timetable_table_style', 'compact') == 'detailed'
      ? 'detailed'
      : 'compact';
  c.expandedDays.addAll(s.expandedDays);

  c.goTimetableWeekHook = s.goTimetableWeek;
  c.setTimetableViewHook = s.setTimetableView;
  c.setShowStableHook = s.setShowStable;
  c.setDayExpandedHook = s.setDayExpanded;
  return c;
}

/// Live Riverpod-backed Timetable screen.
class LiveTimetableView extends ConsumerWidget {
  final AppTokens? tokens;
  final bool narrow;
  final DateTime? now;

  const LiveTimetableView({
    super.key,
    this.tokens,
    this.narrow = false,
    this.now,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStateProvider);
    final tok = tokens ?? s.appTokens;
    final controller = timetableControllerFor(s);
    final hasData = controller.weeks().isNotEmpty;
    if (hasData) {
      s.tutorialOffer('timetable');
    }
    return TimetableView(
      controller: controller,
      tokens: tok,
      narrow: narrow,
      now: now,
      updatedLabel: s.updatedLabelFor('timetable'),
      tip: hasData && s.widgetTipVisible('timetable')
          ? WidgetTip(
              kind: 'timetable',
              tok: tok,
              onDismiss: () => s.hideWidgetTip('timetable'),
            )
          : null,
    );
  }
}
