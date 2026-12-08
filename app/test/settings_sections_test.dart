import 'dart:convert';
import 'dart:io';

import 'package:app/controllers/app_state.dart';
import 'package:app/features/absences/limits_page.dart';
import 'package:app/features/settings/settings_live.dart';
import 'package:app/l10n/strings.dart';
import 'package:app/shell/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:strakalari_core/strakalari_core.dart' as core;

import 'package:app/features/settings/settings_controller.dart';
import 'package:app/features/settings/settings_view.dart';
import 'package:app/widgets/overlays.dart';

SettingsController _controller([Map<String, dynamic>? config]) {
  return SettingsController(config ??
      {
        'school_preset_id': 'custom',
        'user_free_days': [],
        'gemini_api_key': 'x',
        'absence': {'Matematika': 5.0},
        'subject_limits': <String, double>{},
      });
}

Widget _app(SettingsController c,
    {bool narrow = false, String platform = ''}) {
  SnackLog.clear();
  return MaterialApp(
      home: Scaffold(
          body: SettingsView(
              controller: c, narrow: narrow, platform: platform)));
}

Future<void> _openSection(
    WidgetTester t, SettingsController c, String section,
    {String platform = ''}) async {
  // Sections are taller than the default 800x600 test surface (the lazy
  // list would not build, or reach, their lower fields).
  t.view.physicalSize = const Size(800, 4000);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  c.settingsSection = section;
  await t.pumpWidget(
      _app(c, narrow: true, platform: platform));
  c.settingsOpen = true;
  await t.pumpWidget(
      _app(c, narrow: true, platform: platform));
}

void main() {
  group('settings_sections', () {
    test('nav groups cover every section', () {
      final grouped = [
        for (final g in SettingsController.navGroups)
          for (final id in g.$2) id,
      ];
      final ids = [
        for (final s in SettingsController.sections) s.$1
      ];
      expect(grouped.toSet(), ids.toSet());
      expect(grouped, hasLength(grouped.toSet().length));
      expect(SettingsController.sectionIcons.keys.toSet(),
          ids.toSet());
    });

    for (final language in ['cs', 'en']) {
      testWidgets('every section builds ($language)', (t) async {
        Strings.lang = language;
        final c = _controller();
        for (final section in SettingsController.sections) {
          await _openSection(t, c, section.$1,
              platform:
                  section.$1 == 'alarm' ? 'android' : '');
          expect(find.byType(SettingsView), findsOneWidget,
              reason: section.$1);
        }
        Strings.lang = 'cs';
      });
    }

    test('sections hidden per platform', () {
      final c = _controller();
      final ids =
          c.sectionsHere().map((s) => s.$1).toSet();
      expect(ids, isNot(contains('alarm')));
      final android =
          c.sectionsHere(platform: 'android').map((s) => s.$1).toSet();
      expect(android, contains('alarm'));
      final ios =
          c.sectionsHere(platform: 'ios').map((s) => s.$1).toSet();
      expect(ios, isNot(contains('browser')));
    });

    group('calendar', () {
      testWidgets('add single day', (t) async {
        final c = _controller();
        await _openSection(t, c, 'calendar');
        final d = DateTime.now().add(const Duration(days: 30));
        final key =
            '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
        await t.enterText(
            find.byKey(const Key('auto:cal:add_date')), key);
        await t.enterText(
            find.byKey(const Key('auto:cal:add_label')), 'Výlet');
        await t.pump();
        await t.tap(find.byKey(const Key('cal:add_single')));
        await t.pump();
        expect(
            (c.get('user_free_days') as List)
                .any((e) => e is Map && e['date'] == key),
            isTrue);
      });

      testWidgets('invalid date saves nothing', (t) async {
        final c = _controller();
        await _openSection(t, c, 'calendar');
        await t.enterText(
            find.byKey(const Key('auto:cal:add_date')), '31.02.2026');
        await t.pump();
        await t.tap(find.byKey(const Key('cal:add_single')));
        await t.pump();
        expect(c.get('user_free_days'), isEmpty);
      });

      testWidgets('add range then delete it', (t) async {
        // Tall viewport: the whole section stays hittable, no scrolling.
        t.view.physicalSize = const Size(800, 2000);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.resetPhysicalSize);
        final c = _controller();
        await _openSection(t, c, 'calendar');
        final start =
            DateTime.now().add(const Duration(days: 40));
        String fmt(DateTime d) =>
            '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
        await t.enterText(
            find.byKey(const Key('auto:cal:from_')), fmt(start));
        await t.enterText(
            find.byKey(const Key('auto:cal:to')),
            fmt(start.add(const Duration(days: 2))));
        await t.enterText(
            find.byKey(const Key('auto:cal:range_label')), 'Prázdniny');
        await t.pump();
        final addRange = find.byKey(const Key('cal:add_range'));
        await t.tap(addRange);
        await t.pump();
        final days = c.userFreeDays();
        expect(days, hasLength(3));
        // Rebuild: the grouped row with one delete button appears.
        await t.pumpWidget(
            _app(c, narrow: true));
        c.settingsSection = 'calendar';
        c.settingsOpen = true;
        await t.pumpWidget(
            _app(c, narrow: true));
        // Delete the grouped row.
        await t.tap(find.byTooltip(Strings.get('delete')).first);
        await t.pump();
        expect(c.userFreeDays(), isEmpty);
      });

      testWidgets('reversed range is rejected', (t) async {
        final c = _controller();
        await _openSection(t, c, 'calendar');
        await t.enterText(
            find.byKey(const Key('auto:cal:from_')), '10.11.2026');
        await t.enterText(
            find.byKey(const Key('auto:cal:to')), '01.11.2026');
        await t.pump();
        await t.tap(find.byKey(const Key('cal:add_range')));
        await t.pump();
        expect(c.get('user_free_days'), isEmpty);
      });

      test('closure date is validated', () {
        final c = _controller();
        expect(c.commitClosure('sem1_close', 'not a date'), isFalse);
        expect(c.get('sem1_close', ''), '');
        expect(c.commitClosure('sem1_close', '25.01.2027'), isTrue);
        expect(c.commitClosure('sem1_close', ''), isTrue);
      });
    });

    group('automation rules', () {
      testWidgets('switching to auto needs confirmation', (t) async {
        var asked = '';
        final c = SettingsController(
          {'excuse_mode': 'confirm'},
          confirmAutoMode: (key) {
            asked = key;
            return 'cancel';
          },
        );
        await _openSection(t, c, 'rules');
        final dd = find.byKey(const Key('rule:excuse_mode'));
        await t.tap(dd);
        await t.pumpAndSettle();
        await t.tap(find.text(Strings.get('mode_auto')).last);
        await t.pumpAndSettle();
        expect(asked, 'excuse_mode');
        expect(c.get('excuse_mode'), 'confirm'); // nothing saved yet
        // Cancel keeps the old value; confirm switches.
        final c2 = SettingsController(
          {'excuse_mode': 'confirm'},
          confirmAutoMode: (_) => 'confirm',
        );
        expect(await c2.commitMode('excuse_mode', 'auto', 'confirm'), 'saved');
        expect(c2.get('excuse_mode'), 'auto');
      });

      for (final answer in ['cancel', 'confirm']) {
        testWidgets('mode picker shows the saved mode after "$answer"',
            (t) async {
          final c = SettingsController(
            {'excuse_mode': 'confirm'},
            confirmAutoMode: (_) => answer,
          );
          c.settingsSection = 'rules';
          c.settingsOpen = true;
          SnackLog.clear();
          // Like the live screen: every change rebuilds the view.
          await t.pumpWidget(MaterialApp(
              home: Scaffold(
                  body: StatefulBuilder(
                      builder: (context, setState) => SettingsView(
                          controller: c,
                          narrow: true,
                          onChanged: () => setState(() {}))))));
          final dd = find.byKey(const Key('rule:excuse_mode'));
          await t.tap(dd);
          await t.pumpAndSettle();
          await t.tap(find.text(Strings.get('mode_auto')).last);
          await t.pumpAndSettle();
          final shown = answer == 'cancel' ? 'mode_confirm' : 'mode_auto';
          final hidden = answer == 'cancel' ? 'mode_auto' : 'mode_confirm';
          expect(
              find.descendant(
                  of: dd, matching: find.text(Strings.get(shown))),
              findsOneWidget);
          expect(
              find.descendant(
                  of: dd, matching: find.text(Strings.get(hidden))),
              findsNothing);
        });
      }

      test('other modes save without asking', () async {
        var asked = false;
        final c = SettingsController(
          {'strava_order_mode': 'auto'},
          confirmAutoMode: (_) {
            asked = true;
            return 'cancel';
          },
        );
        expect(
            await c.commitMode('strava_order_mode', 'confirm', 'confirm'),
            'saved');
        expect(asked, isFalse);
        expect(c.get('strava_order_mode'), 'confirm');
      });

      testWidgets('pause switch pauses automation', (t) async {
        final c = _controller();
        await _openSection(t, c, 'rules');
        await t.tap(find.byKey(const Key('rule:pause')));
        await t.pump();
        expect(c.automationPaused(), isTrue);
      });

      testWidgets('auto cancel lunches switch defaults true and toggles',
          (t) async {
        final c = _controller();
        await _openSection(t, c, 'rules');
        final swFinder = find.byKey(const Key('rule:auto_cancel_lunches'));
        await t.ensureVisible(swFinder);
        expect(t.widget<SwitchListTile>(swFinder).value, isTrue);
        await t.tap(swFinder);
        await t.pump();
        expect(c.get('strava_auto_cancel_lunches'), isFalse);
      });

      testWidgets(
          'auto unorder all switch requires confirmation and disables auto-order',
          (t) async {
        final asked = <String>[];
        var answer = 'cancel';
        final c = SettingsController(
          {'strava_order_mode': 'auto', 'strava_auto_unorder_all': false},
          confirmAutoMode: (key) {
            asked.add(key);
            return answer;
          },
        );
        await _openSection(t, c, 'rules');
        final swFinder = find.byKey(const Key('rule:auto_unorder_all'));
        await t.ensureVisible(swFinder);
        expect(t.widget<SwitchListTile>(swFinder).value, isFalse);

        // Cancel leaves it off and keeps strava_order_mode intact.
        await t.tap(swFinder);
        await t.pumpAndSettle();
        expect(asked, ['strava_auto_unorder_all']);
        expect(c.get('strava_auto_unorder_all'), isFalse);
        expect(c.get('strava_order_mode'), 'auto');

        // Confirm turns it on and switches strava_order_mode back to confirm.
        answer = 'confirm';
        await t.tap(swFinder);
        await t.pumpAndSettle();
        expect(c.get('strava_auto_unorder_all'), isTrue);
        expect(c.get('strava_order_mode'), 'confirm');

        // Rebuild view with updated config so the switch reflects `true`.
        await t.pumpWidget(_app(c, narrow: true));
        expect(t.widget<SwitchListTile>(swFinder).value, isTrue);

        // Turning it off saves without asking again.
        await t.tap(swFinder);
        await t.pumpAndSettle();
        expect(asked, ['strava_auto_unorder_all', 'strava_auto_unorder_all']);
        expect(c.get('strava_auto_unorder_all'), isFalse);
      });

      testWidgets('interval is clamped', (t) async {
        final c = _controller();
        await _openSection(t, c, 'rules');
        for (final (raw, expected) in [('0', 1), ('15', 15), ('2,7', 2)]) {
          await t.enterText(
              find.byKey(const Key('auto:rule:interval')), raw);
          await t.pump();
          // Blur-commit via focus change.
          FocusManager.instance.primaryFocus?.unfocus();
          await t.pump();
          expect(c.get('check_interval_minutes'), expected);
        }
      });

      test('invalid cutoff is not saved', () {
        final c = _controller({'lunch_order_cutoff_time': '12:00'});
        expect(c.commitCutoff('25:99'), isFalse);
        expect(c.get('lunch_order_cutoff_time'), '12:00');
        expect(c.commitCutoff(''), isTrue);
      });
    });

    group('browser', () {
      testWidgets('failed autostart reverts the switch', (t) async {
        final c = SettingsController({},
            autostartEnabled: () => false,
            setAutostart: (_) => false);
        await _openSection(t, c, 'browser');
        await t.tap(find.byKey(const Key('browser:autostart')));
        await t.pumpAndSettle();
        // Rejected: the switch keeps the old state.
        expect(
            t.widget<SwitchListTile>(
                find.byKey(const Key('browser:autostart'))).value,
            isFalse);
        expect(SnackLog.last, Strings.get('autostart_failed'));
      });

      testWidgets('store build points autostart to windows settings',
          (t) async {
        final c = SettingsController({}, storeManaged: true);
        await _openSection(t, c, 'browser');
        expect(
            find.text(Strings.get('autostart_store_managed')), findsOneWidget);
        expect(find.text(Strings.get('autostart_open_settings')),
            findsOneWidget);
        expect(find.text(Strings.get('autostart')), findsNothing);
      });
    });
  });

  group('B5 school calendar presets', () {
    testWidgets(
        'preset dropdown lists all core presets plus custom and selects saved school_preset_id',
        (t) async {
      Strings.lang = 'cs';
      final options = core.presetOptions('cs');
      expect(options, isNotEmpty);
      final targetPreset = options.first;
      final c = _controller({'school_preset_id': targetPreset.$1});

      await _openSection(t, c, 'calendar');

      final dropdown = t.widget<DropdownButtonFormField<String>>(
          find.byType(DropdownButtonFormField<String>).first);
      expect(dropdown.initialValue, targetPreset.$1);

      await t.tap(find.byType(DropdownButtonFormField<String>).first);
      await t.pumpAndSettle();

      for (final (_, title) in options) {
        expect(find.text(title), findsAtLeastNWidgets(1));
      }
      expect(find.text(Strings.get('cal_custom_opt')), findsOneWidget);
    });

    testWidgets(
        'known preset populates empty semester fields from presetCloses without writing config on blur',
        (t) async {
      Strings.lang = 'cs';
      final withCloses = core
          .presetOptions('cs')
          .firstWhere((e) => core.presetCloses(e.$1).$1.isNotEmpty);
      final (expectedSem1, expectedSem2) = core.presetCloses(withCloses.$1);
      expect(expectedSem2, isNotEmpty);

      final cfg = <String, dynamic>{
        'school_preset_id': withCloses.$1,
        'user_free_days': <Object>[],
      };
      final c = SettingsController(cfg);
      await _openSection(t, c, 'calendar');

      final sem1Field =
          t.widget<TextField>(find.byKey(const Key('auto:cal:sem1')));
      final sem2Field =
          t.widget<TextField>(find.byKey(const Key('auto:cal:sem2')));
      expect(sem1Field.controller?.text, expectedSem1);
      expect(sem2Field.controller?.text, expectedSem2);

      // Focusing and unfocusing without editing must not write config overrides.
      await t.tap(find.byKey(const Key('auto:cal:sem1')));
      await t.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pump();
      await t.tap(find.byKey(const Key('auto:cal:sem2')));
      await t.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pump();

      expect(cfg.containsKey('sem1_close'), isFalse);
      expect(cfg.containsKey('sem2_close'), isFalse);
    });

    testWidgets(
        'changing preset updates semester defaults when no override exists and empty hints are omitted',
        (t) async {
      Strings.lang = 'cs';
      final options = core.presetOptions('cs');
      final withCloses =
          options.firstWhere((e) => core.presetCloses(e.$1).$1.isNotEmpty);
      final (expectedSem1, expectedSem2) = core.presetCloses(withCloses.$1);

      final c = _controller({'school_preset_id': 'custom'});
      t.view.physicalSize = const Size(800, 4000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      c.settingsSection = 'calendar';
      c.settingsOpen = true;

      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SettingsView(
                controller: c,
                narrow: true,
                onChanged: () => setState(() {}),
              ),
            ),
          ),
        ),
      );
      await t.pump();

      // Custom preset has no close dates, so hintText must be null rather than duplicating label.
      final initialSem1 =
          t.widget<TextField>(find.byKey(const Key('auto:cal:sem1')));
      expect(initialSem1.decoration?.hintText, isNull);
      final addDateField =
          t.widget<TextField>(find.byKey(const Key('auto:cal:add_date')));
      expect(addDateField.decoration?.hintText, isNull);

      await t.tap(find.byType(DropdownButtonFormField<String>).first);
      await t.pumpAndSettle();
      await t.tap(find.text(withCloses.$2).last);
      await t.pumpAndSettle();

      expect(c.get('school_preset_id'), withCloses.$1);
      final updatedSem1 =
          t.widget<TextField>(find.byKey(const Key('auto:cal:sem1')));
      final updatedSem2 =
          t.widget<TextField>(find.byKey(const Key('auto:cal:sem2')));
      expect(updatedSem1.controller?.text, expectedSem1);
      expect(updatedSem2.controller?.text, expectedSem2);
    });

    testWidgets(
        'M2: opening and closing dropdown without change or re-picking current preset writes nothing',
        (t) async {
      Strings.lang = 'cs';
      final tmp =
          Directory.systemTemp.createTempSync('strakalari_b5_dropdown_');
      core.setEnvironmentOverride(
          {'STRAKALARI_DATA_DIR': tmp.path, 'STRAKALARI_NO_KEYRING': '1'});
      addTearDown(() {
        core.setEnvironmentOverride(null);
        try {
          tmp.deleteSync(recursive: true);
        } catch (_) {}
      });

      final cfgPath = core.resolvePath('config.json');
      File(cfgPath).writeAsStringSync(jsonEncode({
        'school_preset_id': 'gekom_2026_2027',
        'tutorials_enabled': false,
      }));
      final beforeText = File(cfgPath).readAsStringSync();
      final beforeMtime = File(cfgPath).lastModifiedSync();

      final s = AppState();
      var saveCount = 0;
      s.configListeners.add(() => saveCount++);
      s.setSettingsSection('calendar');

      t.view.physicalSize = const Size(800, 4000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(() => _SeededAppState(s)),
          ],
          child: const MaterialApp(
            home: Scaffold(body: LiveSettingsView(narrow: true)),
          ),
        ),
      );
      await t.pumpAndSettle();

      final dd = find.byType(DropdownButtonFormField<String>).first;
      final selectedTitle = core
          .presetOptions('cs')
          .firstWhere((e) => e.$1 == 'gekom_2026_2027')
          .$2;

      // (1) Open and dismiss without picking.
      await t.tap(dd);
      await t.pumpAndSettle();
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();

      expect(saveCount, 0);
      expect(s.get('school_preset_id'), 'gekom_2026_2027');
      expect(File(cfgPath).readAsStringSync(), beforeText);
      expect(File(cfgPath).lastModifiedSync(), beforeMtime);

      // (2) Open and re-pick the already selected preset.
      await t.tap(dd);
      await t.pumpAndSettle();
      await t.tap(find.text(selectedTitle).last);
      await t.pumpAndSettle();

      expect(saveCount, 0);
      expect(s.get('school_preset_id'), 'gekom_2026_2027');
      expect(File(cfgPath).readAsStringSync(), beforeText);
      expect(File(cfgPath).lastModifiedSync(), beforeMtime);
    });
  });

  group('B6 notification event labels', () {
    testWidgets(
        'every notification event renders its localized cs and en label without raw keys',
        (t) async {
      final prevLang = Strings.lang;
      addTearDown(() => Strings.lang = prevLang);

      for (final lang in ['cs', 'en']) {
        Strings.lang = lang;
        final c = _controller();
        await _openSection(t, c, 'notifications');

        for (final event in kNotificationEvents) {
          final label = Strings.get('notif_$event');
          expect(label, isNotEmpty);
          expect(label, isNot('notif_$event'));
          expect(label, isNot(event));
          expect(find.text(label), findsOneWidget);
          expect(find.text(event), findsNothing);
        }
      }
    });
  });

  group('O1 notification defaults', () {
    testWidgets(
        'refresh_done and refresh_failed default to off while other events stay on',
        (t) async {
      const offByDefault = {'refresh_done', 'refresh_failed'};

      for (final initial in [null, <String, dynamic>{}]) {
        final c = _controller({'notifications': initial});
        await _openSection(t, c, 'notifications');

        for (final event in kNotificationEvents) {
          final tile = t.widget<SwitchListTile>(
            find.byKey(Key('notif:$event')),
          );
          expect(
            tile.value,
            offByDefault.contains(event) ? isFalse : isTrue,
            reason: '$event with $initial',
          );
        }
      }

      final enabled = _controller({
        'notifications': {'refresh_done': true, 'refresh_failed': true},
      });
      await _openSection(t, enabled, 'notifications');
      expect(
        t.widget<SwitchListTile>(find.byKey(const Key('notif:refresh_done'))).value,
        isTrue,
      );
      expect(
        t.widget<SwitchListTile>(find.byKey(const Key('notif:refresh_failed'))).value,
        isTrue,
      );
    });
  });

  group('B9 background switch rebuilds', () {
    testWidgets('tapping run_in_background updates switch state immediately',
        (t) async {
      Strings.lang = 'cs';
      t.view.physicalSize = const Size(800, 4000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final c = _controller({'run_in_background': true});
      c.settingsSection = 'browser';
      c.settingsOpen = true;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SettingsView(
                controller: c,
                narrow: true,
                platform: 'android',
                onChanged: () => setState(() {}),
              ),
            ),
          ),
        ),
      );
      await t.pump();

      final switchFinder = find.widgetWithText(
        SwitchListTile,
        Strings.get('run_in_background'),
      );
      expect(switchFinder, findsOneWidget);
      expect(t.widget<SwitchListTile>(switchFinder).value, isTrue);

      await t.tap(switchFinder);
      await t.pump();
      expect(c.get('run_in_background'), isFalse);
      expect(t.widget<SwitchListTile>(switchFinder).value, isFalse);

      await t.tap(switchFinder);
      await t.pump();
      expect(c.get('run_in_background'), isTrue);
      expect(t.widget<SwitchListTile>(switchFinder).value, isTrue);
    });

    for (final spec in [
      (
        label: 'use_strava',
        section: 'accounts',
        platform: 'windows',
        storeManaged: false,
        configKey: 'use_strava',
        titleKey: 'use_strava',
        initial: true,
      ),
      (
        label: 'minimize_to_tray (storeManaged)',
        section: 'browser',
        platform: 'windows',
        storeManaged: true,
        configKey: 'minimize_to_tray',
        titleKey: 'minimize_to_tray',
        initial: true,
      ),
      (
        label: 'minimize_to_tray (classic)',
        section: 'browser',
        platform: 'windows',
        storeManaged: false,
        configKey: 'minimize_to_tray',
        titleKey: 'minimize_to_tray',
        initial: true,
      ),
      (
        label: 'gemini_auto_enabled',
        section: 'ai',
        platform: 'windows',
        storeManaged: false,
        configKey: 'gemini_auto_enabled',
        titleKey: 'ai_auto_enable',
        initial: false,
      ),
    ]) {
      testWidgets('tapping ${spec.label} updates switch state immediately',
          (t) async {
        Strings.lang = 'cs';
        t.view.physicalSize = const Size(800, 4000);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);

        final c = SettingsController(
          {spec.configKey: spec.initial},
          storeManaged: spec.storeManaged,
        );
        c.settingsSection = spec.section;
        c.settingsOpen = true;
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => SettingsView(
                  controller: c,
                  narrow: true,
                  platform: spec.platform,
                  onChanged: () => setState(() {}),
                ),
              ),
            ),
          ),
        );
        await t.pump();

        final switchFinder = find.widgetWithText(
          SwitchListTile,
          Strings.get(spec.titleKey),
        );
        expect(switchFinder, findsOneWidget);
        expect(t.widget<SwitchListTile>(switchFinder).value, spec.initial);

        await t.tap(switchFinder);
        await t.pump();
        expect(c.get(spec.configKey), !spec.initial);
        expect(t.widget<SwitchListTile>(switchFinder).value, !spec.initial);

        await t.tap(switchFinder);
        await t.pump();
        expect(c.get(spec.configKey), spec.initial);
        expect(t.widget<SwitchListTile>(switchFinder).value, spec.initial);
      });
    }
  });

  group('F1 Settings → Škola & limits link', () {
    testWidgets(
        'sec_calendar is localized as Škola/School and hosts MarksBandsCard saving & resetting bands',
        (t) async {
      final prevLang = Strings.lang;
      addTearDown(() => Strings.lang = prevLang);

      Strings.lang = 'cs';
      expect(Strings.get('sec_calendar'), 'Škola');
      Strings.lang = 'en';
      expect(Strings.get('sec_calendar'), 'School');
      Strings.lang = 'cs';

      final c = _controller({
        'school_preset_id': 'gekom_2026_2027',
        'marks_percent_bands': <double>[],
        'user_free_days': [],
      });
      t.view.physicalSize = const Size(800, 4000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      c.settingsSection = 'calendar';
      c.settingsOpen = true;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SettingsView(
                controller: c,
                narrow: true,
                onChanged: () => setState(() {}),
              ),
            ),
          ),
        ),
      );
      await t.pump();

      // GEKOM preset bands displayed.
      expect(
        find.text(Strings.format(
            'marks_bands_src_preset', {'school': 'GEKOM 2026/2027'})),
        findsOneWidget,
      );
      expect(find.text('1: 100–87 · 2: 87–72 · 3: 72–55 · 4: 55–40 · 5: 40–0 %'),
          findsOneWidget);

      // Edit first boundary and save -> writes marks_percent_bands and shows Reset.
      await t.enterText(find.byKey(const Key('marks:band:1')), '90');
      await t.tap(find.byKey(const Key('marks:bands_save')));
      await t.pumpAndSettle();

      expect(c.get('marks_percent_bands'), [90.0, 72.0, 55.0, 40.0]);
      expect(find.text(Strings.get('marks_bands_src_user')), findsOneWidget);

      // Reset with "Podle školy" clears marks_percent_bands.
      await t.tap(find.byKey(const Key('marks:bands_reset')));
      await t.pumpAndSettle();
      expect(c.get('marks_percent_bands'), isEmpty);
      expect(
        find.text(Strings.format(
            'marks_bands_src_preset', {'school': 'GEKOM 2026/2027'})),
        findsOneWidget,
      );
    });

    testWidgets(
        'Settings → limits shows link to Absences instead of duplicate editor',
        (t) async {
      Strings.lang = 'cs';
      final c = _controller({'absence': {'Matematika': 10.0}});
      await _openSection(t, c, 'limits');

      expect(find.byKey(const Key('settings:go_absences_limits')), findsOneWidget);
      expect(find.text(Strings.get('open_limits')), findsOneWidget);
      expect(find.byType(LimitsPage), findsNothing);
      expect(find.byType(AutosaveField), findsNothing);

      // Tapping the button navigates to /absences/limits?from=settings.
      final tmp = Directory.systemTemp.createTempSync('strakalari_set_lim_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      core.setEnvironmentOverride(
          {'STRAKALARI_DATA_DIR': tmp.path, 'STRAKALARI_NO_KEYRING': '1'});
      addTearDown(() => core.setEnvironmentOverride(null));

      final s = AppState(
        configData: {
          'language': 'cs',
          'tutorials_enabled': false,
          'bakalari_url': 'http://127.0.0.1:18080',
          'bakalari_username': 'demo',
          'bakalari_password': 'pw',
        },
        data: {
          'absence': {'Matematika': 10.0},
        },
      );
      s.demoMode = false;
      s.setSettingsSection('limits');

      final router = buildRouter(initialLocation: '/settings');
      addTearDown(router.dispose);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(() => _SeededAppState(s)),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('settings:go_absences_limits')));
      await t.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.uri.toString(),
        '/absences/limits?from=settings',
      );
      expect(find.byType(LimitsPage), findsOneWidget);
    });

    group('F6 refresh schedule & live data-usage estimator (§8.1)', () {
      testWidgets('Android shows all 5 controls, chips update live estimate, and Doze note shows',
          (t) async {
        t.view.physicalSize = const Size(420, 2200);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.resetPhysicalSize);

        final c = SettingsController(
          {
            'check_interval_minutes': 5,
            'check_interval_mobile_minutes': 5,
            'check_interval_off_hours_minutes': 60,
            'refresh_wifi_always_fast': true,
            'use_strava': true,
          },
          isAndroid: true,
        );
        await _openSection(t, c, 'rules');

        expect(find.byKey(const Key('rule:interval')), findsOneWidget);
        expect(find.byKey(const Key('rule:interval_mobile')), findsOneWidget);
        expect(find.byKey(const Key('rule:wifi_always_fast')), findsOneWidget);
        expect(find.byKey(const Key('rule:interval_off_hours')), findsOneWidget);
        expect(find.byKey(const Key('rule:data_estimate')), findsOneWidget);
        expect(find.text(Strings.get('data_estimate_doze')), findsOneWidget);

        // Tap 15 min mobile chip -> saves 15 and updates data estimate live!
        final beforeText = (t.widget<Text>(find
                .descendant(
                    of: find.byKey(const Key('rule:data_estimate')),
                    matching: find.byType(Text))
                .first))
            .data!;
        await t.tap(find.byKey(const Key('rule:interval_mobile:chip:15')));
        await t.pumpAndSettle();
        expect(c.get('check_interval_mobile_minutes'), 15);
        final afterText = (t.widget<Text>(find
                .descendant(
                    of: find.byKey(const Key('rule:data_estimate')),
                    matching: find.byType(Text))
                .first))
            .data!;
        expect(afterText, isNot(beforeText));
      });

      testWidgets('Desktop hides mobile field and Doze note, toggles off-hours dropdown with switch',
          (t) async {
        t.view.physicalSize = const Size(800, 2200);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.resetPhysicalSize);

        final c = SettingsController(
          {
            'check_interval_minutes': 5,
            'refresh_wifi_always_fast': true,
            'check_interval_off_hours_minutes': 60,
          },
          isAndroid: false,
          isIos: false,
        );
        await _openSection(t, c, 'rules');

        expect(find.byKey(const Key('rule:interval')), findsOneWidget);
        expect(find.byKey(const Key('rule:interval_mobile')), findsNothing);
        expect(find.byKey(const Key('rule:wifi_always_fast')), findsOneWidget);
        expect(find.byKey(const Key('rule:interval_off_hours')), findsNothing);
        expect(find.byKey(const Key('rule:data_estimate')), findsOneWidget);
        expect(find.text(Strings.get('data_estimate_doze')), findsNothing);

        // Turn switch off -> off-hours dropdown appears!
        await t.tap(find.byKey(const Key('rule:wifi_always_fast')));
        await t.pumpAndSettle();
        expect(c.get('refresh_wifi_always_fast'), isFalse);
        expect(find.byKey(const Key('rule:interval_off_hours')), findsOneWidget);
      });

      testWidgets('iOS shows only control 1 and no estimate panel even when Strings.isMobile is true (R8a N2)',
          (t) async {
        final prevMobile = Strings.isMobile;
        Strings.isMobile = true;
        addTearDown(() => Strings.isMobile = prevMobile);
        t.view.physicalSize = const Size(420, 2000);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.resetPhysicalSize);

        final c = SettingsController(
          {'check_interval_minutes': 5},
          isAndroid: false,
          isIos: true,
        );
        await _openSection(t, c, 'rules');

        expect(find.byKey(const Key('rule:interval')), findsOneWidget);
        expect(find.byKey(const Key('rule:interval_mobile')), findsNothing);
        expect(find.byKey(const Key('rule:wifi_always_fast')), findsNothing);
        expect(find.byKey(const Key('rule:interval_off_hours')), findsNothing);
        expect(find.byKey(const Key('rule:data_estimate')), findsNothing);
      });

      testWidgets(
          'BackgroundOverview preview uses current network interval (Wi-Fi 5 vs mobile 10 on metered, R8 S3)',
          (t) async {
        final dir = Directory.systemTemp.createTempSync('strakalari_s3_');
        core.setEnvironmentOverride({
          'STRAKALARI_DATA_DIR': dir.path,
          'STRAKALARI_NO_KEYRING': '1',
        });
        addTearDown(() {
          core.setEnvironmentOverride(null);
          if (dir.existsSync()) dir.deleteSync(recursive: true);
        });

        final s = AppState(
          configData: {
            'check_interval_minutes': 5,
            'check_interval_mobile_minutes': 10,
            'background_notification_items': const <String>[],
          },
          data: const {},
        );
        s.networkKind = core.NetworkKind.metered;

        final cMetered = settingsControllerFor(s);
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: BackgroundOverview(controller: cMetered),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();

        expect(
          find.text(Strings.format('bg_notif_text', {'n': 10})),
          findsOneWidget,
        );
        expect(
          find.text(Strings.format('bg_notif_text', {'n': 5})),
          findsNothing,
        );

        s.networkKind = core.NetworkKind.unmetered;
        final cUnmetered = settingsControllerFor(s);
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: BackgroundOverview(controller: cUnmetered),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();

        expect(
          find.text(Strings.format('bg_notif_text', {'n': 5})),
          findsOneWidget,
        );
      });
    });
  });
}

class _SeededAppState extends AppStateController {
  final AppState seeded;
  _SeededAppState(this.seeded);

  @override
  AppState build() {
    seeded.onChanged = () {
      // ignore: avoid_self_assignment
      state = state;
    };
    seeded.onProgress = seeded.onChanged;
    return seeded;
  }
}
