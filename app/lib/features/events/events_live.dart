// Bridges [AppState] (Riverpod) to [EventsController] / [EventsView].
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:strakalari_core/strakalari_core.dart' as core;

import '../../controllers/app_state.dart';
import '../../l10n/strings.dart';
import '../../widgets/app_widgets.dart' as w;
import 'events_controller.dart';
import 'events_view.dart';

/// [EventsSource] over this account's Bakaláři session.
class LiveEventsSource implements EventsSource {
  final AppState state;
  Future<void> _queue = Future<void>.value();
  LiveEventsSource(this.state);

  /// One request at a time, so switching the filter mid-load does not
  /// collide with itself on the session lock.
  Future<T?> _serialized<T>(Future<T?> Function() fn) {
    final prev = _queue;
    final done = Completer<void>();
    _queue = done.future;
    return prev.catchError((_) {}).then((_) async {
      try {
        return await fn();
      } finally {
        if (!done.isCompleted) done.complete();
      }
    });
  }

  @override
  Future<List<core.SchoolEvent>?> load({
    required DateTime from,
    required DateTime to,
    required bool onlyMine,
  }) =>
      _serialized(() => state.withBakalariClient((c) =>
          c.fetchSchoolEvents(from: from, to: to, onlyMine: onlyMine)));
}

/// Live Riverpod-backed Plán akcí screen.
class LiveEventsView extends ConsumerStatefulWidget {
  final bool narrow;
  const LiveEventsView({super.key, this.narrow = false});

  @override
  ConsumerState<LiveEventsView> createState() => _LiveEventsViewState();
}

class _LiveEventsViewState extends ConsumerState<LiveEventsView> {
  EventsController _controllerFor(AppState s) {
    // Kept on the state so leaving the screen does not reload it; an
    // account switch drops it.
    final kept = s.eventsScreen;
    if (kept is EventsController) return kept;
    final cached = s.data['school_events'];
    final c = EventsController(LiveEventsSource(s),
        cachedMine:
            cached == null ? null : core.schoolEventsFromCache(cached));
    s.eventsScreen = c;
    s.eventsDispose = c.dispose;
    // Not in this build: loading notifies its listeners.
    Future.microtask(c.ensureLoaded);
    return c;
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStateProvider);
    final tok = s.appTokens;
    if (!s.komensAvailable) {
      return ListView(
        padding: EdgeInsets.zero,
        children: [
          w.HeaderRow(
              heading: Strings.get('nav_events'), updated: '', tok: tok),
          w.EmptyState(text: Strings.get('need_credentials'), tok: tok),
        ],
      );
    }
    return EventsView(controller: _controllerFor(s), tokens: tok);
  }
}
