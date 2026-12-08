part of 'settings_view.dart';

extension _SettingsSchoolSections on SettingsView {
  Widget _accountsManagerCard(BuildContext context) {
    final c = controller;
    final tok = tokensOf(context);
    final multi = c.accounts.length > 1;
    return Card(
      key: const Key('settings:accounts_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CardTitle(Strings.get('accounts_manage_title')),
            for (final acc in c.accounts)
              Material(
                key: Key('acc:item:${acc.id}'),
                color: acc.isActive
                    ? tintColor(tok.accent, 0.10)
                    : Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tok.radiusSm),
                  side: BorderSide(
                    color: acc.isActive ? tok.accent : tok.border,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(tok.radiusSm),
                      onTap: acc.isActive
                          ? null
                          : () async {
                              FocusManager.instance.primaryFocus?.unfocus();
                              await c.onSwitchAccount?.call(acc.id);
                              onChanged?.call();
                            },
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: tintColor(tok.accent, 0.18),
                            foregroundColor: tok.accent,
                            child: Text(
                              accountInitial(acc.label),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      acc.label,
                                      style: TextStyle(
                                        color: tok.text,
                                        fontSize: tok.fsBody,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (multi && acc.isActive)
                                      _accountPillTag(
                                        Strings.get('account_active_badge'),
                                        tok.green,
                                        tok,
                                      ),
                                    if (multi && acc.isPrimary)
                                      _accountPillTag(
                                        Strings.get('account_primary_badge'),
                                        tok.accent,
                                        tok,
                                      ),
                                  ],
                                ),
                                Builder(builder: (_) {
                                  final sub = formatAccountSubtitle(
                                      acc.username, acc.presetId);
                                  if (sub.isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  return Text(
                                    sub,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: tok.muted,
                                      fontSize: tok.fsSmall,
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      key: Key('acc:bg_refresh:${acc.id}'),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        Strings.get('account_bg_refresh'),
                        style: TextStyle(fontSize: tok.fsSmall),
                      ),
                      value: acc.backgroundRefresh,
                      onChanged: (v) async {
                        await c.onSetAccountBackgroundRefresh?.call(acc.id, v);
                        onChanged?.call();
                      },
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        OutlinedButton.icon(
                          key: Key('acc:rename:${acc.id}'),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: Text(Strings.get('account_rename')),
                          onPressed: () async {
                            final next = await showRenameAccountDialog(
                              context,
                              currentLabel: acc.label,
                            );
                            if (next != null && next.isNotEmpty) {
                              c.onRenameAccount?.call(acc.id, next);
                              onChanged?.call();
                            }
                          },
                        ),
                        if (multi && !acc.isPrimary)
                          OutlinedButton.icon(
                            key: Key('acc:set_primary:${acc.id}'),
                            icon: const Icon(Icons.star_outline, size: 16),
                            label: Text(Strings.get('account_set_primary')),
                            onPressed: () async {
                              await c.onSetPrimaryAccount?.call(acc.id);
                              onChanged?.call();
                            },
                          ),
                        if (multi)
                          OutlinedButton.icon(
                            key: Key('acc:delete:${acc.id}'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: tok.red,
                            ),
                            icon: const Icon(Icons.delete_outline, size: 16),
                            label: Text(Strings.get('account_delete')),
                            onPressed: () async {
                              FocusManager.instance.primaryFocus?.unfocus();
                              final ok = await showDeleteAccountDialog(
                                context,
                                label: acc.label,
                                showBackupNote: acc.showBackupNoteOnDelete,
                              );
                              if (ok) {
                                FocusManager.instance.primaryFocus?.unfocus();
                                await c.onDeleteAccount?.call(acc.id);
                                onChanged?.call();
                              }
                            },
                          ),
                      ],
                    ),
                  ],
                ),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                key: const Key('acc:add_btn'),
                icon: const Icon(Icons.person_add_outlined, size: 18),
                label: Text(Strings.get('account_add')),
                onPressed: () async {
                  FocusManager.instance.primaryFocus?.unfocus();
                  await c.onBeginAddAccount?.call();
                  onChanged?.call();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _accountPillTag(String text, Color color, Tokens tok) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: tintColor(color, 0.16),
          borderRadius: BorderRadius.circular(tok.radiusSm),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: tok.fsTiny,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  // -- accounts -------------------------------------------------------------------
  List<Widget> _accounts(BuildContext context) {
    final c = controller;
    final bPassSet = '${c.get('bakalari_password', '')}'.isNotEmpty;
    final sPassSet = '${c.get('strava_password', '')}'.isNotEmpty;
    final bRes = _testResultCard(context, 'bakalari');
    final sRes = _testResultCard(context, 'strava');
    final scope = _accountScopeCaption();
    return [
      if (c.accountsEnabled && !c.migrationDegraded)
        _accountsManagerCard(context),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              spacing: 20,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (c.isMultiAccount)
                _CardTitle(Strings.format('account_credentials_for',
                    {'name': c.activeAccountLabel})),
              ?scope,
              _CardTitle(Strings.get('account_bakalari')),
              AutosaveField(
                  controller: c,
                  label: Strings.get('bakalari_url'),
                  draftKey: 'acc:bakalari_url',
                  configKey: 'bakalari_url',
                  fallback: '${c.get('bakalari_url', '')}',
                  rejectMessage: _duplicateLoginValidator(c, 'bakalari_url')),
              _Hint(Strings.get('bakalari_url_hint')),
              AutosaveField(
                  controller: c,
                  label:
                      "${Strings.get('account_bakalari')} — ${Strings.get('username')}",
                  draftKey: 'acc:bakalari_username',
                  configKey: 'bakalari_username',
                  fallback: '${c.get('bakalari_username', '')}',
                  rejectMessage:
                      _duplicateLoginValidator(c, 'bakalari_username')),
              AutosaveField(
                  controller: c,
                  label:
                      "${Strings.get('account_bakalari')} — ${Strings.get('password')}",
                  draftKey: 'acc:bakalari_password',
                  configKey: 'bakalari_password',
                  password: true,
                  hint: bPassSet
                      ? Strings.get('password_saved_hint')
                      : Strings.get('secret_empty')),
              const Divider(),
              _CardTitle(Strings.get('account_strava')),
              AutosaveField(
                  controller: c,
                  label: Strings.get('strava_url'),
                  draftKey: 'acc:strava_url',
                  configKey: 'strava_url',
                  fallback: '${c.get('strava_url', 'https://strava.cz')}'),
              AutosaveField(
                  controller: c,
                  label:
                      "${Strings.get('account_strava')} — ${Strings.get('username')}",
                  draftKey: 'acc:strava_username',
                  configKey: 'strava_username',
                  fallback: '${c.get('strava_username', '')}',
                  rejectMessage:
                      _duplicateLoginValidator(c, 'strava_username')),
              AutosaveField(
                  controller: c,
                  label:
                      "${Strings.get('account_strava')} — ${Strings.get('password')}",
                  draftKey: 'acc:strava_password',
                  configKey: 'strava_password',
                  password: true,
                  hint: sPassSet
                      ? Strings.get('password_saved_hint')
                      : Strings.get('secret_empty')),
              AutosaveField(
                  controller: c,
                  label: Strings.get('canteen_id'),
                  draftKey: 'acc:strava_canteen_id',
                  configKey: 'strava_canteen_id',
                  fallback: '${c.get('strava_canteen_id', '')}',
                  rejectMessage:
                      _duplicateLoginValidator(c, 'strava_canteen_id')),
              _Hint(Strings.get('canteen_id_hint')),
              SwitchListTile(
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: Text(Strings.get('use_strava')),
                value: c.get('use_strava', true) == true,
                onChanged: (v) {
                  c.saveQuiet({'use_strava': v});
                  onChanged?.call();
                },
              ),
            ],
          ),
        ),
      ),
      Wrap(
        spacing: 8,
        children: [
          OutlinedButton(
              onPressed: () {
                final ok = c.testConnection('bakalari', _accountOverrides());
                appSnack(context, Strings.get(ok ? 'testing' : 'already_running'));
                onChanged?.call();
              },
              child: Text(Strings.get('test_bakalari'))),
          OutlinedButton(
              onPressed: () {
                final ok = c.testConnection('strava', _accountOverrides());
                appSnack(context, Strings.get(ok ? 'testing' : 'already_running'));
                onChanged?.call();
              },
              child: Text(Strings.get('test_strava'))),
        ],
      ),
      ?bRes,
      ?sRes,
    ];
  }

  // -- limits ----------------------------------------------------------------------
  List<Widget> _limits(BuildContext context) {
    final scope = _accountScopeCaption();
    return [
      ?scope,
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            spacing: 16,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardTitle(Strings.get('sec_limits')),
              _Hint(Strings.get('limits_in_absences_p')),
              FilledButton.icon(
                key: const Key('settings:go_absences_limits'),
                onPressed: () {
                  GoRouter.maybeOf(context)?.go('/absences/limits?from=settings');
                },
                icon: const Icon(Icons.arrow_forward),
                label: Text(Strings.get('open_limits')),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  // -- calendar ----------------------------------------------------------------------
  List<Widget> _calendar(BuildContext context) {
    final c = controller;
    final tok = tokensOf(context);
    final presetOpts = core.presetOptions(Strings.lang);
    final rawPreset = '${c.get('school_preset_id', 'custom')}';
    final knownIds = {for (final (id, _) in presetOpts) id, 'custom'};
    final presetId = knownIds.contains(rawPreset) ? rawPreset : 'custom';
    final (presetSem1, presetSem2) = core.presetCloses(presetId);
    final rawSem1 = '${c.get('sem1_close', '')}';
    final rawSem2 = '${c.get('sem2_close', '')}';
    final days = c.userFreeDays();
    days.sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    final resolvedBands =
        core.resolveMarksBands(c.config.cast<String, Object?>());
    final presetBands = core.presetMarksBands(presetId);
    final preset = core.getPreset(presetId);
    final presetTitle =
        preset != null ? core.presetTitle(preset, Strings.lang) : '';
    final scope = _accountScopeCaption();
    return [
      ?scope,
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              spacing: 20,
            children: [
              DropdownButtonFormField<String>(
                key: ValueKey('cal:preset:$presetId:${Strings.lang}'),
                decoration:
                    InputDecoration(labelText: Strings.get('cal_preset')),
                initialValue: presetId,
                items: [
                  for (final (id, label) in presetOpts)
                    DropdownMenuItem(value: id, child: Text(label)),
                  if (!presetOpts.any((e) => e.$1 == 'custom'))
                    DropdownMenuItem(
                        value: 'custom',
                        child: Text(Strings.get('cal_custom_opt'))),
                ],
                onChanged: (v) {
                  if (v == null || v == presetId) return;
                  c.clearDrafts('marks:band:');
                  c.save({'school_preset_id': v});
                  onChanged?.call();
                },
              ),
              AutosaveField(
                controller: c,
                label: Strings.get('cal_sem1'),
                draftKey: 'cal:sem1',
                configKey: 'sem1_close',
                fallback: rawSem1.isNotEmpty ? rawSem1 : presetSem1,
                hint: presetSem1,
                parse: (raw) {
                  final cleaned = raw.trim();
                  if (cleaned.isNotEmpty &&
                      c.parseCzDate(cleaned) == null) {
                    throw FormatException('bad date');
                  }
                  return cleaned;
                },
              ),
              AutosaveField(
                controller: c,
                label: Strings.get('cal_sem2'),
                draftKey: 'cal:sem2',
                configKey: 'sem2_close',
                fallback: rawSem2.isNotEmpty ? rawSem2 : presetSem2,
                hint: presetSem2,
                parse: (raw) {
                  final cleaned = raw.trim();
                  if (cleaned.isNotEmpty &&
                      c.parseCzDate(cleaned) == null) {
                    throw FormatException('bad date');
                  }
                  return cleaned;
                },
              ),
            ],
          ),
        ),
      ),
      MarksBandsCard(
        key: ValueKey('cal:bands:$presetId'),
        tokens: tok,
        bands: resolvedBands.bands,
        source: resolvedBands.source,
        presetBands: presetBands,
        presetTitle: presetTitle,
        readDraft: c.draft,
        writeDraft: c.setDraft,
        clearDrafts: c.clearDrafts,
        onSaveBands: (b) {
          if (b == null) {
            final ok = c.save({'marks_percent_bands': <double>[]});
            if (ok) onChanged?.call();
            return ok;
          }
          if (!core.bandsValid(b)) return false;
          final ok = c.save({'marks_percent_bands': List<double>.of(b)});
          if (ok) onChanged?.call();
          return ok;
        },
        currentBands: () =>
            core.resolveMarksBands(c.config.cast<String, Object?>()).bands,
        onSnack: appSnack,
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              spacing: 20,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardTitle(Strings.get('cal_free_days')),
              AutosaveField(
                  controller: c,
                  label: Strings.get('cal_date'),
                  draftKey: 'cal:add_date',
                  configKey: '',
                  draftOnly: true),
              AutosaveField(
                  controller: c,
                  label: Strings.get('cal_label'),
                  draftKey: 'cal:add_label',
                  configKey: '',
                  draftOnly: true),
              FilledButton(
                key: const Key('cal:add_single'),
                onPressed: () {
                  c.addSingleDay();
                  appSnack(context,
                      Strings.format(c.calendarNotice, {'n': c.calendarAdded}));
                },
                child: Text(Strings.get('cal_add_single')),
              ),
              const Divider(),
              AutosaveField(
                  controller: c,
                  label: Strings.get('cal_from'),
                  draftKey: 'cal:from_',
                  configKey: '',
                  draftOnly: true),
              AutosaveField(
                  controller: c,
                  label: Strings.get('cal_to'),
                  draftKey: 'cal:to',
                  configKey: '',
                  draftOnly: true),
              AutosaveField(
                  controller: c,
                  label: Strings.get('cal_label'),
                  draftKey: 'cal:range_label',
                  configKey: '',
                  draftOnly: true),
              FilledButton(
                key: const Key('cal:add_range'),
                onPressed: () {
                  c.addDayRange();
                  appSnack(context,
                      Strings.format(c.calendarNotice, {'n': c.calendarAdded}));
                },
                child: Text(Strings.get('cal_add_range')),
              ),
            ],
          ),
        ),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              spacing: 20,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (days.isEmpty) _Hint(Strings.get('cal_no_days')),
              // Consecutive days with the same label form one grouped
              // row with one delete button (like the Python timeline).
              for (final group in SettingsView.groupDays(days))
                ListTile(
                  title: Text(group.$1),
                  subtitle: group.$2.isEmpty ? null : Text(group.$2),
                  trailing: IconButton(
                    tooltip: Strings.get('delete'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => c.deleteFreeDays(group.$3),
                  ),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  // -- alarm --------------------------------------------------------------------------
  List<Widget> _alarm() {
    final c = controller;
    if (c.isMultiAccount &&
        c.activeAccountId != null &&
        c.activeAccountId != c.primaryAccountId) {
      return [
        Card(
          key: const Key('alarm:non_primary_banner'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              spacing: 16,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _CardTitle(Strings.get('wakeup_title')),
                Text(Strings.format(
                  'alarm_primary_account_note',
                  {'name': c.primaryAccountLabel},
                )),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    key: const Key('alarm:set_primary'),
                    icon: const Icon(Icons.star_outline),
                    label: Text(Strings.get('account_set_primary')),
                    onPressed: () async {
                      await c.onSetPrimaryAccount?.call(c.activeAccountId!);
                      onChanged?.call();
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ];
    }
    final scope = _accountScopeCaption();
    if (!c.wakeupAvailable) {
      return [
        ?scope,
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              spacing: 20,
              children: [
                _CardTitle(Strings.get('wakeup_title')),
                _Hint(Strings.get('wakeup_unavailable')),
              ],
            ),
          ),
        ),
      ];
    }
    return [?scope, WakeupCard(controller: c)];
  }

  // -- templates -----------------------------------------------------------------------
  List<Widget> _templates() {
    final c = controller;
    final scope = _accountScopeCaption();
    return [
      ?scope,
      TemplateGroupsList(
        readTemplates: (key) => c.get(key, const <Object?>[]),
        commitTemplates: (key, values) => c.commitTemplates(key, values),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: AutosaveField(
              controller: c,
              label: Strings.get('signature'),
              draftKey: 'tpl:your_signature',
              configKey: 'your_signature',
              fallback: '${c.get('your_signature', '')}'),
        ),
      ),
    ];
  }

}
