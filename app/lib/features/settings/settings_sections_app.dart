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
      // Only phones and small windows have a bottom bar.
      if (narrow) _barTabsCard(),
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

  /// Which screens sit in the phone's bottom bar; the rest go under More.
  Widget _barTabsCard() {
    final c = controller;
    final bar = barTabsFrom(c.get('narrow_tabs'));
    void toggle(String route, bool on) {
      final next = on ? [...bar, route] : bar.where((r) => r != route);
      c.save({'narrow_tabs': barTabsFrom(next.toList())});
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CardTitle(Strings.get('bar_tabs')),
            _Hint(Strings.get('bar_tabs_hint')),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final route in barChoices)
                  FilterChip(
                    key: Key('settings:bar:$route'),
                    label: Text(Strings.get('nav_$route')),
                    selected: bar.contains(route),
                    // Keep at least one screen, and no more than fit.
                    onSelected: bar.contains(route)
                        ? (bar.length > 1 ? (v) => toggle(route, v) : null)
                        : (bar.length < maxBarTabs
                            ? (v) => toggle(route, v)
                            : null),
                  ),
              ],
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
