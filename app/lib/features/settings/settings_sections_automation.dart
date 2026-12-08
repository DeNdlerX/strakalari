part of 'settings_view.dart';

extension _SettingsAutomationSections on SettingsView {
  // -- automation rules ------------------------------------------------------------------
  List<Widget> _rules(BuildContext context) {
    final c = controller;
    const modes = ['auto', 'confirm'];
    String modeLabel(String m) => Strings.get({'auto': 'mode_auto', 'confirm': 'mode_confirm'}[m]!);
    // A saved value from an older version (e.g. `dry_run`) shows as confirm.
    String mode(String key) {
      final v = '${c.get(key, 'confirm')}';
      return modes.contains(v) ? v : 'confirm';
    }
    final scope = _accountScopeCaption();
    return [
      ?scope,
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              spacing: 20,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Hint(Strings.get('automation_disclaimer')),
              SwitchListTile(
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                key: const Key('rule:background_refresh'),
                title: Text(Strings.get('account_bg_refresh')),
                value: c.get('background_refresh', true) != false,
                onChanged: (v) {
                  c.save({'background_refresh': v});
                  onChanged?.call();
                },
              ),
              _Hint(Strings.get('account_bg_refresh_hint')),
              SwitchListTile(
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                key: const Key('rule:pause'),
                title: Text(Strings.get('automation_pause')),
                value: c.automationPaused(),
                onChanged: (v) {
                  c.setAutomationPaused(v);
                  onChanged?.call();
                },
              ),
              _Hint(Strings.get('automation_pause_hint')),
              KeyedSubtree(
                key: ValueKey('tree:rule:excuse_mode:${mode('excuse_mode')}:${c.modeRevision}'),
                child: DropdownButtonFormField<String>(
                  key: const Key('rule:excuse_mode'),
                  decoration: InputDecoration(
                      labelText: Strings.get('excuse_mode_label')),
                  initialValue: mode('excuse_mode'),
                  items: [
                    for (final m in modes)
                      DropdownMenuItem(value: m, child: Text(modeLabel(m))),
                  ],
                  onChanged: (v) async {
                    await c.commitMode('excuse_mode', v ?? 'confirm', 'confirm');
                    onChanged?.call();
                  },
                ),
              ),
              KeyedSubtree(
                key: ValueKey('tree:rule:order_mode:${mode('strava_order_mode')}:${c.modeRevision}'),
                child: DropdownButtonFormField<String>(
                  key: const Key('rule:order_mode'),
                  decoration: InputDecoration(
                      labelText: Strings.get('order_mode_label')),
                  initialValue: mode('strava_order_mode'),
                  items: [
                    for (final m in modes)
                      DropdownMenuItem(value: m, child: Text(modeLabel(m))),
                  ],
                  onChanged: (v) async {
                    await c.commitMode(
                        'strava_order_mode', v ?? 'confirm', 'confirm');
                    onChanged?.call();
                  },
                ),
              ),
              _Hint(Strings.get('automation_modes_hint')),
              SwitchListTile(
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                key: const Key('rule:auto_cancel_lunches'),
                title: Text(Strings.get('auto_cancel_lunches_label')),
                value: c.get('strava_auto_cancel_lunches', true) != false,
                onChanged: (v) {
                  c.save({'strava_auto_cancel_lunches': v});
                  onChanged?.call();
                },
              ),
              _Hint(Strings.get('auto_cancel_lunches_hint')),
              SwitchListTile(
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                key: const Key('rule:auto_unorder_all'),
                title: Text(Strings.get('auto_unorder_all_label')),
                value: c.get('strava_auto_unorder_all', false) == true,
                onChanged: (v) async {
                  await c.commitAutoUnorderAll(v);
                  onChanged?.call();
                },
              ),
              _Hint(Strings.get('auto_unorder_all_hint')),
              _RefreshScheduleSection(
                controller: c,
                sharedScopeCaption: _sharedScopeCaption(),
                onChanged: onChanged,
              ),
              AutosaveField(
                controller: c,
                label: Strings.get('excuse_delay'),
                draftKey: 'rule:delay',
                configKey: 'excuse_delay_days',
                fallback: '${c.get('excuse_delay_days', 2)}',
                parse: (raw) {
                  try {
                    return (double.parse(raw.replaceAll(',', '.')))
                        .toInt()
                        .clamp(0, 1 << 30);
                  } catch (_) {
                    throw FormatException('bad number');
                  }
                },
              ),
              AutosaveField(
                controller: c,
                label: Strings.get('go_back_weeks'),
                draftKey: 'rule:goback',
                configKey: 'go_back_weeks',
                fallback: '${c.get('go_back_weeks', 4)}',
                parse: (raw) {
                  try {
                    return (double.parse(raw.replaceAll(',', '.')))
                        .toInt()
                        .clamp(0, 1 << 30);
                  } catch (_) {
                    throw FormatException('bad number');
                  }
                },
              ),
              AutosaveField(
                controller: c,
                label: Strings.get('go_forward_weeks'),
                draftKey: 'rule:goforward',
                configKey: 'go_forward_weeks',
                fallback: '${c.get('go_forward_weeks', 1)}',
                parse: (raw) {
                  try {
                    return (double.parse(raw.replaceAll(',', '.')))
                        .toInt()
                        .clamp(0, 1 << 30);
                  } catch (_) {
                    throw FormatException('bad number');
                  }
                },
              ),
              AutosaveField(
                key: const Key('rule:cutoff'),
                controller: c,
                label: Strings.get('lunch_cutoff_label'),
                draftKey: 'rule:cutoff',
                configKey: 'lunch_order_cutoff_time',
                fallback:
                    '${c.get('lunch_order_cutoff_time', '')}',
                hint: Strings.get('lunch_cutoff_hint'),
                parse: (raw) {
                  final cleaned = raw.trim();
                  if (cleaned.isNotEmpty &&
                      !SettingsController.isValidCutoff(cleaned)) {
                    throw FormatException(
                        Strings.get('lunch_cutoff_invalid'));
                  }
                  return cleaned;
                },
              ),
            ],
          ),
        ),
      ),
    ];
  }

  // -- browser / background ----------------------------------------------------------------
  List<Widget> _browser(BuildContext context) {
    final c = controller;
    final scope = _sharedScopeCaption();
    if (platform == 'android') {
      return [
        ?scope,
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              spacing: 20,
              children: [
                SwitchListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: Text(Strings.get('run_in_background')),
                  value: c.get('run_in_background', true) == true,
                  onChanged: (v) {
                    c.saveQuiet({'run_in_background': v});
                    onChanged?.call();
                  },
                ),
                _Hint(Strings.get('run_in_background_hint')),
                if (c.get('run_in_background', true) == true &&
                    !c.batteryUnrestricted &&
                    c.openBatterySettings != null) ...[
                  Text(Strings.get('run_in_background_battery'),
                      style: TextStyle(
                          color: tokensOf(context).yellow,
                          fontSize: tokensOf(context).fsSmall)),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('bg:battery'),
                      icon: const Icon(Icons.battery_charging_full),
                      label: Text(Strings.get('run_in_background_battery_open')),
                      onPressed: c.openBatterySettings,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        // `_background_overview`: what the background notification shows.
        BackgroundOverview(controller: c),
      ];
    }
    if (c.storeManaged) {
      // StartupTask is owned by Windows (Settings > Apps > Startup); the
      // HKCU Run toggle has no effect inside the MSIX container. The tray
      // switch stays, like Python's form card (autostart, tray).
      return [
        ?scope,
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              spacing: 20,
              children: [
                _Hint(Strings.get('autostart_store_managed')),
                OutlinedButton.icon(
                    key: const Key('browser:startup-settings'),
                    onPressed: () => openUrl('ms-settings:startupapps'),
                    icon: const Icon(Icons.open_in_new),
                    label:
                        Text(Strings.get('autostart_open_settings'))),
                SwitchListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: Text(Strings.get('minimize_to_tray')),
                  value: c.get('minimize_to_tray', true) == true,
                  onChanged: (v) {
                    c.saveQuiet({'minimize_to_tray': v});
                    onChanged?.call();
                  },
                ),
              ],
            ),
          ),
        ),
      ];
    }
    return [
      ?scope,
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: StatefulBuilder(
            builder: (ctx, setState) {
              var on = c.readAutostart();
              return Column(
                children: [
                  SwitchListTile(
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    key: const Key('browser:autostart'),
                    title: Text(Strings.get('autostart')),
                    value: on,
                    onChanged: (v) {
                      if (c.toggleAutostart(v)) {
                        setState(() => on = v);
                      } else {
                        // Rejected: the switch keeps the old state.
                        setState(() {});
                        appSnack(ctx, Strings.get('autostart_failed'));
                      }
                    },
                  ),
                  SwitchListTile(
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    title: Text(Strings.get('minimize_to_tray')),
                    value: c.get('minimize_to_tray', true) == true,
                    onChanged: (v) {
                      c.saveQuiet({'minimize_to_tray': v});
                      onChanged?.call();
                    },
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ];
  }

  // -- AI ------------------------------------------------------------------------------------------------
  List<Widget> _ai(BuildContext context) {
    final c = controller;
    final tok = tokensOf(context);
    final hasKey = '${c.get('gemini_api_key', '')}'.isNotEmpty;
    final autoOrderOn = '${c.get('strava_order_mode', 'confirm')}' == 'auto';
    final aiAutoOn = c.get('gemini_auto_enabled', false) == true;
    final aiRes = _testResultCard(context, 'ai');
    final sharedScope = _sharedScopeCaption();
    final accScope = _accountScopeCaption();
    final interval = core.clampGeminiInterval(
      c.get('gemini_interval_days', core.geminiIntervalDefault),
    );
    final intervalChoices = <int>[
      1,
      2,
      3,
      7,
      if (!const [1, 2, 3, 7].contains(interval)) interval,
    ]..sort();

    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?accScope,
              SwitchListTile(
                key: const Key('ai:auto_order'),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: Text(Strings.get('lunch_auto_order_switch')),
                value: autoOrderOn,
                onChanged: (v) async {
                  await c.commitMode(
                      'strava_order_mode', v ? 'auto' : 'confirm', 'confirm');
                  onChanged?.call();
                },
              ),
              SwitchListTile(
                key: const Key('ai:auto_enable'),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: Text(Strings.get('ai_auto_enable')),
                value: aiAutoOn,
                onChanged: (v) {
                  c.saveQuiet({'gemini_auto_enabled': v});
                  onChanged?.call();
                },
              ),
              if (aiAutoOn && !autoOrderOn)
                Text(
                  Strings.get('ai_auto_needs_order_mode'),
                  style: TextStyle(color: tok.yellow, fontSize: tok.fsSmall),
                ),
              AutosaveField(
                  controller: c,
                  label: Strings.get('ai_prompt'),
                  draftKey: 'ai:prompt',
                  configKey: 'gemini_prompt',
                  fallback: '${c.get('gemini_prompt', '')}',
                  multiline: true,
                  hint: Strings.get('ai_prompt_hint')),
              if (aiAutoOn) ...[
                AutosaveField(
                  controller: c,
                  label: Strings.get('ai_interval'),
                  draftKey: 'ai:interval',
                  configKey: 'gemini_interval_days',
                  fallback: '$interval',
                  hint: Strings.get('ai_interval_hint'),
                  onSaved: (_) => onChanged?.call(),
                  parse: (raw) {
                    final v = int.tryParse(raw.replaceAll(',', '.'));
                    if (v == null) {
                      throw FormatException('bad number');
                    }
                    return v.clamp(1, 30);
                  },
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final d in intervalChoices)
                      ChoiceChip(
                        key: Key('ai:interval:chip:$d'),
                        label: Text(
                          Strings.format('lunch_interval_days_chip', {'n': d}),
                        ),
                        selected: interval == d,
                        visualDensity: VisualDensity.compact,
                        labelStyle: TextStyle(fontSize: tok.fsTiny),
                        onSelected: (_) {
                          FocusScope.of(context).unfocus();
                          c.clearDrafts('ai:interval');
                          c.save({'gemini_interval_days': d});
                          onChanged?.call();
                        },
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            spacing: 14,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?sharedScope,
              AutosaveField(
                  controller: c,
                  label: Strings.get('gemini_key'),
                  draftKey: 'ai:key',
                  configKey: 'gemini_api_key',
                  password: true,
                  hint: hasKey
                      ? Strings.get('key_saved_hint')
                      : Strings.get('secret_empty')),
              if (!hasKey) _Hint(Strings.get('ai_key_steps')),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                      onPressed: () {
                        final ov = <String, Object?>{};
                        if (c.draft('ai:key').trim().isNotEmpty) {
                          ov['gemini_api_key'] = c.draft('ai:key');
                        }
                        final model = c
                            .draft('ai:model',
                                '${c.get('gemini_model', core.defaultGeminiModel)}')
                            .trim();
                        if (model.isNotEmpty) ov['gemini_model'] = model;
                        final ok = c.testConnection('ai', ov);
                        appSnack(context,
                            Strings.get(ok ? 'testing' : 'already_running'));
                        onChanged?.call();
                      },
                      child: Text(Strings.get('wiz_test_key'))),
                  if (!hasKey)
                    OutlinedButton.icon(
                      onPressed: () => openUrl(aiStudioUrl),
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: Text(Strings.get('ai_key_link')),
                    ),
                  if (hasKey)
                    OutlinedButton(
                      onPressed: () {
                        c.save({
                          'gemini_api_key': '',
                          'gemini_api_key_encrypted': false
                        });
                        c.clearDrafts('ai:');
                        onChanged?.call();
                      },
                      child: Text(Strings.get('delete')),
                    ),
                ],
              ),
              Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  key: const Key('ai:model_advanced'),
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(top: 8),
                  title: Text(
                    Strings.get('ai_model_advanced'),
                    style: TextStyle(color: tok.muted, fontSize: tok.fsSmall),
                  ),
                  children: [
                    AutosaveField(
                        controller: c,
                        label: Strings.get('gemini_model'),
                        draftKey: 'ai:model',
                        configKey: 'gemini_model',
                        fallback:
                            '${c.get('gemini_model', core.defaultGeminiModel)}'),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _Hint(Strings.get('ai_model_hint')),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ?aiRes,
    ];
  }

  // -- notifications ----------------------------------------------------------------------------
  List<Widget> _notifications() {
    final c = controller;
    final raw = c.get('notifications', {});
    final prefs = <String, Object?>{
      if (raw is Map)
        for (final e in raw.entries) '${e.key}': e.value,
    };
    final scope = _sharedScopeCaption();
    return [
      ?scope,
      // The phone's morning brief (posted by Android, like the alarm).
      if (platform == 'android') MorningBriefCard(controller: c),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              spacing: 20,
            children: [
              for (final event in kNotificationEvents)
                SwitchListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  key: Key('notif:$event'),
                  title: Text(Strings.get('notif_$event')),
                  value: core.isEnabled(prefs, event),
                  onChanged: (v) {
                    prefs[event] = v;
                    c.saveQuiet(
                        {'notifications': Map<String, Object?>.of(prefs)});
                    onChanged?.call();
                  },
                ),
            ],
          ),
        ),
      ),
    ];
  }

}

/// F6 §8.1: "Kontroly a data / Checks and data" subsection inside Rules.
///
/// Platform rules (R8a N2): uses [SettingsController.isAndroid] /
/// [SettingsController.isIos], NEVER `Strings.isMobile`:
/// - Android: Wi-Fi interval + chips, Mobile interval + chips, Wi-Fi 24/7
///   switch, Off-hours dropdown (always shown), Live Data Estimate (+ Doze).
/// - Desktop: Interval + chips, Night/weekend switch, Off-hours dropdown
///   (shown only when switch is off), Live Data Estimate.
/// - iOS: Interval + chips only, no estimate panel.
class _RefreshScheduleSection extends StatefulWidget {
  final SettingsController controller;
  final Widget? sharedScopeCaption;
  final VoidCallback? onChanged;

  const _RefreshScheduleSection({
    required this.controller,
    this.sharedScopeCaption,
    this.onChanged,
  });

  @override
  State<_RefreshScheduleSection> createState() =>
      _RefreshScheduleSectionState();
}

class _RefreshScheduleSectionState extends State<_RefreshScheduleSection> {
  static const List<int> _quickPicks = [5, 10, 15, 60];
  static const List<int> _offHoursChoices = [60, 30, 120, 0];

  SettingsController get c => widget.controller;

  int _parsePositiveInt(Object? raw, int fallback) {
    if (raw is num && raw >= 1) return raw.toInt();
    final parsed = double.tryParse('${raw ?? ''}'.trim().replaceAll(',', '.'));
    if (parsed != null && parsed >= 1) return parsed.toInt();
    return fallback;
  }

  int _parseOffHoursInt(Object? raw) {
    if (raw is num && raw >= 0) return raw.toInt();
    final parsed = double.tryParse('${raw ?? ''}'.trim().replaceAll(',', '.'));
    if (parsed != null && parsed >= 0) return parsed.toInt();
    return 60;
  }

  Object _parseIntervalField(String raw) {
    try {
      return (double.parse(raw.replaceAll(',', '.')))
          .toInt()
          .clamp(1, 1 << 30);
    } catch (_) {
      throw const FormatException('bad number');
    }
  }

  String _fmtMb(double mb) {
    if (mb < 10.0) {
      return mb.toStringAsFixed(1);
    }
    return mb.round().toString();
  }

  void _pickChip(String draftKey, String configKey, int value) {
    FocusScope.of(context).unfocus();
    c.clearDrafts(draftKey);
    c.save({configKey: value});
    setState(() {});
    widget.onChanged?.call();
  }

  Widget _chips(Tokens tok, String draftKey, String configKey, int selected) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final v in _quickPicks)
          ChoiceChip(
            key: Key('$draftKey:chip:$v'),
            label: Text(Strings.format('rule_interval_chip', {'n': v})),
            selected: selected == v,
            visualDensity: VisualDensity.compact,
            labelStyle: TextStyle(fontSize: tok.fsTiny),
            onSelected: (_) => _pickChip(draftKey, configKey, v),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tok = tokensOf(context);
    final wifiSaved = _parsePositiveInt(c.get('check_interval_minutes', 5), 5);
    final mobileSaved =
        _parsePositiveInt(c.get('check_interval_mobile_minutes', 5), 5);
    final wifiLive = _parsePositiveInt(
        c.draft('rule:interval', '$wifiSaved'), wifiSaved);
    final mobileLive = _parsePositiveInt(
        c.draft('rule:interval_mobile', '$mobileSaved'), mobileSaved);
    final wifiAlwaysFast = c.get('refresh_wifi_always_fast', true) != false;
    final offHours =
        _parseOffHoursInt(c.get('check_interval_off_hours_minutes', 60));
    final offItems = <int>[
      ..._offHoursChoices,
      if (!_offHoursChoices.contains(offHours)) offHours,
    ];
    final showOffHours = c.isAndroid || (!c.isIos && !wifiAlwaysFast);

    final liveCfg = <String, Object?>{
      ...c.config.map((k, v) => MapEntry(k, v as Object?)),
      'check_interval_minutes': wifiLive,
      'check_interval_mobile_minutes': c.isAndroid ? mobileLive : wifiLive,
      'check_interval_off_hours_minutes': offHours,
      'refresh_wifi_always_fast': wifiAlwaysFast,
    };
    final bgAccounts = c.backgroundRefreshAccountCount;
    final estimate = core.estimateDataUsage(
      liveCfg,
      accountCount: bgAccounts,
      persistentTls: !c.isAndroid,
      useStrava: c.get('use_strava', true) != false,
    );
    final desktopMonthMb = wifiAlwaysFast
        ? estimate.wifiSchoolDayMb * 30.0
        : estimate.allMobileMonthlyMb;
    final freshnessMin =
        (c.isAndroid ? estimate.effectiveMobileDayMin : estimate.effectiveWifiMin)
            .round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const Divider(height: 16),
        w.SectionHeader(Strings.get('rule_refresh_title'), tok: tok),
        ?widget.sharedScopeCaption,
        AutosaveField(
          key: const Key('rule:interval'),
          controller: c,
          label: Strings.get(
              c.isAndroid ? 'check_interval_wifi' : 'check_interval'),
          draftKey: 'rule:interval',
          configKey: 'check_interval_minutes',
          fallback: '$wifiSaved',
          parse: _parseIntervalField,
          onChanged: (_) => setState(() {}),
          onSaved: (_) {
            setState(() {});
            widget.onChanged?.call();
          },
        ),
        _chips(tok, 'rule:interval', 'check_interval_minutes', wifiLive),
        if (c.isAndroid) ...[
          AutosaveField(
            key: const Key('rule:interval_mobile'),
            controller: c,
            label: Strings.get('rule_interval_mobile'),
            draftKey: 'rule:interval_mobile',
            configKey: 'check_interval_mobile_minutes',
            fallback: '$mobileSaved',
            parse: _parseIntervalField,
            onChanged: (_) => setState(() {}),
            onSaved: (_) {
              setState(() {});
              widget.onChanged?.call();
            },
          ),
          _chips(tok, 'rule:interval_mobile', 'check_interval_mobile_minutes',
              mobileLive),
          _Hint(Strings.get('rule_interval_mobile_hint')),
        ],
        if (!c.isIos)
          SwitchListTile(
            key: const Key('rule:wifi_always_fast'),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(Strings.get(c.isAndroid
                ? 'rule_wifi_always_fast'
                : 'rule_wifi_always_fast_desktop')),
            value: wifiAlwaysFast,
            onChanged: (v) {
              c.save({'refresh_wifi_always_fast': v});
              setState(() {});
              widget.onChanged?.call();
            },
          ),
        if (showOffHours)
          KeyedSubtree(
            key: ValueKey('tree:rule:off_hours:$offHours'),
            child: DropdownButtonFormField<int>(
              key: const Key('rule:interval_off_hours'),
              decoration: InputDecoration(
                labelText: Strings.get('rule_interval_off_hours'),
              ),
              initialValue: offHours,
              items: [
                for (final v in offItems)
                  DropdownMenuItem(
                    value: v,
                    child: Text(v == 0
                        ? Strings.get('rule_off_hours_pause')
                        : Strings.format('rule_off_hours_every', {'n': v})),
                  ),
              ],
              onChanged: (v) {
                if (v == null) return;
                c.save({'check_interval_off_hours_minutes': v});
                setState(() {});
                widget.onChanged?.call();
              },
            ),
          ),
        if (!c.isIos)
          Container(
            key: const Key('rule:data_estimate'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: tok.overlay,
              borderRadius: BorderRadius.circular(tok.radiusSm),
              border: Border.all(color: tok.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  [
                    if (c.isAndroid)
                      Strings.format('data_estimate_mobile', {
                        'day': _fmtMb(estimate.mobileSchoolDayMb),
                        'month': _fmtMb(estimate.typicalMonthlyMobileMb),
                        'wifi': _fmtMb(estimate.wifiSchoolDayMb),
                      })
                    else
                      Strings.format('data_estimate_desktop', {
                        'day': _fmtMb(estimate.wifiSchoolDayMb),
                        'month': _fmtMb(desktopMonthMb),
                      }),
                    if (bgAccounts > 1)
                      Strings.format(
                          'data_estimate_accounts', {'n': bgAccounts}),
                  ].join(' '),
                  style: TextStyle(
                    color: tok.text,
                    fontSize: tok.fsSmall,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  Strings.format(
                      'data_estimate_freshness', {'n': freshnessMin}),
                  style: TextStyle(color: tok.muted, fontSize: tok.fsTiny),
                ),
                if (c.isAndroid)
                  Text(
                    Strings.get('data_estimate_doze'),
                    style: TextStyle(color: tok.faint, fontSize: tok.fsTiny),
                  ),
              ],
            ),
          ),
        if (c.isMultiAccount)
          _Hint(Strings.get('settings_interval_shared_hint')),
        const Divider(height: 16),
      ],
    );
  }
}
