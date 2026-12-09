import 'package:app/features/settings/settings_controller.dart';
import 'package:app/features/settings/settings_view.dart';
import 'package:app/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final narrow in [true, false]) {
    testWidgets('Vzhled picks the timetable table and list (narrow: $narrow)',
        (t) async {
      Strings.lang = 'cs';
      t.view.physicalSize = Size(narrow ? 420 : 1240, 4000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final c = SettingsController({})..settingsSection = 'appearance';
      Future<void> build() => t.pumpWidget(MaterialApp(
          home: Scaffold(body: SettingsView(controller: c, narrow: narrow))));
      await build();
      c.settingsOpen = true;
      await build();

      Future<void> pick(String field, String option) async {
        await t.tap(find.byKey(ValueKey('settings:$field')));
        await t.pumpAndSettle();
        await t.tap(find.text(Strings.get(option)).last);
        await t.pumpAndSettle();
      }

      await pick('tt_table', 'tt_table_detailed');
      expect(c.get('timetable_table_style'), 'detailed');
      await pick('tt_list', 'tt_list_week');
      expect(c.get('timetable_list_style'), 'week');
    });
  }
}
