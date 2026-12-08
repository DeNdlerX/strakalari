part of 'settings_view.dart';

/// Autosaving text field: typing fills drafts, blur/Enter saves quietly.
/// Port of SettingsView._auto (no re-render; unchanged → no write).
class AutosaveField extends StatefulWidget {
  final SettingsController controller;
  final String label;
  final String draftKey;
  final String configKey;
  final String fallback;
  final bool password;
  final bool multiline;
  final String hint;
  final Object? Function(String raw)? parse;
  final void Function(Object? value)? onSaved;
  final ValueChanged<String>? onChanged;

  /// Draft-only field (no save on blur): the commit keeps the draft
  /// for an explicit button handler (port of `_text`).
  final bool draftOnly;

  /// When true, `dispose()` also compares and quietly saves any changed
  /// parseable text without touching focus or `BuildContext` (O4 / S10).
  final bool saveOnDispose;

  /// Optional validator returning a localized error string when [value] must
  /// be rejected (e.g. duplicate account login, F4 §10.2).
  final String? Function(Object? value)? rejectMessage;

  const AutosaveField({
    super.key,
    required this.controller,
    required this.label,
    required this.draftKey,
    required this.configKey,
    this.fallback = '',
    this.password = false,
    this.multiline = false,
    this.hint = '',
    this.parse,
    this.onSaved,
    this.onChanged,
    this.draftOnly = false,
    this.saveOnDispose = false,
    this.rejectMessage,
  });

  @override
  State<AutosaveField> createState() => _AutosaveFieldState();
}

class _AutosaveFieldState extends State<AutosaveField> {
  late final TextEditingController text;
  late final FocusNode focus;

  @override
  void initState() {
    super.initState();
    text = TextEditingController(
        text: widget.controller.draft(widget.draftKey, widget.fallback));
    focus = FocusNode();
    focus.addListener(() {
      if (!focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(AutosaveField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.draftOnly &&
        oldWidget.draftKey == widget.draftKey &&
        !widget.controller.drafts.containsKey(widget.draftKey) &&
        text.text != widget.fallback) {
      // The form used and cleared the draft (e.g. a day was added):
      // empty the box too. Typing always keeps a draft.
      _showValue(widget.fallback);
      return;
    }
    if (!focus.hasFocus &&
        !widget.password &&
        (oldWidget.fallback != widget.fallback ||
            oldWidget.draftKey != widget.draftKey)) {
      _showValue(widget.controller.draft(widget.draftKey, widget.fallback));
    }
  }

  @override
  void dispose() {
    if (widget.saveOnDispose) {
      _commitOnDispose();
    }
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  /// Silent save path for [AutosaveField.saveOnDispose]: runs `_commit`'s
  /// comparison without checking focus (Flutter detaches child focus nodes
  /// before parent `dispose()` runs) and without touching `BuildContext`.
  void _commitOnDispose() {
    final c = widget.controller;
    final val = text.text;
    if (widget.draftOnly) {
      c.setDraft(widget.draftKey, val);
      return;
    }
    if (widget.password && val.trim().isEmpty) return;
    Object? newVal = val;
    if (widget.parse != null) {
      try {
        newVal = widget.parse!(val);
      } catch (_) {
        return;
      }
    }
    final raw = c.get(widget.configKey);
    final baseline =
        (raw == null || '$raw'.isEmpty) && widget.fallback.isNotEmpty
            ? widget.fallback
            : raw;
    if (!widget.password && SettingsController.sameValue(baseline, newVal)) {
      c.clearDrafts(widget.draftKey);
      return;
    }
    if (widget.rejectMessage?.call(newVal) != null) {
      c.clearDrafts(widget.draftKey);
      return;
    }
    if (!c.saveQuiet({widget.configKey: newVal})) return;
    if (!widget.password) {
      c.clearDrafts(widget.draftKey);
    }
    widget.onSaved?.call(newVal);
  }

  void _commit() {
    final c = widget.controller;
    var val = text.text;
    if (widget.draftOnly) {
      // No save: the button handler reads the draft.
      c.setDraft(widget.draftKey, val);
      return;
    }
    if (widget.password && val.trim().isEmpty) return;
    Object? newVal = val;
    if (widget.parse != null) {
      try {
        newVal = widget.parse!(val);
      } catch (_) {
        appSnack(context, Strings.get('save_failed'));
        return;
      }
    }
    final raw = c.get(widget.configKey);
    final baseline = (raw == null || '$raw'.isEmpty) && widget.fallback.isNotEmpty
        ? widget.fallback
        : raw;
    if (!widget.password &&
        SettingsController.sameValue(baseline, newVal)) {
      c.clearDrafts(widget.draftKey);
      _showValue(newVal);
      return; // focus moved without an edit: nothing to save
    }
    final rejection = widget.rejectMessage?.call(newVal);
    if (rejection != null) {
      appSnack(context, rejection);
      c.clearDrafts(widget.draftKey);
      _showValue(baseline);
      return;
    }
    if (!c.saveQuiet({widget.configKey: newVal})) return;
    if (!widget.password) {
      c.clearDrafts(widget.draftKey);
      _showValue(newVal);
    }
    widget.onSaved?.call(newVal);
  }

  void _showValue(Object? value) {
    final s = value == null ? '' : '$value';
    if (text.text != s) {
      text.text = s;
    }
  }

  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final tok = tokensOf(context);
    // Python `labeled_field`: a fixed caption above the box; only show a
    // placeholder when an explicit hint differs from the caption.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Text(widget.label,
            style: TextStyle(
                color: tok.text,
                fontSize: tok.fsSmall,
                fontWeight: FontWeight.w700)),
        TextField(
          key: Key('auto:${widget.draftKey}'),
          controller: text,
          focusNode: focus,
          style: TextStyle(color: tok.text, fontSize: tok.fsBody),
          decoration: InputDecoration(
            hintText: widget.hint.isEmpty ? null : widget.hint,
            suffixIcon: widget.password
                ? IconButton(
                    tooltip: '',
                    icon: Icon(_hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _hidden = !_hidden),
                  )
                : null,
          ),
          obscureText: widget.password && _hidden,
          minLines: widget.multiline ? 3 : 1,
          maxLines: widget.multiline ? null : 1,
          onChanged: (v) {
            widget.controller.setDraft(widget.draftKey, v);
            widget.onChanged?.call(v);
          },
          onSubmitted: (_) => _commit(),
        ),
      ],
    );
  }
}

/// One template-list editor (names + texts). Port of common._tpl_editor.
class TemplateEditor extends StatefulWidget {
  final SettingsController? controller;
  final String configKey;
  final String titleKey;
  final Object? Function()? readTemplates;
  final bool Function(List<Map<String, String>> values)? commitTemplates;
  final bool embedded;

  const TemplateEditor(
      {super.key,
      this.controller,
      required this.configKey,
      required this.titleKey,
      this.readTemplates,
      this.commitTemplates,
      this.embedded = false})
      : assert(
          controller != null ||
              (readTemplates != null && commitTemplates != null),
          'Provide controller or both readTemplates and commitTemplates',
        );

  @override
  State<TemplateEditor> createState() => _TemplateEditorState();
}

class _TemplateRow {
  final TextEditingController name;
  final TextEditingController text;
  final FocusNode nameFocus;
  final FocusNode textFocus;
  bool disposed = false;

  _TemplateRow(String initialName, String initialText, VoidCallback onBlur)
      : name = TextEditingController(text: initialName),
        text = TextEditingController(text: initialText),
        nameFocus = FocusNode(),
        textFocus = FocusNode() {
    nameFocus.addListener(() {
      if (!nameFocus.hasFocus) onBlur();
    });
    textFocus.addListener(() {
      if (!textFocus.hasFocus) onBlur();
    });
  }

  void dispose() {
    if (disposed) return;
    disposed = true;
    name.dispose();
    text.dispose();
    nameFocus.dispose();
    textFocus.dispose();
  }
}

class _TemplateEditorState extends State<TemplateEditor> {
  late List<Map<String, String>> values;
  late List<Map<String, String>> _lastStored;
  final List<_TemplateRow> _rows = [];
  final List<_TemplateRow> _pendingDispose = [];
  bool _dirty = false;

  static List<Map<String, String>> _cloneValues(
          List<Map<String, String>> src) =>
      [for (final m in src) Map<String, String>.of(m)];

  @override
  void initState() {
    super.initState();
    _lastStored = _load();
    values = _cloneValues(_lastStored);
    _rebuildRows();
  }

  List<Map<String, String>> _load() {
    final stored = widget.readTemplates != null
        ? widget.readTemplates!()
        : widget.controller!.get(widget.configKey, []);
    final out = <Map<String, String>>[];
    if (stored is List) {
      for (final v in stored) {
        if (v is Map) {
          out.add({
            'name': '${v['name'] ?? ''}',
            'text': '${v['text'] ?? ''}'
          });
        } else {
          out.add({'name': '', 'text': '$v'});
        }
      }
    }
    return out;
  }

  void _rebuildRows() {
    if (_rows.isNotEmpty) {
      _pendingDispose.addAll(_rows);
      _rows.clear();
      _schedulePendingDispose();
    }
    for (var i = 0; i < values.length; i++) {
      _rows.add(_makeRow(values[i]));
    }
  }

  _TemplateRow _makeRow(Map<String, String> item) => _TemplateRow(
        item['name'] ?? '',
        item['text'] ?? '',
        _commitIfDirty,
      );

  void _schedulePendingDispose() {
    if (_pendingDispose.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _flushPendingDispose();
    });
  }

  void _flushPendingDispose() {
    for (final r in _pendingDispose) {
      r.dispose();
    }
    _pendingDispose.clear();
  }

  static bool _sameValues(
      List<Map<String, String>> a, List<Map<String, String>> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i]['name'] != b[i]['name'] || a[i]['text'] != b[i]['text']) {
        return false;
      }
    }
    return true;
  }

  @override
  void didUpdateWidget(covariant TemplateEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final keyChanged = widget.configKey != oldWidget.configKey;
    final anyFocused =
        _rows.any((r) => r.nameFocus.hasFocus || r.textFocus.hasFocus);
    if (!keyChanged && (_dirty || anyFocused)) return;
    final fresh = _load();
    if (keyChanged || !_sameValues(fresh, _lastStored)) {
      _lastStored = fresh;
      values = _cloneValues(fresh);
      _dirty = false;
      _rebuildRows();
    }
  }

  void _syncFromRows() {
    for (var i = 0; i < _rows.length && i < values.length; i++) {
      values[i]['name'] = _rows[i].name.text;
      values[i]['text'] = _rows[i].text.text;
    }
  }

  void _commitIfDirty() {
    if (!_dirty) return;
    _commit();
  }

  void _saveValues() {
    _syncFromRows();
    final commit = widget.commitTemplates;
    final ok = commit != null
        ? commit(values)
        : widget.controller!.commitTemplates(widget.configKey, values);
    if (ok) {
      _dirty = false;
      _lastStored = _load();
    }
  }

  void _commit() => _saveValues();

  @override
  void dispose() {
    if (_dirty) _saveValues();
    for (final r in _rows) {
      r.dispose();
    }
    _rows.clear();
    _flushPendingDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      spacing: 20,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.embedded) _CardTitle(Strings.get(widget.titleKey)),
        for (var i = 0; i < _rows.length; i++)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  spacing: 12,
                  children: [
                    TextField(
                      key: Key('tpl:${widget.configKey}:$i:name'),
                      decoration: InputDecoration(
                          labelText:
                              Strings.format('tpl_name', {'n': i + 1})),
                      controller: _rows[i].name,
                      focusNode: _rows[i].nameFocus,
                      onChanged: (v) {
                        values[i]['name'] = v;
                        _dirty = true;
                      },
                      onSubmitted: (_) => _commit(),
                    ),
                    TextField(
                      key: Key('tpl:${widget.configKey}:$i:text'),
                      decoration: InputDecoration(
                          labelText: Strings.get('tpl_text')),
                      controller: _rows[i].text,
                      focusNode: _rows[i].textFocus,
                      keyboardType: TextInputType.multiline,
                      minLines: 2,
                      maxLines: null,
                      onChanged: (v) {
                        values[i]['text'] = v;
                        _dirty = true;
                      },
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: Strings.get('delete'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () {
                  setState(() {
                    values.removeAt(i);
                    final removed = _rows.removeAt(i);
                    _pendingDispose.add(removed);
                  });
                  _schedulePendingDispose();
                  _commit();
                },
              ),
            ],
          ),
        TextButton(
          onPressed: () {
            setState(() {
              final item = {'name': '', 'text': ''};
              values.add(item);
              _rows.add(_makeRow(item));
            });
            _commit();
          },
          child: Text('+ ${Strings.get('add')}'),
        ),
      ],
    );
    if (widget.embedded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: content,
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: content,
      ),
    );
  }
}

/// Shared collapsible list of the four excuse-template groups, used in
/// Settings → Šablony and the wizard's Omluvenky *Pokročilé* section.
class TemplateGroupsList extends StatelessWidget {
  final Object? Function(String key) readTemplates;
  final bool Function(String key, List<Map<String, String>> values)
      commitTemplates;

  const TemplateGroupsList({
    super.key,
    required this.readTemplates,
    required this.commitTemplates,
  });

  static const List<(String, String)> groups = [
    ('late_income_excuses', 'tpl_late'),
    ('left_soon_excuses', 'tpl_soon'),
    ('short_absence_excuses', 'tpl_short'),
    ('long_absence_excuses', 'tpl_long'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      spacing: 8,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (key, titleKey) in groups)
          Builder(builder: (context) {
            final raw = readTemplates(key);
            final count = raw is List ? raw.length : 0;
            return Card(
              child: ExpansionTile(
                key: Key('tpl_group:$key'),
                initiallyExpanded: false,
                maintainState: true,
                title: Text('${Strings.get(titleKey)} · $count'),
                children: [
                  TemplateEditor(
                    configKey: key,
                    titleKey: titleKey,
                    embedded: true,
                    readTemplates: () => readTemplates(key),
                    commitTemplates: (values) => commitTemplates(key, values),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}

/// The icon of each row of the background notification (and the morning
/// brief), as the notification draws them (StatusViews.java).
const Map<String, IconData> statusRowIcons = {
  'next_lesson': Icons.schedule,
  'lunch': Icons.restaurant,
  'lunch_orders': Icons.shopping_cart_outlined,
  'excuses': Icons.mail_outline,
  'wakeup': Icons.alarm,
};

/// A muted hint line under a field (Python `hint_text`).
/// Port of `_background_overview` (settings/automation.py): a switch per
/// line of the phone's background notification and a preview that follows
/// them in place (no page re-render), its rows with the icons the
/// notification draws (StatusViews.java).
class BackgroundOverview extends StatefulWidget {
  const BackgroundOverview({super.key, required this.controller});
  final SettingsController controller;

  @override
  State<BackgroundOverview> createState() => _BackgroundOverviewState();
}

class _BackgroundOverviewState extends State<BackgroundOverview> {
  SettingsController get c => widget.controller;

  core.StatusContent? _content() {
    final inputs = c.backgroundStatusInputs;
    if (inputs == null) return null;
    try {
      final n = c.backgroundNotificationInterval?.call() ??
          checkIntervalMinutes(c.get('check_interval_minutes', 5)).toInt();
      return core.buildStatus(inputs(),
          fallback: (
            Strings.get('bg_notif_title'),
            Strings.format('bg_notif_text', {'n': n < 1 ? 1 : n}),
          ));
    } catch (e) {
      // The switches still work.
      // ignore: avoid_print
      print('Warning: notification preview failed (${e.runtimeType}: $e)');
      return null;
    }
  }

  void _toggle(String item, bool on) {
    final items = core.withItem(Map<String, Object?>.of(c.config), item, on);
    if (!c.saveQuiet({'background_notification_items': items})) {
      setState(() {}); // the switch shows the stored state again
      return;
    }
    setState(() {}); // the preview follows in place
  }

  @override
  Widget build(BuildContext context) {
    final tok = tokensOf(context);
    final picked = core.selectedItems(Map<String, Object?>.of(c.config)).toSet();
    final content = _content();
    final head = [Strings.get('app_title'), content?.sub ?? '']
        .where((s) => s.isNotEmpty)
        .join(' · ');
    final body = <Widget>[];
    if (content != null && content.rows.isNotEmpty) {
      for (final row in content.rows) {
        body.add(Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Icon(statusRowIcons[row.kind], size: 16, color: tok.muted),
            Expanded(child: Text(row.line, style: TextStyle(fontSize: tok.fsSmall))),
          ],
        ));
      }
    } else if (content != null) {
      // The plain "running in the background".
      body.add(Text(content.title, style: const TextStyle(fontWeight: FontWeight.bold)));
      if (content.text.isNotEmpty) {
        body.add(Text(content.text, style: TextStyle(fontSize: tok.fsSmall, color: tok.muted)));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tok.gap,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Text(Strings.get('bg_overview_title'),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                _Hint(Strings.get('bg_overview_hint')),
                for (final item in core.items)
                  SwitchListTile(
                    key: Key('bg:item:$item'),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    title: Text(Strings.get('bg_item_$item')),
                    value: picked.contains(item),
                    onChanged: (v) => _toggle(item, v),
                  ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              key: const Key('bg:preview'),
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(Strings.get('bg_preview'),
                    style: TextStyle(
                        fontSize: tok.fsSmall, fontWeight: FontWeight.bold, color: tok.muted)),
                Text(head, style: TextStyle(fontSize: tok.fsTiny, color: tok.faint)),
                ...body,
              ],
            ),
          ),
        ),
      ],
    );
  }
}
