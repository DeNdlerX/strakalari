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

  /// How the timetable's list looks, and (phones only) which table.
  Widget _timetableCard(BuildContext context) {
    final c = controller;
    final tok = AppTokens.of(Theme.of(context).brightness);
    Widget option(String key, String value, String current, IconData icon,
        String title, String hint) {
      final selected = value == current;
      return InkWell(
        key: ValueKey('$key-$value'),
        onTap: () => c.save({key: value}),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: selected ? tintColor(tok.accent, 0.10) : null,
            border: Border.all(
                color: selected ? tok.accent : tok.border,
                width: selected ? 1.5 : 1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            spacing: 12,
            children: [
              Icon(icon, color: selected ? tok.accent : tok.muted),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            color: tok.text,
                            fontSize: tok.fsBody,
                            fontWeight: FontWeight.w600)),
                    Text(hint,
                        style:
                            TextStyle(color: tok.faint, fontSize: tok.fsSmall)),
                  ],
                ),
              ),
              Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: selected ? tok.accent : tok.faint,
                  size: 20),
            ],
          ),
        ),
      );
    }

    final listStyle =
        '${c.get('timetable_list_style', 'day')}' == 'week' ? 'week' : 'day';
    final phoneTable = '${c.get('timetable_phone_table', 'fit')}' == 'detailed'
        ? 'detailed'
        : 'fit';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          spacing: 10,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CardTitle(Strings.get('timetable_title')),
            _Hint(Strings.get('tt_settings_hint')),
            if (narrow) ...[
              const SizedBox(height: 4),
              Text(Strings.get('tt_phone_table'),
                  style: TextStyle(
                      color: tok.muted,
                      fontSize: tok.fsSmall,
                      fontWeight: FontWeight.w600)),
              option(
                  'timetable_phone_table',
                  'fit',
                  phoneTable,
                  Icons.grid_on_outlined,
                  Strings.get('tt_table_fit'),
                  Strings.get('tt_table_fit_hint')),
              option(
                  'timetable_phone_table',
                  'detailed',
                  phoneTable,
                  Icons.view_week_outlined,
                  Strings.get('tt_table_detailed'),
                  Strings.get('tt_table_detailed_hint')),
            ],
            const SizedBox(height: 4),
            Text(Strings.get('tt_list_style'),
                style: TextStyle(
                    color: tok.muted,
                    fontSize: tok.fsSmall,
                    fontWeight: FontWeight.w600)),
            option(
                'timetable_list_style',
                'day',
                listStyle,
                Icons.view_day_outlined,
                Strings.get('tt_list_day'),
                Strings.get('tt_list_day_hint')),
            option(
                'timetable_list_style',
                'week',
                listStyle,
                Icons.view_agenda_outlined,
                Strings.get('tt_list_week'),
                Strings.get('tt_list_week_hint')),
          ],
        ),
      ),
    );
  }

  static const Map<String, IconData> _barRouteIcons = {
    'today': Icons.home_outlined,
    'timetable': Icons.calendar_month_outlined,
    'komens': Icons.mail_outline,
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
