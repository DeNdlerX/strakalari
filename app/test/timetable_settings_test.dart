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

      bool selected(String key) => t
          .getSemantics(find.byKey(ValueKey('settings:$key')))
          .flagsCollection
          .isSelected
          .toBoolOrNull() == true;

      expect(find.text(Strings.get('tt_table_compact')), findsOneWidget);
      expect(selected('timetable_table_style:compact'), isTrue);
      expect(selected('timetable_list_style:day'), isTrue);

      await t.tap(find.byKey(
          const ValueKey('settings:timetable_table_style:detailed')));
      await t.pump();
      expect(c.get('timetable_table_style'), 'detailed');
      await t.tap(
          find.byKey(const ValueKey('settings:timetable_list_style:week')));
      await t.pump();
      expect(c.get('timetable_list_style'), 'week');
    });
  }
}
