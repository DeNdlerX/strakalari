import 'package:app/features/settings/settings_controller.dart';
import 'package:app/features/settings/settings_view.dart';
import 'package:app/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<SettingsController> pump(WidgetTester t, {required bool narrow}) async {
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
    return c;
  }

  testWidgets('phones pick the table and the list style', (t) async {
    final c = await pump(t, narrow: true);
    expect(find.text(Strings.get('tt_phone_table')), findsOneWidget);
    expect(c.get('timetable_phone_table', 'fit'), 'fit');
    expect(c.get('timetable_list_style', 'day'), 'day');

    await t.tap(find.byKey(const ValueKey('timetable_phone_table-detailed')));
    await t.pump();
    expect(c.get('timetable_phone_table'), 'detailed');

    await t.tap(find.byKey(const ValueKey('timetable_list_style-week')));
    await t.pump();
    expect(c.get('timetable_list_style'), 'week');
  });

  testWidgets('wide screens only pick the list style', (t) async {
    await pump(t, narrow: false);
    expect(find.text(Strings.get('tt_phone_table')), findsNothing);
    expect(find.byKey(const ValueKey('timetable_list_style-day')),
        findsOneWidget);
  });
}
