// Application router: shell routes, sub-routes, More page, and setup wizard.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:strakalari_core/strakalari_core.dart';

import '../controllers/app_state.dart';
import '../features/absences/absences_live.dart';
import '../features/absences/limits_page.dart';
import '../features/activity/activity_live.dart';
import '../features/events/events_live.dart';
import '../features/komens/komens_live.dart';
import '../features/lunches/lunches_live.dart';
import '../features/marks/marks_live.dart';
import '../features/more.dart';
import '../features/planner/planner_live.dart';
import '../features/settings/settings_live.dart';
import '../features/timetable/timetable_live.dart';
import '../features/today/today_live.dart';
import '../features/wizard/wizard_live.dart';
import '../shell/scaffold.dart';
import '../widgets/account_switcher.dart';

/// The nine rail routes, in rail order.
const List<String> shellRoutes = [
  'today',
  'timetable',
  'komens',
  'events',
  'absences',
  'marks',
  'lunches',
  'activity',
  'settings',
];

/// Narrow (phone portrait) bottom-bar tabs, default layout.
const List<String> narrowTabs = [
  'today',
  'timetable',
  'marks',
  'lunches',
  'more',
];

/// Narrow-layout screens accessed from the More page, default layout.
const List<String> moreRoutes = [
  'komens',
  'events',
  'absences',
  'activity',
  'settings',
];

/// Screens the user can put in the phone's bottom bar (rail order).
/// Settings always stays under More.
const List<String> barChoices = [
  'today',
  'timetable',
  'komens',
  'events',
  'absences',
  'marks',
  'lunches',
  'activity',
];

/// Default bar screens (without More).
const List<String> defaultBarTabs = [
  'today',
  'timetable',
  'marks',
  'lunches',
];

/// How many screens fit the bottom bar next to More.
const int maxBarTabs = 4;

/// The bar screens from the `narrow_tabs` setting: known, unique, in the
/// user's chosen order, at most [maxBarTabs]; anything unusable means the
/// default bar.
List<String> barTabsFrom(Object? raw) {
  final tabs = <String>[];
  if (raw is List) {
    for (final entry in raw) {
      final r = '$entry';
      if (barChoices.contains(r) && !tabs.contains(r)) {
        tabs.add(r);
        if (tabs.length >= maxBarTabs) break;
      }
    }
  }
  if (tabs.isEmpty) return List<String>.of(defaultBarTabs);
  return tabs;
}

/// Primary ("home") route for phone Back navigation: `today` when it sits in
/// the bottom bar, otherwise the bar's first tab.
String homeRouteFor(List<String> bar) =>
    bar.contains('today') ? 'today' : bar.first;

/// Bottom-bar tabs for [bar]: the chosen screens, then More.
List<String> narrowTabsFor(List<String> bar) => [...bar, 'more'];

/// More-page screens for [bar]: every other screen, then Settings.
List<String> moreRoutesFor(List<String> bar) => [
      for (final r in barChoices)
        if (!bar.contains(r)) r,
      'settings',
    ];

/// Location for [route] (`today` → `/today`).
String routeLocation(String route) => '/$route';

/// Accepts only known shell routes or `'more'` as a `?from=` back-navigation
/// origin; `null` or any unknown value returns `null` (falling back to
/// `'absences'`).
String? sanitizeBackOrigin(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  if (shellRoutes.contains(raw) || raw == 'more') return raw;
  return null;
}

/// Route name for a location (`/lunches` → `lunches`, `/` → `today`).
String routeForLocation(String location) {
  final seg = location.split('?').first.split('#').first;
  final name = seg.startsWith('/') ? seg.substring(1) : seg;
  if (name.isEmpty) return 'today';
  if (name == 'planner') return 'absences/plan';
  if (name == 'absences/plan' || name == 'absences/limits') return name;
  if (shellRoutes.contains(name)) return name;
  if (name == 'more' || name == 'wizard') return name;
  return 'today';
}

GoRoute _route(String name) => GoRoute(
      path: '/$name',
      name: name,
      builder: (context, state) {
        final size = MediaQuery.sizeOf(context);
        final narrow = (size.width > 0 && size.width < 720) ||
            (size.height > 0 && size.height < 520);
        final Widget body = switch (name) {
          'today' => LiveTodayView(narrow: narrow),
          'timetable' => LiveTimetableView(narrow: narrow),
          'komens' => LiveKomensView(narrow: narrow),
          'events' => LiveEventsView(narrow: narrow),
          'absences' => LiveAbsencesView(narrow: narrow),
          'marks' => LiveMarksView(narrow: narrow),
          'lunches' => LiveLunchesView(narrow: narrow),
          'activity' => LiveActivityView(narrow: narrow),
          'settings' => LiveSettingsView(narrow: narrow),
          'more' => Consumer(
              builder: (context, ref, _) {
                final appState = ref.watch(appStateProvider);
                final multi = appState.isMultiAccount;
                final activeId = appState.activeAccountId;
                final summary = (multi && activeId != null)
                    ? appState.accountSummary(activeId)
                    : ('', '');
                return MorePage(
                  routes: moreRoutesFor(appState.barTabs),
                  tokens: appState.appTokens,
                  isAndroid: mobilePlatform() == 'android',
                  activeAccountLabel:
                      multi ? appState.activeAccountDisplayLabel : null,
                  activeAccountSubtitle: multi
                      ? formatAccountSubtitle(summary.$1, summary.$2)
                      : null,
                  onSwitchAccount: multi
                      ? () => showAccountSwitcher(
                            context,
                            appState: appState,
                            tok: appState.tok,
                            narrow: narrow,
                            onManageAccounts: () =>
                                context.go(routeLocation('settings')),
                          )
                      : null,
                  onOpen: (r) => openMoreRoute(
                    appState,
                    r,
                    (target) => context.go(routeLocation(target)),
                  ),
                );
              },
            ),
          _ => LiveTodayView(narrow: narrow),
        };
        return ShellBackScope(route: name, child: body);
      },
    );

/// The app router. The Shell wraps every route (persistent scaffold);
/// `/` redirects to `/today`.
GoRouter buildRouter({String initialLocation = '/today'}) => GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: '/',
          redirect: (context, state) => '/today',
        ),
        GoRoute(
          path: '/planner',
          redirect: (_, _) => '/absences/plan',
        ),
        GoRoute(
          path: '/wizard',
          name: 'wizard',
          builder: (context, state) => Consumer(
            builder: (context, ref, _) {
              final appState = ref.watch(appStateProvider);
              final size = MediaQuery.sizeOf(context);
              final narrow = (size.width > 0 && size.width < 720) ||
                  (size.height > 0 && size.height < 520);
              final tokens = appState.appTokens;
              // The wizard also pops the queued error dialog and snack
              // (app.py calls `_maybe_show_error` in its wizard branch).
              popPendingMessages(context, appState, tokens,
                  ref.read(appStateProvider.notifier));
              return Scaffold(
                body: SafeArea(
                  child: LiveWizardView(tokens: tokens, narrow: narrow),
                ),
              );
            },
          ),
        ),
        ShellRoute(
          builder: (context, state, child) => AppScaffold(
            location: state.uri.path,
            child: child,
          ),
          routes: [
            for (final name in shellRoutes) _route(name),
            GoRoute(
              path: '/absences/plan',
              name: 'absences/plan',
              builder: (context, state) {
                final from =
                    sanitizeBackOrigin(state.uri.queryParameters['from']);
                return ShellBackScope(
                  route: 'absences/plan',
                  from: from,
                  child: Consumer(
                    builder: (context, ref, _) {
                      final appState = ref.watch(appStateProvider);
                      final size = MediaQuery.sizeOf(context);
                      final narrow = (size.width > 0 && size.width < 720) ||
                          (size.height > 0 && size.height < 520);
                      return LivePlannerPage(
                        tokens: appState.appTokens,
                        narrow: narrow,
                        onBack: () =>
                            context.go(routeLocation(from ?? 'absences')),
                      );
                    },
                  ),
                );
              },
            ),
            GoRoute(
              path: '/absences/limits',
              name: 'absences/limits',
              builder: (context, state) {
                final from =
                    sanitizeBackOrigin(state.uri.queryParameters['from']);
                return ShellBackScope(
                  route: 'absences/limits',
                  from: from,
                  child: Consumer(
                    builder: (context, ref, _) {
                      final appState = ref.watch(appStateProvider);
                      final size = MediaQuery.sizeOf(context);
                      final narrow = (size.width > 0 && size.width < 720) ||
                          (size.height > 0 && size.height < 520);
                      return LiveLimitsPage(
                        tokens: appState.appTokens,
                        narrow: narrow,
                        onBack: () =>
                            context.go(routeLocation(from ?? 'absences')),
                      );
                    },
                  ),
                );
              },
            ),
            _route('more'),
          ],
        ),
      ],
    );
