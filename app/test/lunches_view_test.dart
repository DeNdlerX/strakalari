import 'package:app/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/features/lunches/lunches_controller.dart';
import 'package:app/features/lunches/lunches_view.dart';
import 'package:app/widgets/overlays.dart';

String _day(int offset) {
  final d = DateTime.now().add(Duration(days: offset));
  return '${d.day.toString().padLeft(2, '0')}.'
      '${d.month.toString().padLeft(2, '0')}.${d.year}';
}

LunchController _controller() {
  final c = LunchController({}, readBlacklist: () => []);
  c.stravaOn = true;
  c.isOrderOpen = (_) => true;
  return c;
}

Widget _app(Widget child) {
  SnackLog.clear();
  return MaterialApp(home: Scaffold(body: child));
}

void main() {
  group('lunches_view', () {
    testWidgets('strava off shows accounts card', (t) async {
      final c = LunchController({})..stravaOn = false;
      var opened = false;
      await t.pumpWidget(_app(LunchesView(
        controller: c,
        onOpenSettings: () => opened = true,
      )));
      expect(find.text(Strings.get('strava_disabled_title')), findsOneWidget);
      await t.tap(find.text(Strings.get('go_to_settings')));
      expect(opened, isTrue);
    });

    testWidgets('menu hides past days until asked', (t) async {
      final c = _controller();
      final past = _day(-7);
      final future = _day(7);
      c.food = {
        past: {'p1': 'Staré jídlo (1)'},
        future: {'f1': 'Nové jídlo (1)'},
      };
      await t.pumpWidget(_app(LunchesView(controller: c)));
      expect(find.textContaining('Nové jídlo'), findsOneWidget);
      expect(find.textContaining('Staré jídlo'), findsNothing);
      expect(
          find.text(Strings.format('lunch_show_past', {'n': 1})), findsOneWidget);
      await t.tap(find.text(Strings.format('lunch_show_past', {'n': 1})));
      await t.pump();
      expect(c.showPastLunches, isTrue);
    });

    testWidgets('empty menu explains why, per strava status',
        (t) async {
      for (final (status, key) in [
        ('empty', 'lunch_empty_no_menu'),
        ('no_login', 'lunch_empty_no_login'),
        (null, 'need_credentials'),
      ]) {
        final c = _controller()
          ..food = {}
          ..config['strava_status'] = status;
        await t.pumpWidget(_app(LunchesView(controller: c)));
        expect(find.text(Strings.get('no_data')), findsOneWidget);
        expect(find.text(Strings.get(key)), findsOneWidget);
      }
    });

    testWidgets('picking a meal stages it; send shows pending count',
        (t) async {
      final c = _controller();
      final future = _day(7);
      c.food = {
        future: {
          'jidlo&1&x': 'Vepřové (1)',
          'jidlo&2&x': 'Kuřecí (7)',
        },
      };
      await t.pumpWidget(_app(LunchesView(controller: c)));
      await t.tap(find.textContaining('Kuřecí').first);
      await t.pump();
      expect(c.orders[future], 'jidlo&2&x');
      expect(c.pendingLunchCount, 1);
      // Shell rebuilds on notify; tests re-pump explicitly.
      await t.pumpWidget(_app(LunchesView(controller: c)));
      expect(find.text('${Strings.get('send_orders')} (1)'), findsOneWidget);
      // Day badge says "to send".
      expect(find.text(Strings.get('to_send')), findsWidgets);
    });

    testWidgets('closed day is read-only', (t) async {
      final c = _controller()..isOrderOpen = (_) => false;
      final future = _day(7);
      c.food = {
        future: {'jidlo&1&x': 'Vepřové (1)'},
      };
      await t.pumpWidget(_app(LunchesView(controller: c)));
      expect(
          find.text(Strings.get('lunch_closed_badge')), findsWidgets);
      // Disabled rows are not clickable (like the Flet view): the
      // closed note above them explains why.
      await t.tap(find.textContaining('Vepřové').first,
          warnIfMissed: false);
      await t.pump();
      expect(c.orders.containsKey(future), isFalse);
    });

    testWidgets('web-ordered day shows ordered badge', (t) async {
      final c = _controller();
      final future = _day(7);
      c.food = {
        future: {'jidlo&1&x': 'Vepřové (1)'},
      };
      c.webOrders = {future: 'jidlo&1&x'};
      await t.pumpWidget(_app(LunchesView(controller: c)));
      expect(find.text(Strings.get('web_ordered')), findsOneWidget);
    });

    testWidgets('no-lunch option clears the pick', (t) async {
      final c = _controller();
      final future = _day(7);
      c.food = {
        future: {'jidlo&1&x': 'Vepřové (1)'},
      };
      c.orders = {future: 'jidlo&1&x'};
      c.pendingOrders = {future};
      await t.pumpWidget(_app(LunchesView(controller: c)));
      await t.tap(find.text(Strings.get('no_order_option')));
      await t.pump();
      expect(c.orders.containsKey(future), isFalse);
    });

    test('day status: cancelled / web-ordered / to-send / none', () {
      final c = _controller();
      const day = '07.09.2026';
      final view = LunchesView(controller: c);
      expect(view.dayStatus(day), isNull);
      c.webOrders = {day: 'm&-1&0'};
      c.orders = {day: 'm&-1&0'};
      expect(view.dayStatus(day), isNull);
      c.webOrders = {day: 'm1'};
      c.orders = {day: 'm1'};
      expect(view.dayStatus(day), Strings.get('web_ordered'));
      c.orders = {day: 'm2'};
      c.pendingOrders = {day};
      expect(view.dayStatus(day), Strings.get('to_send'));
      c.cancelledLunches.add(day);
      expect(view.dayStatus(day), Strings.get('no_lunch'));
    });

    testWidgets('free day shows no-school badge and named or generic note',
        (t) async {
      final savedLang = Strings.lang;
      addTearDown(() => Strings.lang = savedLang);

      for (final lang in ['cs', 'en']) {
        Strings.lang = lang;
        final future = _day(7);
        final other = _day(8);
        final c = _controller()
          ..food = {
            future: {'jidlo&1&x': 'Vepřové (1)', 'jidlo&-1&x': 'x'},
            other: {'jidlo2&1&x': 'Ryba (4)', 'jidlo2&-1&x': 'x'},
          }
          ..freeDayLabels = {
            future: 'Podzimní prázdniny',
            other: '',
          };
        await t.pumpWidget(_app(LunchesView(controller: c)));
        expect(find.text(Strings.get('lunch_no_school_badge')),
            findsNWidgets(2));
        expect(
          find.text(Strings.format(
              'lunch_no_school_named', {'label': 'Podzimní prázdniny'})),
          findsOneWidget,
        );
        expect(find.text(Strings.get('lunch_no_school_note')), findsOneWidget);
      }
    });

    test('order past cutoff stages nothing', () {
      final c = _controller()..isOrderOpen = (_) => false;
      var logged = 0;
      c.onLog = (_) => logged++;
      expect(c.orderLunch('07.09.2026', 'abc'), isFalse);
      expect(logged, 1);
      expect(c.orders.containsKey('07.09.2026'), isFalse);
    });

    testWidgets('send button disabled with reason when strava not configured',
        (t) async {
      final c = _controller()..stravaConfigured = false;
      await t.pumpWidget(_app(LunchesView(controller: c)));
      final btn = t.widget<ElevatedButton>(
        find.ancestor(
          of: find.text(Strings.get('send_orders')),
          matching: find.byWidgetPredicate((w) => w is ElevatedButton),
        ),
      );
      expect(btn.onPressed, isNull);
      expect(find.text(Strings.get('strava_not_configured')), findsOneWidget);
    });

    testWidgets('soup row, avoided allergens flagged, allergen chips toggle',
        (t) async {
      t.view.physicalSize = const Size(1400, 2400);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final c = _controller();
      final future = _day(7);
      c.food = {
        future: {'t&1&0': 'oběd 1 - Roláda(01, 07 )', 't&-1&0': 'x'},
      };
      c.soups = {future: 'Frankfurtská(01, 03 )'};
      c.avoidedAllergens = {7};
      final saved = <Set<int>>[];
      c.setAvoidedAllergensHook = (s) {
        saved.add(s);
        return true;
      };
      await t.pumpWidget(_app(LunchesView(controller: c)));

      expect(find.textContaining('Frankfurtská', findRichText: true),
          findsOneWidget);
      expect(find.byIcon(Icons.soup_kitchen_outlined), findsOneWidget);
      // Only the meal lists 07; the soup's 01, 03 are fine.
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      bool tip(Widget w, List<String> parts) =>
          w is Tooltip && parts.every((p) => (w.message ?? '').contains(p));
      expect(
          find.byWidgetPredicate((w) => tip(w, [
                '07 – ${Strings.get('allergen_7')}',
                Strings.get('allergen_avoided'),
              ])),
          findsOneWidget);
      expect(
          find.byWidgetPredicate(
              (w) => tip(w, ['03 – ${Strings.get('allergen_3')}'])),
          findsOneWidget);

      // Allergens start collapsed showing only active avoided chips; tapping
      // the header expands all 14 choices.
      expect(find.byType(FilterChip), findsNWidgets(1));
      expect(
          t.widget<FilterChip>(find.byKey(const Key('allergen:7'))).selected,
          isTrue);
      await t.tap(find.byKey(const Key('allergen:toggle')));
      await t.pump();
      expect(find.byType(FilterChip), findsNWidgets(14));
      await t.tap(find.byKey(const Key('allergen:3')));
      await t.tap(find.byKey(const Key('allergen:7')));
      expect(saved, [
        {3, 7},
        {3},
      ]);
      expect(c.avoidedAllergens, {3});
    });

    testWidgets('auto ordering card exposes toggles and progressive AI controls',
        (t) async {
      t.view.physicalSize = const Size(1400, 2400);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      final c = _controller();
      c.config['gemini_api_key'] = 'AIza-key';
      c.config['strava_order_mode'] = 'confirm';
      c.config['gemini_auto_enabled'] = false;
      c.config['gemini_interval_days'] = 2;

      var openedAi = false;
      await t.pumpWidget(_app(StatefulBuilder(
        builder: (context, setState) {
          c.addListener(() => setState(() {}));
          return LunchesView(
            controller: c,
            onOpenAiSettings: () => openedAi = true,
          );
        },
      )));

      // Auto mode off: primary auto-order and auto-unorder toggles are shown.
      expect(find.byKey(const Key('lunch:auto_order')), findsOneWidget);
      expect(find.byKey(const Key('lunch:auto_unorder_all')), findsOneWidget);
      expect(find.byKey(const Key('lunch:ai_auto')), findsNothing);
      expect(find.byKey(const Key('lunch:auto_cancel')), findsNothing);

      // Enabling auto-unorder-all shows the unorder badge and stays mutually
      // exclusive with auto-order.
      await t.tap(find.byKey(const Key('lunch:auto_unorder_all')));
      await t.pumpAndSettle();
      expect(c.autoUnorderAllEnabled, isTrue);
      expect(c.autoOrderEnabled, isFalse);
      expect(find.text(Strings.get('lunch_auto_status_unorder')), findsOneWidget);

      // Turning auto-order on clears auto-unorder-all and reveals AI/cancel switches.
      await t.tap(find.byKey(const Key('lunch:auto_order')));
      await t.pumpAndSettle();
      expect(c.autoOrderEnabled, isTrue);
      expect(c.autoUnorderAllEnabled, isFalse);
      expect(find.byKey(const Key('lunch:ai_auto')), findsOneWidget);
      expect(find.byKey(const Key('lunch:auto_cancel')), findsOneWidget);
      expect(find.byKey(const Key('lunch:interval:7')), findsNothing);

      // Turning AI auto-pick on reveals compact interval chips.
      await t.tap(find.byKey(const Key('lunch:ai_auto')));
      await t.pump();
      expect(c.aiAutoEnabled, isTrue);
      expect(find.byKey(const Key('lunch:interval:7')), findsOneWidget);

      await t.tap(find.byKey(const Key('lunch:interval:7')));
      await t.pump();
      expect(c.aiIntervalDays, 7);

      // Settings gear jumps directly to AI settings.
      await t.tap(find.byKey(const Key('lunch:open_ai_settings')));
      await t.pump();
      expect(openedAi, isTrue);
    });

    test(
        'applyFoodFilter skips free days while auto-cancel is on and picks them when off (R5 S4)',
        () {
      final free = _day(7);
      final normal = _day(8);
      final c = _controller()
        ..food = {
          free: {'f&1&0': 'Kuřecí (1)', 'f&-1&0': 'x'},
          normal: {'n&1&0': 'Ryba (4)', 'n&-1&0': 'x'},
        }
        ..freeDayLabels = {free: 'Ředitelské volno'};
      c.applyFoodFilter('');
      expect(c.orders.containsKey(free), isFalse);
      expect(c.orders[normal], 'n&1&0');

      c.config['strava_auto_cancel_lunches'] = false;
      c.orders.clear();
      c.pendingOrders.clear();
      c.applyFoodFilter('');
      expect(c.orders[free], 'f&1&0');
      expect(c.orders[normal], 'n&1&0');
    });
  });
}
