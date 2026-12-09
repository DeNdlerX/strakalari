// The phone bottom bar: which screens it holds and which go under More.

import 'dart:io';

import 'package:app/controllers/app_state.dart';
import 'package:app/features/more.dart';
import 'package:app/features/settings/settings_controller.dart';
import 'package:app/features/settings/settings_view.dart';
import 'package:app/l10n/strings.dart';
import 'package:app/shell/router.dart';
import 'package:app/shell/scaffold.dart';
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

    test('keeps known screens once, in user order, at most four', () {
      expect(barTabsFrom(['marks', 'komens', 'marks', 'settings']),
          ['marks', 'komens']);
      expect(
          barTabsFrom(['activity', 'lunches', 'marks', 'absences', 'today']),
          ['activity', 'lunches', 'marks', 'absences']);
    });

    test('homeRouteFor and backTarget work when today is moved to More', () {
      final bar = ['komens', 'timetable', 'marks'];
      final more = moreRoutesFor(bar);
      final home = homeRouteFor(bar);
      expect(home, 'komens');
      expect(
          backTarget(
              route: 'today',
              narrow: true,
              wizardShown: false,
              more: more,
              home: home),
          'more');
      expect(
          backTarget(
              route: 'komens',
              narrow: true,
              wizardShown: false,
              more: more,
              home: home),
          isNull);
      expect(
          backTarget(
              route: 'marks',
              narrow: true,
              wizardShown: false,
              more: more,
              home: home),
          'komens');
    });

    test('More lists every other screen, then Settings', () {
      expect(moreRoutesFor(['today', 'komens']), [
        'timetable',
        'events',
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
        'events',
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

    testWidgets('shows the chosen screens in order and puts the rest under More',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final state = container.read(appStateProvider);
      state.wizardDismissed = true;
      state.config.data['narrow_tabs'] = ['komens', 'today'];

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
      expect(bar2.selectedIndex, 0);
      expect(find.byKey(const ValueKey('topbar_back_btn')), findsNothing);
    });

    testWidgets('topbar back button on Today returns to More when Today is under More',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final state = container.read(appStateProvider);
      state.wizardDismissed = true;
      state.config.data['narrow_tabs'] = ['komens', 'marks'];

      final router = buildRouter(initialLocation: '/today');
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          theme: tokensFor('dark').toThemeData(),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('topbar_back_btn')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('topbar_back_btn')));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/more');
    });
  });

  group('settings picker', () {
    Future<void> pump(WidgetTester t, SettingsController c) async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(body: SettingsView(controller: c, narrow: true))));
    }

    testWidgets('adds, removes, drags to reorder/swap, and resets screens',
        (t) async {
      Strings.lang = 'cs';
      t.view.physicalSize = const Size(420, 4000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final c = SettingsController({'narrow_tabs': <String>[]})
        ..settingsSection = 'appearance';
      await pump(t, c);
      c.settingsOpen = true;
      await pump(t, c);

      // Default 4 are active, so tapping an inactive chip is disabled.
      expect(
          t.widget<ActionChip>(find.byKey(const Key('settings:bar:add:komens')))
              .onPressed,
          isNull);
      expect(find.byKey(const Key('settings:bar:reset')), findsNothing);

      // Drag Komens from Under More onto Lunches in the preview to swap in place.
      final komensCenter =
          t.getCenter(find.byKey(const Key('settings:bar:add:komens')));
      final lunchesPreview =
          t.getCenter(find.byKey(const Key('settings:bar:preview:lunches')));
      final swapGesture = await t.startGesture(komensCenter);
      await t.pump();
      await swapGesture.moveTo(lunchesPreview);
      await t.pump();
      await swapGesture.up();
      await pump(t, c);
      expect(c.get('narrow_tabs'), ['today', 'timetable', 'marks', 'komens']);

      // Drag Komens onto Today in the preview to move it to the first slot.
      final komensPreview =
          t.getCenter(find.byKey(const Key('settings:bar:preview:komens')));
      final todayPreview =
          t.getCenter(find.byKey(const Key('settings:bar:preview:today')));
      final reorderGesture = await t.startGesture(komensPreview);
      await t.pump();
      await reorderGesture.moveTo(todayPreview);
      await t.pump();
      await reorderGesture.up();
      await pump(t, c);
      expect(c.get('narrow_tabs'), ['komens', 'today', 'timetable', 'marks']);

      // Remove a screen via button, then add via tap (appends to the end).
      await t.tap(find.byKey(const Key('settings:bar:remove:marks')));
      await pump(t, c);
      expect(c.get('narrow_tabs'), ['komens', 'today', 'timetable']);

      await t.tap(find.byKey(const Key('settings:bar:add:lunches')));
      await pump(t, c);
      expect(c.get('narrow_tabs'), ['komens', 'today', 'timetable', 'lunches']);

      // Reset restores the default order.
      await t.tap(find.byKey(const Key('settings:bar:reset')));
      await pump(t, c);
      expect(c.get('narrow_tabs'), defaultBarTabs);

      // Last remaining screen cannot be removed.
      c.save({'narrow_tabs': ['marks']});
      await pump(t, c);
      expect(
          t.widget<IconButton>(
                  find.byKey(const Key('settings:bar:remove:marks')))
              .onPressed,
          isNull);
    });

    testWidgets('wide layouts have no bottom bar to set up', (t) async {
      t.view.physicalSize = const Size(1240, 4000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final c = SettingsController({'narrow_tabs': <String>[]})
        ..settingsSection = 'appearance';
      await t.pumpWidget(MaterialApp(
          home: Scaffold(body: SettingsView(controller: c))));
      expect(find.byKey(const Key('settings:bar:preview')), findsNothing);
    });
  });
}
