// Adaptive application shell: wide navigation rail, narrow bottom bar + More,
// landscape compact rail, top status/refresh bar, and message/error overlays.
//
// Layout follows viewport size (breakpoints: <720 px width or <520 px height
// switches to compact phone navigation).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../controllers/app_state.dart';
import '../l10n/strings.dart';
import '../widgets/account_switcher.dart';
import '../widgets/error_boundary.dart';
import '../widgets/error_dialog.dart';
import '../widgets/overlays.dart'
    show appSnack, TutorialAnchor, TutorialLayerHost;
import 'router.dart';
import 'theme.dart';

/// Narrower than this, the side rail and side-by-side panels don't fit
/// (phones in portrait). Port of `NARROW_MAX_WIDTH`.
const double narrowMaxWidth = 720;

/// Lower than this, the eight rail items don't fit (phones in
/// landscape). Port of `NARROW_MAX_HEIGHT`.
const double narrowMaxHeight = 520;

/// Adaptive layouts. Port of `layout_for()`.
enum ShellLayout { wide, bar, side }

/// True when the window is phone-sized. Port of `is_narrow()`.
bool isNarrowSize(double width, double height) =>
    (width > 0 && width < narrowMaxWidth) ||
    (height > 0 && height < narrowMaxHeight);

/// `wide` (desktop/tablets), `bar` (phone portrait) or `side` (phone
/// landscape: width exceeds height). Port of `layout_for()`.
ShellLayout layoutForSize(double width, double height) {
  if (!isNarrowSize(width, height)) return ShellLayout.wide;
  return (width > height && height > 0) ? ShellLayout.side : ShellLayout.bar;
}

/// Where the phone's Back button leads: a More screen -> More,
/// anything else -> [home]; null on [home] or while the wizard is shown
/// (Back leaves the app). Sub-routes under Absences (`absences/plan` and
/// `absences/limits`) return to their sanitized [from] origin, or `absences`.
/// Port of `back_target()`.
String? backTarget({
  required String route,
  required bool narrow,
  required bool wizardShown,
  String? from,
  List<String> more = moreRoutes,
  String home = 'today',
}) {
  if (wizardShown) return null;
  if (route == 'absences/plan' || route == 'absences/limits') {
    return sanitizeBackOrigin(from) ?? 'absences';
  }
  if (narrow && more.contains(route)) return 'more';
  if (route == home) return null;
  return home;
}

/// The phone screen's own sub-page Back closes first ("" = none).
/// Port of `_subpage_open()` in strakalari/flet_ui/app.py.
String subpageOpen({
  required String route,
  required bool narrow,
  required AppState state,
}) {
  if (!narrow) return '';
  if (route == 'settings' && state.settingsOpen) return 'settings';
  if (route == 'marks' && state.marksSelected != null) return 'marks';
  if (route == 'komens' && state.komensCloseDetail != null) return 'komens';
  if (route == 'lunches' && state.lunchToolsOpen) return 'lunches';
  return '';
}

/// Closes the currently open phone subpage (settings section, marks subject,
/// or lunch tools). Port of `_close_subpage()` in strakalari/flet_ui/app.py.
void closeSubpage({
  required String route,
  required bool narrow,
  required AppState state,
}) {
  final which = subpageOpen(route: route, narrow: narrow, state: state);
  if (which == 'settings') {
    state.closeSettingsSection();
  } else if (which == 'marks') {
    final sub = state.marksSelected;
    if (sub != null) {
      state.selectMarksSubject(sub);
    }
  } else if (which == 'lunches') {
    state.setLunchTools(false);
  } else if (which == 'komens') {
    state.komensCloseDetail?.call();
  }
}

/// The phone's Back button on one shell page: closes the page's open
/// sub-page first, else goes to [backTarget]; on Today (or the wizard, or a
/// wide window) Back leaves the app. Port of `enable_back_navigation`'s
/// `_on_confirm_pop` in strakalari/flet_ui/app.py.
///
/// Each page wraps itself in this (router.dart), so the [PopScope] belongs to
/// the route of go_router's inner navigator. That navigator tells Android
/// whether the app handles Back; a scope above it, in the shell, was
/// overruled and Android closed the app.
class ShellBackScope extends ConsumerWidget {
  final String route;
  final String? from;
  final Widget child;
  const ShellBackScope({
    super.key,
    required this.route,
    this.from,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(appStateProvider);
    final size = MediaQuery.sizeOf(context);
    final narrow = isNarrowSize(size.width, size.height);
    if (!narrow) return child;
    final subpage = subpageOpen(route: route, narrow: narrow, state: appState);
    final target = backTarget(
      route: route,
      narrow: narrow,
      wizardShown: appState.wizardShown,
      from: from,
      more: moreRoutesFor(appState.barTabs),
      home: homeRouteFor(appState.barTabs),
    );
    return PopScope(
      canPop: subpage.isEmpty && target == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _stepBackOnPhone(
          context,
          route: route,
          narrow: narrow,
          state: appState,
          target: target,
          from: from,
        );
      },
      child: child,
    );
  }
}

void _stepBackOnPhone(
  BuildContext context, {
  required String route,
  required bool narrow,
  required AppState state,
  String? target,
  String? from,
}) {
  if (subpageOpen(route: route, narrow: narrow, state: state).isNotEmpty) {
    closeSubpage(route: route, narrow: narrow, state: state);
    return;
  }
  final dest =
      target ??
      backTarget(
        route: route,
        narrow: narrow,
        wizardShown: state.wizardShown,
        from: from,
        more: moreRoutesFor(state.barTabs),
        home: homeRouteFor(state.barTabs),
      );
  if (dest != null) {
    context.go(routeLocation(dest));
  }
}

const Map<String, IconData> _railIcons = {
  'today': Icons.home_outlined,
  'timetable': Icons.calendar_month_outlined,
  'komens': Icons.mail_outline,
  'events': Icons.event_note_outlined,
  'absences': Icons.event_busy_outlined,
  'marks': Icons.grade_outlined,
  'lunches': Icons.restaurant_outlined,
  'activity': Icons.history_outlined,
  'settings': Icons.settings_outlined,
  'more': Icons.menu,
};

const Map<String, IconData> _railSelectedIcons = {
  'today': Icons.home_rounded,
  'timetable': Icons.calendar_month_rounded,
  'komens': Icons.mail_rounded,
  'events': Icons.event_note_rounded,
  'absences': Icons.event_busy_rounded,
  'marks': Icons.grade_rounded,
  'lunches': Icons.restaurant_rounded,
  'activity': Icons.history_rounded,
  'settings': Icons.settings_rounded,
  'more': Icons.menu_open_rounded,
};

String _titleFor(String route) {
  switch (route) {
    case 'today':
      return Strings.get('nav_today');
    case 'timetable':
      return Strings.get('nav_timetable');
    case 'komens':
      return Strings.get('nav_komens');
    case 'events':
      return Strings.get('nav_events');
    case 'absences':
      return Strings.get('nav_absences');
    case 'marks':
      return Strings.get('nav_marks');
    case 'lunches':
      return Strings.get('nav_lunches');
    case 'activity':
      return Strings.get('nav_activity');
    case 'settings':
      return Strings.get('nav_settings');
    case 'more':
      return Strings.get('nav_more');
    default:
      return Strings.get('app_title');
  }
}

/// The persistent scaffold every route renders inside.
class AppScaffold extends ConsumerWidget {
  final String location;
  final Widget child;
  const AppScaffold({super.key, required this.location, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(appStateProvider);
    final controller = ref.read(appStateProvider.notifier);

    // The settings screen owns the language; everything else follows.
    final lang = '${appState.get('language', 'cs')}';
    Strings.lang = (lang == 'en') ? 'en' : 'cs';
    final tok = appState.tok;

    var route = routeForLocation(location);
    final size = MediaQuery.sizeOf(context);
    final layout = layoutForSize(size.width, size.height);
    final narrow = layout != ShellLayout.wide;
    appState.narrow = narrow;
    appState.navSide = layout == ShellLayout.side;

    // First-run wizard owns the screen until finished or dismissed
    // (gates automation, like `setup_pending` in app.py). Clear any queued
    // launch/navigation route so a notification tap never fires over or right
    // after the wizard closes (O8).
    if (appState.setupPending) {
      appState.pendingRoute = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go('/wizard');
      });
      return Scaffold(
        backgroundColor: tok.bg,
        body: const SizedBox.shrink(),
      );
    }

    final pending = appState.pendingRoute;
    if (pending != null) {
      appState.pendingRoute = null;
      final pendingPath = pending.split('?').first.split('#').first;
      if (shellRoutes.contains(pendingPath) ||
          pendingPath == 'more' ||
          pendingPath == 'wizard' ||
          pendingPath == 'absences/plan' ||
          pendingPath == 'absences/limits') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) context.go(routeLocation(pending));
        });
      }
    }

    popPendingMessages(context, appState, tok, controller);

    if (route == 'more' && !narrow) {
      route = 'today';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go('/today');
      });
    }

    // Tutorials: suspend a tour of another screen, offer the intro (and the
    // accounts switcher tour once multiple accounts exist, §10.4).
    appState.tutorialBegin(route);
    if (appState.isMultiAccount) {
      appState.tutorialOffer('accounts');
    }

    final lunchCount = appState.pendingLunchCount;
    final lunchLabel = Strings.get('nav_lunches') +
        (lunchCount > 0 ? ' ($lunchCount)' : '');

    final topBar = _buildTopBar(
      context: context,
      ref: ref,
      appState: appState,
      tok: tok,
      narrow: narrow,
      route: route,
    );

    final paddedContent = Padding(
      padding: narrow
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 4)
          : EdgeInsets.all(tok.pad + 8),
      child: ViewErrorBoundary(
        route: route,
        child: child,
      ),
    );

    final contentArea = Stack(
      fit: StackFit.expand,
      children: [
        paddedContent,
        TutorialLayerHost(state: appState, tok: tok, narrow: narrow),
      ],
    );

    final right = Column(
      children: [
        topBar,
        Expanded(child: contentArea),
      ],
    );

    // Phone Back is handled per page by [ShellBackScope] (router.dart), under
    // go_router's inner navigator: a PopScope here, above that navigator, was
    // overruled by it, so Android closed the app on every screen.
    final navRoute = route.startsWith('absences/') ? 'absences' : route;
    Widget wrapShortcuts(Widget scaffold) {
      if (narrow) return scaffold;
      return CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyR, control: true): () {
            if (!appState.refreshRunning) {
              if (ref.read(activityControllerProvider).startRefresh('all')) {
                appSnack(context, Strings.get('refresh_started'));
              }
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyR, meta: true): () {
            if (!appState.refreshRunning) {
              if (ref.read(activityControllerProvider).startRefresh('all')) {
                appSnack(context, Strings.get('refresh_started'));
              }
            }
          },
          const SingleActivator(LogicalKeyboardKey.comma, control: true): () {
            context.go(routeLocation('settings'));
          },
          const SingleActivator(LogicalKeyboardKey.comma, meta: true): () {
            context.go(routeLocation('settings'));
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (route == 'marks' && appState.marksSelected != null) {
              appState.selectMarksSubject(appState.marksSelected!);
            } else if (route == 'lunches' && appState.lunchesSidebarOpen) {
              appState.setLunchesSidebar(false);
            }
          },
        },
        // Shortcuts only see key events from a focused descendant: take
        // focus when nothing else has it, or they stop working.
        child: Focus(
          autofocus: true,
          skipTraversal: true,
          child: scaffold,
        ),
      );
    }
    switch (layout) {
      case ShellLayout.bar:
        final tabs = narrowTabsFor(appState.barTabs);
        var index = tabs.indexOf(navRoute);
        if (index < 0) {
          index = tabs.indexOf('more');
          if (moreRoutesFor(appState.barTabs).contains(navRoute)) {
            // Bar keeps More selected while a More screen is open.
          } else {
            index = 0;
          }
        }
        return Scaffold(
          backgroundColor: tok.bg,
          body: SafeArea(
            bottom: false,
            child: right,
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (i) =>
                context.go(routeLocation(tabs[i])),
            destinations: [
              for (final tab in tabs)
                NavigationDestination(
                  icon: tab == 'lunches' && lunchCount > 0
                      ? Badge(
                          label: Text('$lunchCount'),
                          child: Icon(_railIcons[tab]!),
                        )
                      : Icon(_railIcons[tab]!),
                  selectedIcon: tab == 'lunches' && lunchCount > 0
                      ? Badge(
                          label: Text('$lunchCount'),
                          child: Icon(_railSelectedIcons[tab]!),
                        )
                      : Icon(_railSelectedIcons[tab]!),
                  label: tab == 'lunches'
                      ? Strings.get('nav_lunches')
                      : _titleFor(tab),
                ),
            ],
          ),
        );
      case ShellLayout.side:
        final tabs = narrowTabsFor(appState.barTabs);
        var sideIndex = tabs.indexOf(navRoute);
        if (sideIndex < 0) sideIndex = tabs.indexOf('more');
        return Scaffold(
          backgroundColor: tok.bg,
          body: Row(
            children: [
              Container(
                color: tok.surface,
                child: SafeArea(
                  right: false,
                  bottom: false,
                  child: NavigationRail(
                    backgroundColor: tok.surface,
                    selectedIndex: sideIndex,
                    labelType: NavigationRailLabelType.all,
                    groupAlignment: 0.0,
                    onDestinationSelected: (i) =>
                        context.go(routeLocation(tabs[i])),
                    destinations: [
                      for (final tab in tabs)
                        NavigationRailDestination(
                          icon: tab == 'lunches' && lunchCount > 0
                              ? Badge(
                                  label: Text('$lunchCount'),
                                  child: Icon(_railIcons[tab]!),
                                )
                              : Icon(_railIcons[tab]!),
                          selectedIcon: tab == 'lunches' && lunchCount > 0
                              ? Badge(
                                  label: Text('$lunchCount'),
                                  child: Icon(_railSelectedIcons[tab]!),
                                )
                              : Icon(_railSelectedIcons[tab]!),
                          label: Text(tab == 'lunches'
                              ? Strings.get('nav_lunches')
                              : _titleFor(tab)),
                        ),
                    ],
                  ),
                ),
              ),
              VerticalDivider(width: 1, thickness: 1, color: tok.border),
              Expanded(
                child: SafeArea(
                  left: false,
                  bottom: false,
                  child: right,
                ),
              ),
            ],
          ),
        );
      case ShellLayout.wide:
        var railIndex = shellRoutes.indexOf(navRoute);
        if (railIndex < 0) railIndex = 0;
        return wrapShortcuts(Scaffold(
          backgroundColor: tok.bg,
          body: Row(
            children: [
              NavigationRail(
                backgroundColor: tok.surface,
                minWidth: 90,
                selectedIndex: railIndex,
                labelType: NavigationRailLabelType.all,
                onDestinationSelected: (i) =>
                    context.go(routeLocation(shellRoutes[i])),
                destinations: [
                  for (final name in shellRoutes)
                    NavigationRailDestination(
                      icon: Icon(_railIcons[name]!),
                      selectedIcon: Icon(_railSelectedIcons[name]!),
                      label: Text(
                          name == 'lunches' ? lunchLabel : _titleFor(name)),
                    ),
                ],
              ),
              VerticalDivider(width: 1, thickness: 1, color: tok.border),
              Expanded(child: right),
            ],
          ),
        ));
    }
  }

  static String _statusText(AppState state) {
    if (state.refreshRunning) {
      return state.currentStep.isNotEmpty
          ? state.currentStep
          : Strings.get('refreshing');
    }
    final sending = state.sendingLabel;
    if (sending.isNotEmpty) {
      return state.currentStep.isNotEmpty ? state.currentStep : sending;
    }
    if (state.status == 'error' && state.runs.isNotEmpty) {
      return "${Strings.get('status_error')}: ${state.runs.last['detail'] ?? ''}";
    }
    if (state.runs.isNotEmpty && state.runs.last['ok'] == true) {
      return "${Strings.get('status_ok')} · ${Strings.get('last_run')}: ${state.lastRunLabel}";
    }
    return Strings.get('status_idle');
  }

  static Widget _buildTopBar({
    required BuildContext context,
    required WidgetRef ref,
    required AppState appState,
    required Tokens tok,
    required bool narrow,
    required String route,
  }) {
    final statusKind = appState.statusKind();
    final Color dotColor = switch (statusKind) {
      'working' => tok.yellow,
      'ok' => tok.green,
      'error' => tok.red,
      _ => tok.faint,
    };

    final statusText = _statusText(appState);
    final tooltipText =
        '$statusText\n${appState.tooltipUpdatedLabel}   ·   ${Strings.get('next_run')}: ${appState.nextRunLabel}';

    void refreshClicked() {
      if (appState.refreshRunning) {
        appState.cancelRefresh();
        return;
      }
      if (!ref.read(activityControllerProvider).startRefresh('all')) {
        appSnack(context, Strings.get('already_running'));
        return;
      }
      appSnack(context, Strings.get('refresh_started'));
    }

    final statusPill = TutorialAnchor(
      anchorKey: 'status',
      child: Semantics(
        button: true,
        label: statusText,
        child: Tooltip(
          message: tooltipText,
          child: Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              key: const ValueKey('topbar_status_pill'),
              onTap: () => context.go(routeLocation('activity')),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: tok.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: tok.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      key: const ValueKey('topbar_status_dot'),
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        statusText,
                        style: TextStyle(
                          color: tok.muted,
                          fontSize: tok.fsSmall,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Widget? updateControl;
    final banner = appState.updateBanner;
    if (banner != null) {
      final latest = '${banner['version'] ?? '?'}';
      final updateText = Strings.format('update_available', {'v': latest});
      if (narrow) {
        updateControl = IconButton(
          key: const ValueKey('topbar_update_btn'),
          icon: Icon(Icons.new_releases_outlined, color: tok.accent),
          tooltip: updateText,
          onPressed: () => context.go(routeLocation('activity')),
        );
      } else {
        updateControl = TextButton.icon(
          key: const ValueKey('topbar_update_btn'),
          icon: Icon(Icons.new_releases_outlined, color: tok.accent),
          label: Text(updateText, style: TextStyle(color: tok.accent)),
          onPressed: () => context.go(routeLocation('activity')),
        );
      }
    }

    Widget actionControl;
    if (appState.refreshRunning) {
      if (narrow) {
        actionControl = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: tok.accent,
              ),
            ),
            IconButton(
              key: const ValueKey('cancel_refresh'),
              icon: const Icon(Icons.close),
              tooltip: Strings.get('cancel_refresh'),
              onPressed: refreshClicked,
            ),
          ],
        );
      } else {
        actionControl = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: tok.accent,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              Strings.get('refreshing'),
              style: TextStyle(color: tok.muted, fontSize: tok.fsSmall),
            ),
            IconButton(
              key: const ValueKey('cancel_refresh'),
              icon: const Icon(Icons.close, size: 18),
              tooltip: Strings.get('cancel_refresh'),
              onPressed: refreshClicked,
            ),
          ],
        );
      }
    } else if (appState.sendingLabel.isNotEmpty) {
      if (narrow) {
        actionControl = SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: tok.accent,
          ),
        );
      } else {
        actionControl = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: tok.accent,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              appState.sendingLabel,
              style: TextStyle(color: tok.muted, fontSize: tok.fsSmall),
            ),
          ],
        );
      }
    } else {
      if (narrow) {
        actionControl = TutorialAnchor(
          anchorKey: 'refresh',
          child: IconButton(
            key: const ValueKey('refresh'),
            icon: Icon(Icons.refresh, color: tok.accent),
            tooltip: Strings.get('refresh_data'),
            onPressed: refreshClicked,
          ),
        );
      } else {
        actionControl = TutorialAnchor(
          anchorKey: 'refresh',
          child: FilledButton.icon(
            key: const ValueKey('refresh'),
            icon: const Icon(Icons.refresh),
            label: Text(Strings.get('refresh_data')),
            onPressed: refreshClicked,
          ),
        );
      }
    }

    // An open Settings section has its own back arrow: don't show a second.
    final backBtn = (narrow &&
            moreRoutesFor(appState.barTabs).contains(route) &&
            subpageOpen(route: route, narrow: narrow, state: appState).isEmpty)
        ? IconButton(
            key: const ValueKey('topbar_back_btn'),
            icon: Icon(Icons.arrow_back, color: tok.muted),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: () => _stepBackOnPhone(
              context,
              route: route,
              narrow: narrow,
              state: appState,
            ),
          )
        : null;

    final accountPill = appState.isMultiAccount
        ? AccountSwitcherPill(
            appState: appState,
            tok: tok,
            narrow: narrow,
            onManageAccounts: () => context.go(routeLocation('settings')),
          )
        : null;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: narrow ? 8 : 16,
        vertical: narrow ? 4 : 8,
      ),
      decoration: BoxDecoration(
        color: tok.bg,
        border: Border(
          bottom: BorderSide(color: tok.border.withValues(alpha: 0.65)),
        ),
      ),
      child: Row(
        children: [
          ?backBtn,
          if (accountPill != null) ...[
            accountPill,
            const SizedBox(width: 8),
          ],
          Expanded(child: statusPill),
          if (updateControl != null) ...[
            const SizedBox(width: 8),
            updateControl,
          ],
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: Strings.get('refresh_data'),
            child: actionControl,
          ),
        ],
      ),
    );
  }
}

/// Shows the queued snack and the queued error dialog, once each (port of
/// `_maybe_show_error` and the snack drain of `Shell.render`). Shared by the
/// shell and the wizard route, which both call it on every build.
void popPendingMessages(BuildContext context, AppState appState, Tokens tok,
    AppStateController controller) {
  if (appState.lastSnackMessage.isNotEmpty) {
    final msg = appState.lastSnackMessage;
    appState.lastSnackMessage = '';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg)));
    });
  }
  if (appState.errorDialogPending) {
    final err = appState.lastError;
    appState.acknowledgeError();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final summary = err == null ? '' : '${err['summary'] ?? ''}';
      final userMessage = err == null ? '' : '${err['user_message'] ?? ''}';
      showErrorDialog(
        context,
        tok: tok,
        title: Strings.get('error_title'),
        summary: summary,
        reportText: appState.errorReportText(),
        userMessage: userMessage,
        onClose: () => controller.emit(),
      );
    });
  }
}
