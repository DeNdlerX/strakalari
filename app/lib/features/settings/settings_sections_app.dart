part of 'settings_view.dart';

extension _SettingsAppSections on SettingsView {
  // -- appearance ------------------------------------------------------------------------------
  List<Widget> _appearance(BuildContext context) {
    final c = controller;
    final scope = _sharedScopeCaption();
    return [
      ?scope,
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              spacing: 20,
            children: [
              DropdownButtonFormField<String>(
                decoration: InputDecoration(
                    labelText:
                        '${Strings.get('theme_dark')} / ${Strings.get('theme_light')}'),
                initialValue: '${c.get('theme', 'dark')}',
                items: [
                  DropdownMenuItem(
                      value: 'dark', child: Text(Strings.get('theme_dark'))),
                  DropdownMenuItem(
                      value: 'light', child: Text(Strings.get('theme_light'))),
                ],
                onChanged: (v) => c.save({'theme': v ?? 'dark'}),
              ),
              DropdownButtonFormField<String>(
                decoration:
                    InputDecoration(labelText: Strings.get('language')),
                initialValue: Strings.lang,
                items: [
                  DropdownMenuItem(
                      value: 'cs', child: Text('Čeština')),
                  DropdownMenuItem(
                      value: 'en', child: Text('English')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    Strings.lang = v;
                    c.save({'language': v});
                  }
                  onChanged?.call();
                },
              ),
              SwitchListTile(
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: Text(
                    "${Strings.get('density')} (${Strings.get('density_compact')})"),
                value: c.get('compact_density', false) == true,
                onChanged: (v) =>
                    c.save({'compact_density': v}),
              ),
            ],
          ),
        ),
      ),
      _timetableCard(context),
      // Only phones and small windows have a bottom bar.
      if (narrow) _barTabsCard(context),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              spacing: 20,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardTitle(Strings.get('tutorials')),
              _Hint(Strings.get('tutorials_hint')),
              SwitchListTile(
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: Text(Strings.get('tutorials_toggle')),
                value: c.get('tutorials_enabled', true) == true,
                onChanged: (v) =>
                    c.save({'tutorials_enabled': v}),
              ),
              OutlinedButton(
                onPressed: () {
                  if (c.save(
                      {'tutorials_done': [], 'tutorials_enabled': true})) {
                    appSnack(context, Strings.get('tutorials_replayed'));
                  } else {
                    appSnack(context, Strings.get('save_failed'));
                  }
                },
                child: Text(Strings.get('tutorials_replay')),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  /// Which timetable table and list to use, picked from two drawings.
  Widget _timetableCard(BuildContext context) {
    final c = controller;
    final tok = AppTokens.of(Theme.of(context).brightness);
    final table = '${c.get('timetable_table_style', 'compact')}' == 'detailed'
        ? 'detailed'
        : 'compact';
    final list =
        '${c.get('timetable_list_style', 'day')}' == 'week' ? 'week' : 'day';
    Widget caption(String text) => Text(text,
        style: TextStyle(
            color: tok.muted,
            fontSize: tok.fsSmall,
            fontWeight: FontWeight.w600));
    // Capped so the drawings keep their shape on a wide window.
    Widget pick(String key, String current, List<(String, String)> options) =>
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Row(
              spacing: 10,
              children: [
                for (final (value, label) in options)
                  Expanded(
                    child: _LayoutTile(
                      key: ValueKey('settings:$key:$value'),
                      label: label,
                      preview: _LayoutPreview(value, tok),
                      selected: value == current,
                      tok: tok,
                      onTap: () => c.save({key: value}),
                    ),
                  ),
              ],
            ),
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          spacing: 10,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CardTitle(Strings.get('timetable_title')),
            caption(Strings.get('view_table')),
            pick('timetable_table_style', table, [
              ('compact', Strings.get('tt_table_compact')),
              ('detailed', Strings.get('tt_table_detailed')),
            ]),
            const SizedBox(height: 4),
            caption(Strings.get('view_list')),
            pick('timetable_list_style', list, [
              ('day', Strings.get('tt_list_day')),
              ('week', Strings.get('tt_list_week')),
            ]),
          ],
        ),
      ),
    );
  }

  static const Map<String, IconData> _barRouteIcons = {
    'today': Icons.home_outlined,
    'timetable': Icons.calendar_month_outlined,
    'komens': Icons.mail_outline,
    'events': Icons.event_note_outlined,
    'absences': Icons.event_busy_outlined,
    'marks': Icons.grade_outlined,
    'lunches': Icons.restaurant_outlined,
    'activity': Icons.history_outlined,
    'more': Icons.menu,
  };

  /// Which screens sit in the phone's bottom bar (and in what order);
  /// the rest go under More.
  Widget _barTabsCard(BuildContext context) {
    final c = controller;
    final tok = AppTokens.of(Theme.of(context).brightness);
    final bar = barTabsFrom(c.get('narrow_tabs'));
    final inactive = [
      for (final r in barChoices)
        if (!bar.contains(r)) r,
    ];
    final isDefault = bar.length == defaultBarTabs.length &&
        [for (var i = 0; i < bar.length; i++) bar[i] == defaultBarTabs[i]]
            .every((eq) => eq);

    void saveBar(List<String> next) {
      c.save({'narrow_tabs': barTabsFrom(next)});
    }

    void addRoute(String route, {int? at}) {
      if (bar.contains(route)) return;
      final next = List<String>.of(bar);
      if (next.length < maxBarTabs) {
        final idx = at == null ? next.length : at.clamp(0, next.length);
        next.insert(idx, route);
      } else if (at != null && at >= 0 && at < next.length) {
        // Dragging an inactive screen onto a full bar slot swaps it in place.
        next[at] = route;
      } else {
        return;
      }
      saveBar(next);
    }

    void removeRoute(String route) {
      if (bar.length <= 1 || !bar.contains(route)) return;
      saveBar(bar.where((r) => r != route).toList());
    }

    void moveRoute(int oldIndex, int newIndex) {
      if (oldIndex < 0 || oldIndex >= bar.length) return;
      final target = newIndex.clamp(0, bar.length - 1);
      if (target == oldIndex) return;
      final next = List<String>.of(bar);
      final moved = next.removeAt(oldIndex);
      next.insert(target, moved);
      saveBar(next);
    }

    void dropOnSlot(String route, int slotIndex) {
      final existing = bar.indexOf(route);
      if (existing >= 0) {
        if (existing == slotIndex) return;
        final next = List<String>.of(bar);
        final moved = next.removeAt(existing);
        next.insert(slotIndex.clamp(0, next.length), moved);
        saveBar(next);
      } else {
        addRoute(route, at: slotIndex);
      }
    }

    Widget dragFeedback(String route) => Material(
          color: Colors.transparent,
          elevation: 6,
          borderRadius: BorderRadius.circular(tok.radiusMd),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: tok.card,
              borderRadius: BorderRadius.circular(tok.radiusMd),
              border: Border.all(color: tok.accent, width: 1.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Icon(_barRouteIcons[route] ?? Icons.apps,
                    size: 18, color: tok.accent),
                Text(
                  Strings.get('nav_$route'),
                  style: TextStyle(
                    color: tok.text,
                    fontSize: tok.fsSmall,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );

    Widget previewSlot(String route, int index) {
      final icon = _barRouteIcons[route] ?? Icons.apps;
      return Expanded(
        child: DragTarget<String>(
          key: Key('settings:bar:preview:$route'),
          onWillAcceptWithDetails: (d) => d.data != route,
          onAcceptWithDetails: (d) => dropOnSlot(d.data, index),
          builder: (context, candidates, _) {
            final hovering = candidates.isNotEmpty;
            final tile = AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              decoration: BoxDecoration(
                color: hovering
                    ? tintColor(tok.accent, 0.22)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(tok.radiusSm),
                border: Border.all(
                  color: hovering ? tok.accent : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 3,
                children: [
                  Icon(icon, size: 18, color: tok.accent),
                  Text(
                    Strings.get('nav_$route'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tok.text,
                      fontSize: tok.fsTiny,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            );
            return Draggable<String>(
              data: route,
              feedback: dragFeedback(route),
              childWhenDragging: Opacity(opacity: 0.35, child: tile),
              child: tile,
            );
          },
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: _CardTitle(Strings.get('bar_tabs'))),
                if (!isDefault)
                  TextButton(
                    key: const Key('settings:bar:reset'),
                    onPressed: () => saveBar(defaultBarTabs),
                    child: Text(Strings.get('bar_tabs_reset')),
                  ),
              ],
            ),
            _Hint(Strings.get('bar_tabs_hint')),
            // Live miniature bottom-bar preview: drag tabs left/right or drop
            // from Under More directly onto any slot.
            Container(
              key: const Key('settings:bar:preview'),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              decoration: BoxDecoration(
                color: tok.surface,
                borderRadius: BorderRadius.circular(tok.radiusMd),
                border: Border.all(color: tok.border),
              ),
              child: Row(
                children: [
                  for (var i = 0; i < bar.length; i++) previewSlot(bar[i], i),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 8, horizontal: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 3,
                        children: [
                          Icon(_barRouteIcons['more'],
                              size: 18, color: tok.muted),
                          Text(
                            Strings.get('nav_more'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tok.muted,
                              fontSize: tok.fsTiny,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              Strings.format('bar_tabs_active', {
                'n': bar.length,
                'max': maxBarTabs,
              }),
              style: TextStyle(
                color: tok.muted,
                fontSize: tok.fsTiny,
                fontWeight: FontWeight.w600,
              ),
            ),
            ReorderableListView.builder(
              key: const Key('settings:bar:list'),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: bar.length,
              onReorderItem: moveRoute,
              proxyDecorator: (child, _, _) => Material(
                color: Colors.transparent,
                elevation: 4,
                borderRadius: BorderRadius.circular(tok.radiusSm),
                child: child,
              ),
              itemBuilder: (context, i) {
                final route = bar[i];
                final icon = _barRouteIcons[route] ?? Icons.apps;
                return Padding(
                  key: ValueKey('settings:bar:$route'),
                  padding: EdgeInsets.only(bottom: i < bar.length - 1 ? 6 : 0),
                  child: DragTarget<String>(
                    onWillAcceptWithDetails: (d) => d.data != route,
                    onAcceptWithDetails: (d) => dropOnSlot(d.data, i),
                    builder: (context, candidates, _) {
                      final hovering = candidates.isNotEmpty;
                      return Container(
                        decoration: BoxDecoration(
                          color: hovering
                              ? tintColor(tok.accent, 0.16)
                              : tok.surface,
                          borderRadius: BorderRadius.circular(tok.radiusSm),
                          border: Border.all(
                            color: hovering ? tok.accent : tok.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            ReorderableDragStartListener(
                              index: i,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 10),
                                child: Icon(
                                  Icons.drag_handle,
                                  size: 20,
                                  color: tok.muted,
                                ),
                              ),
                            ),
                            Icon(icon, size: 18, color: tok.accent),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                Strings.get('nav_$route'),
                                style: TextStyle(
                                  color: tok.text,
                                  fontSize: tok.fsBody,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            IconButton(
                              key: Key('settings:bar:remove:$route'),
                              icon: Icon(
                                Icons.close,
                                size: 18,
                                color: bar.length > 1 ? tok.muted : tok.faint,
                              ),
                              visualDensity: VisualDensity.compact,
                              onPressed: bar.length > 1
                                  ? () => removeRoute(route)
                                  : null,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
            if (inactive.isNotEmpty)
              DragTarget<String>(
                key: const Key('settings:bar:more_zone'),
                onWillAcceptWithDetails: (d) =>
                    bar.length > 1 && bar.contains(d.data),
                onAcceptWithDetails: (d) => removeRoute(d.data),
                builder: (context, candidates, _) {
                  final hovering = candidates.isNotEmpty;
                  final canAdd = bar.length < maxBarTabs;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: hovering
                          ? tintColor(tok.accent, 0.12)
                          : tok.surface,
                      borderRadius: BorderRadius.circular(tok.radiusSm),
                      border: Border.all(
                        color: hovering ? tok.accent : tok.border,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        Text(
                          Strings.get('bar_tabs_more'),
                          style: TextStyle(
                            color: tok.muted,
                            fontSize: tok.fsTiny,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final route in inactive)
                              Draggable<String>(
                                data: route,
                                feedback: dragFeedback(route),
                                childWhenDragging: Opacity(
                                  opacity: 0.35,
                                  child: ActionChip(
                                    avatar: Icon(
                                      _barRouteIcons[route] ?? Icons.apps,
                                      size: 16,
                                    ),
                                    label: Text(Strings.get('nav_$route')),
                                    onPressed: null,
                                  ),
                                ),
                                child: ActionChip(
                                  key: Key('settings:bar:add:$route'),
                                  avatar: Icon(
                                    _barRouteIcons[route] ?? Icons.apps,
                                    size: 16,
                                    color: canAdd ? tok.accent : tok.muted,
                                  ),
                                  label: Text(Strings.get('nav_$route')),
                                  onPressed: canAdd
                                      ? () => addRoute(route)
                                      : null,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  // -- advanced -------------------------------------------------------------------------------
  List<Widget> _advanced() {
    final c = controller;
    double? fnum(String raw) {
      try {
        return double.parse(raw.replaceAll(',', '.'));
      } catch (_) {
        return null;
      }
    }

    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              spacing: 20,
            children: [
              AutosaveField(
                  controller: c,
                  label: Strings.get('cache_ttl'),
                  draftKey: 'adv:ttl',
                  configKey: 'cache_ttl_hours',
                  fallback: '${c.get('cache_ttl_hours', 24)}',
                  parse: (raw) => fnum(raw) ?? 24.0),
              AutosaveField(
                  controller: c,
                  label: Strings.get('timeout_page'),
                  draftKey: 'adv:page_to',
                  configKey: 'page_load_timeout_s',
                  fallback:
                      '${c.get('page_load_timeout_s', 60.0)}',
                  parse: (raw) => fnum(raw) ?? 60.0),
              const Divider(),
              AutosaveField(
                  controller: c,
                  label: Strings.get('log_file'),
                  draftKey: 'adv:log_file',
                  configKey: 'log_file',
                  fallback: '${c.get('log_file', './log.txt')}'),
              AutosaveField(
                  controller: c,
                  label: Strings.get('blacklist_file'),
                  draftKey: 'adv:blacklist',
                  configKey: 'strava_blacklist',
                  fallback:
                      '${c.get('strava_blacklist', './strava_blacklist.json')}'),
            ],
          ),
        ),
      ),
    ];
  }

  // -- diagnostics ---------------------------------------------------------------------------------
  List<Widget> _diagnostics(BuildContext context) {
    final c = controller;
    final problems = <String>[];
    if (c.validateConfig != null) {
      try {
        problems.addAll(c.validateConfig!());
      } catch (exc) {
        problems.add('${Strings.get('config_problems')}: $exc'.split('\n').first);
      }
    } else {
      // Minimal validation: empty keys / bad reserve type surface here.
      for (final key in c.config.keys) {
        if (key.isEmpty) {
          problems.add('bad key: (empty)');
        }
      }
      final reserve = c.get('absence_plan_reserve_pct');
      if (reserve != null) {
        if (reserve is num) {
          if (reserve < 0) problems.add('absence_plan_reserve_pct');
        } else {
          problems.add('absence_plan_reserve_pct');
        }
      }
    }
    final scope = _sharedScopeCaption();
    return [
      ?scope,
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              spacing: 20,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (c.migrationDegraded)
                Text(
                  Strings.get('account_migration_failed'),
                  key: const Key('diag:migration_failed'),
                  style: TextStyle(
                    color: tokensOf(context).muted,
                    fontSize: tokensOf(context).fsSmall,
                  ),
                ),
              if (problems.isNotEmpty) ...[
                _CardTitle(Strings.get('config_problems')),
                for (final p in problems)
                  Text('• $p',
                      style: TextStyle(color: tokensOf(context).red)),
              ] else
                Text(Strings.get('config_ok'),
                    style: TextStyle(color: tokensOf(context).green)),
              const Divider(),
              Text(
                  '${Strings.get('app_version')} ${c.get('app_version', '')}'),
              OutlinedButton.icon(
                  key: const Key('diag:source_code'),
                  onPressed: () => openUrl(repoUrl),
                  icon: const Icon(Icons.open_in_new),
                  label: Text(Strings.get('source_code'))),
              DropdownButtonFormField<String>(
                decoration: InputDecoration(
                    labelText: Strings.get('update_channel')),
                initialValue: c.updateChannel,
                items: [
                  DropdownMenuItem(
                      value: 'stable',
                      child:
                          Text(Strings.get('update_channel_stable'))),
                  DropdownMenuItem(
                      value: 'beta',
                      child: Text(Strings.get('update_channel_beta'))),
                ],
                onChanged: (v) {
                  if (v != null) {
                    if (!c.changeUpdateChannel(v)) {
                      appSnack(context, Strings.get('save_failed'));
                    }
                  }
                  onChanged?.call();
                },
              ),
              _Hint(Strings.get('update_channel_hint')),
              Text(
                  '${Strings.get('cache_info')} ${c.get('cache_info', '')}'),
              OutlinedButton(
                  onPressed: () {
                    if (c.clearCache()) {
                      appSnack(context, Strings.get('cache_cleared'));
                    } else {
                      appSnack(context, Strings.get('save_failed'));
                    }
                    onChanged?.call();
                  },
                  child: Text(Strings.get('clear_cache'))),
            ],
          ),
        ),
      ),
    ];
  }
}

/// One choice in the Rozvrh card: a drawing of the layout and its name.
class _LayoutTile extends StatelessWidget {
  final String label;
  final Widget preview;
  final bool selected;
  final AppTokens tok;
  final VoidCallback onTap;

  const _LayoutTile({
    super.key,
    required this.label,
    required this.preview,
    required this.selected,
    required this.tok,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
          decoration: BoxDecoration(
            color: selected ? tintColor(tok.accent, 0.10) : null,
            border: Border.all(
                color: selected ? tok.accent : tok.border, width: 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Container(
                height: 64,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                    color: tok.bg, borderRadius: BorderRadius.circular(8)),
                child: preview,
              ),
              const SizedBox(height: 8),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: selected ? tok.text : tok.muted,
                      fontSize: tok.fsBody,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tiny drawing of a timetable layout: `compact`, `detailed`, `day`
/// or `week`. The blue block is a changed lesson, as in the timetable.
class _LayoutPreview extends StatelessWidget {
  final String kind;
  final AppTokens tok;
  const _LayoutPreview(this.kind, this.tok);

  Widget _block({double h = double.infinity, Color? color, double r = 2}) =>
      Container(
        height: h,
        decoration: BoxDecoration(
            color: color ?? tok.border, borderRadius: BorderRadius.circular(r)),
      );

  @override
  Widget build(BuildContext context) {
    final line = tintColor(tok.faint, 0.7);
    final blue = tintColor(tok.accent, 0.5);
    switch (kind) {
      case 'compact':
        // Five days of six short cells, all on the screen.
        return Column(
          spacing: 3,
          children: [
            for (var day = 0; day < 5; day++)
              Expanded(
                child: Row(
                  spacing: 3,
                  children: [
                    for (var p = 0; p < 6; p++)
                      Expanded(
                          child: _block(
                              color: day == 2 && p == 1 ? blue : null)),
                  ],
                ),
              ),
          ],
        );
      case 'detailed':
        // Fewer, wider cells with a name and a line under it; the last
        // column runs off the edge.
        Widget cell(bool changed) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                  color: changed ? blue : tok.border,
                  borderRadius: BorderRadius.circular(3)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  FractionallySizedBox(
                      widthFactor: 0.8, child: _block(h: 4, color: line)),
                  FractionallySizedBox(
                      widthFactor: 0.5, child: _block(h: 3, color: line)),
                ],
              ),
            );
        return Column(
          spacing: 3,
          children: [
            for (var day = 0; day < 3; day++)
              Expanded(
                child: Row(
                  spacing: 3,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 5, child: cell(day == 1)),
                    Expanded(flex: 5, child: cell(false)),
                    Expanded(flex: 2, child: cell(false)),
                  ],
                ),
              ),
          ],
        );
      case 'day':
        // The day strip, then one day's lessons along a line.
        return Column(
          spacing: 4,
          children: [
            Row(
              spacing: 3,
              children: [
                for (var d = 0; d < 5; d++)
                  Expanded(
                      child: _block(
                          h: 10, r: 3, color: d == 2 ? tok.text : null)),
              ],
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 10,
                    child: Center(child: Container(width: 2, color: tok.border)),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      spacing: 3,
                      children: [
                        for (var i = 0; i < 3; i++)
                          Expanded(
                              child: _block(
                                  r: 3, color: i == 1 ? blue : null)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      default:
        // Two folded days, then an open one with its lessons.
        return Column(
          spacing: 3,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _block(h: 7, r: 3),
            _block(h: 7, r: 3),
            const SizedBox(height: 1),
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                  widthFactor: 0.4, child: _block(h: 4, color: line)),
            ),
            Expanded(child: _block(r: 3, color: blue)),
            Expanded(child: _block(r: 3)),
          ],
        );
    }
  }
}
