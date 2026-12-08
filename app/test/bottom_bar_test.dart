// The phone bottom bar: which screens it holds and which go under More.

import 'dart:io';

import 'package:app/controllers/app_state.dart';
import 'package:app/features/more.dart';
import 'package:app/features/settings/settings_controller.dart';
import 'package:app/features/settings/settings_view.dart';
import 'package:app/l10n/strings.dart';
import 'package:app/shell/router.dart';
import 'package:app/shell/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:strakalari_core/strakalari_core.dart' as core;

void main() {
  group('bar tabs', () {
    test('empty or unusable settings mean the default bar', () {
      final defaults = narrowTabs.where((r) => r != 'more').toList();
      expect(barTabsFrom(const []), defaults);
      expect(barTabsFrom(null), defaults);
      expect(barTabsFrom('marks'), defaults);
      expect(barTabsFrom(['settings', 'more', 'nope']), defaults);
      expect(narrowTabsFor(defaults), narrowTabs);
      expect(moreRoutesFor(defaults), moreRoutes);
    });

    test('keeps known screens once, in rail order, at most four', () {
      expect(barTabsFrom(['marks', 'komens', 'marks', 'settings']),
          ['komens', 'marks']);
      expect(
          barTabsFrom(['activity', 'lunches', 'marks', 'absences', 'today']),
          ['today', 'absences', 'marks', 'lunches']);
    });

    test('More lists every other screen, then Settings', () {
      expect(moreRoutesFor(['today', 'komens']), [
        'timetable',
        'absences',
        'marks',
        'lunches',
        'activity',
        'settings',
      ]);
      final page = MorePage(
          onOpen: (_) {}, routes: moreRoutesFor(['komens']), isAndroid: true);
      expect(page.visibleEntries().map((e) => e.$1).toList(), [
        'today',
        'timetable',
        'absences',
        'marks',
        'lunches',
        'activity',
        'alarm',
        'settings',
      ]);
    });
  });

  group('bar in the shell', () {
    late Directory tmp;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('strakalari_bottom_bar_test_');
      core.setEnvironmentOverride(
          {'STRAKALARI_DATA_DIR': tmp.path, 'STRAKALARI_NO_KEYRING': '1'});
    });

    tearDown(() {
      core.setEnvironmentOverride(null);
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {}
    });

    testWidgets('shows the chosen screens and puts the rest under More',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final state = container.read(appStateProvider);
      state.wizardDismissed = true;
      state.config.data['narrow_tabs'] = ['today', 'komens'];

      final router = buildRouter(initialLocation: '/timetable');
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          theme: tokensFor('dark').toThemeData(),
        ),
      ));
      await tester.pumpAndSettle();

      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.destinations, hasLength(3));
      // Timetable is now a More screen: More stays selected, with a back arrow.
      expect(bar.selectedIndex, 2);
      expect(find.byKey(const ValueKey('topbar_back_btn')), findsOneWidget);

      router.go('/komens');
      await tester.pumpAndSettle();
      final bar2 = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar2.selectedIndex, 1);
      expect(find.byKey(const ValueKey('topbar_back_btn')), findsNothing);
    });
  });

  group('settings picker', () {
    Future<void> pump(WidgetTester t, SettingsController c) async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(body: SettingsView(controller: c, narrow: true))));
    }

    testWidgets('toggles screens, keeps one and at most four', (t) async {
      Strings.lang = 'cs';
      t.view.physicalSize = const Size(800, 4000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final c = SettingsController({'narrow_tabs': <String>[]})
        ..settingsSection = 'appearance';
      await pump(t, c);
      c.settingsOpen = true;
      await pump(t, c);

      FilterChip chip(String route) =>
          t.widget<FilterChip>(find.byKey(Key('settings:bar:$route')));

      // The default four are picked, so the others can't be added.
      expect(chip('marks').selected, isTrue);
      expect(chip('komens').onSelected, isNull);

      await t.tap(find.byKey(const Key('settings:bar:lunches')));
      await pump(t, c);
      expect(c.get('narrow_tabs'), ['today', 'timetable', 'marks']);

      await t.tap(find.byKey(const Key('settings:bar:komens')));
      await pump(t, c);
      expect(c.get('narrow_tabs'), ['today', 'timetable', 'komens', 'marks']);

      c.save({'narrow_tabs': ['marks']});
      await pump(t, c);
      expect(chip('marks').onSelected, isNull); // The last one stays.
    });

    testWidgets('wide layouts have no bottom bar to set up', (t) async {
      t.view.physicalSize = const Size(1240, 4000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final c = SettingsController({'narrow_tabs': <String>[]})
        ..settingsSection = 'appearance';
      await t.pumpWidget(MaterialApp(
          home: Scaffold(body: SettingsView(controller: c))));
      expect(find.byKey(const Key('settings:bar:today')), findsNothing);
    });
  });
}
