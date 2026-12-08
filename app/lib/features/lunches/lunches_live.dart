// Live wiring of the Lunches screen to the shared AppState.
//
// Port of the glue in strakalari/flet_ui/views/lunches.py (`build`):
// reads menu, orders, webOrders, pendingOrders, cancelledLunches,
// blacklist and AI state from `AppState`, and delegates user actions
// (`orderLunch`, `cancelLunchOrder`, `submitOrders`, `startAiRecommend`,
// `applyFoodFilter`, blacklist edits) back to it.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:strakalari_core/strakalari_core.dart' as core;

import '../../controllers/app_state.dart';
import '../../l10n/strings.dart';
import '../../widgets/overlays.dart' show appSnack;
import '../../widgets/safety_dialog.dart';
import '../common/widget_tip.dart';
import 'lunches_controller.dart';
import 'lunches_view.dart';

/// Builds a snapshot [LunchController] from the shared [AppState].
LunchController lunchControllerFor(AppState s) {
  final cfg = Map<String, dynamic>.of(s.config.data);
  if (s.data['strava_status'] != null) {
    cfg['strava_status'] = s.data['strava_status'];
  }
  final c = LunchController(
    cfg,
    isOrderOpen: s.isLunchOrderOpen,
    readBlacklist: s.blacklistWords,
    onTutorialEvent: s.tutorialEvent,
    onLog: s.logLine,
  );
  c.orderDeadline = s.lunchOrderDeadline;
  c.food = {
    for (final e in s.food().entries) e.key: Map<String, String>.of(e.value),
  };
  c.soups = s.soups();
  c.avoidedAllergens = core.avoidedAllergens(s.config.data);
  c.automationPaused = s.automationPaused();
  c.webOrders = Map<String, String>.of(s.webOrders);
  c.orders = Map<String, String>.of(s.orders);
  c.pendingOrders = Set<String>.of(s.pendingOrders);
  c.cancelledLunches = Set<String>.of(s.cancelledLunches);
  final cal = core.effectiveCalendar(s.config.data, clip: false);
  c.freeDayLabels = {
    for (final d in cal.dates) fmtDay(d): (cal.labels[d] ?? '').trim(),
  };
  c.lunchHidden = Set<String>.of(s.lunchHidden);
  c.lunchReasons = Map<String, String>.of(s.lunchReasons);
  c.lunchPrefs = s.lunchPrefs;
  c.aiRunning = s.aiRunning;
  c.stravaOn = s.stravaEnabled();
  c.stravaConfigured = core.hasValidCredentials(s.config.data).$2;
  c.demoMode = s.demoMode;
  c.showPastLunches = s.showPastLunches;
  c.lunchToolsOpen = s.lunchToolsOpen;
  c.sidebarOpen = s.lunchesSidebarOpen;
  final warn = s.lowBalanceWarning();
  if (warn != null && warn['days'] is List) {
    c.lowBalance = {
      'days': [for (final d in (warn['days'] as List)) '$d'],
    };
  }
  c.blacklistEditError = s.blacklistEditError;
  c.orderLunchHook = s.orderLunch;
  c.cancelLunchOrderHook = s.cancelLunchOrder;
  c.applyFoodFilterHook = s.applyFoodFilter;
  c.addBlacklistWordHook = (w) {
    final ok = s.addBlacklistWord(w);
    c.blacklistEditError = s.blacklistEditError;
    return ok;
  };
  c.removeBlacklistWordHook = (w) {
    final ok = s.removeBlacklistWord(w);
    c.blacklistEditError = s.blacklistEditError;
    return ok;
  };
  c.setAvoidedAllergensHook = s.setAvoidedAllergens;
  c.setShowPastLunchesHook = s.setShowPastLunches;
  c.setLunchToolsHook = s.setLunchTools;
  c.setSidebarHook = s.setLunchesSidebar;
  c.setLunchPrefsHook = (v) => s.lunchPrefs = v;
  c.saveLunchPrefsHook = (v) => s.setLunchPrefs(v);
  c.setAiAutoEnabledHook = (v) => s.save({'gemini_auto_enabled': v});
  c.setAiIntervalHook =
      (days) => s.save({'gemini_interval_days': core.clampGeminiInterval(days)});
  c.setAutoCancelHook = (v) => s.save({'strava_auto_cancel_lunches': v});
  return c;
}

/// The Lunches route: rebuilds whenever the shared state emits.
class LiveLunchesView extends ConsumerWidget {
  final bool narrow;

  const LiveLunchesView({super.key, required this.narrow});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStateProvider);
    s.tutorialOffer('lunches');
    final controller = lunchControllerFor(s);
    controller.setAutoOrderHook = (enabled) async {
      if (!enabled) {
        final ok = s.save({'strava_order_mode': 'confirm'});
        if (!ok && context.mounted) {
          appSnack(context, Strings.get('save_failed'));
        }
        return ok;
      }
      if (!context.mounted) return false;
      final accId = s.activeAccountId;
      final completer = Completer<bool>();
      await confirmAutoMode(
        context,
        'strava_order_mode',
        onConfirm: () => completer.complete(true),
        onCancel: () => completer.complete(false),
      );
      final confirmed = await completer.future;
      if (!confirmed || s.activeAccountId != accId) return false;
      final updates = <String, Object?>{'strava_order_mode': 'auto'};
      if (s.get('strava_auto_unorder_all', false) == true) {
        updates['strava_auto_unorder_all'] = false;
      }
      final ok = s.save(updates);
      if (!ok && context.mounted) {
        appSnack(context, Strings.get('save_failed'));
      }
      return ok;
    };
    controller.setAutoUnorderAllHook = (enabled) async {
      if (!enabled) {
        final ok = s.save({'strava_auto_unorder_all': false});
        if (!ok && context.mounted) {
          appSnack(context, Strings.get('save_failed'));
        }
        return ok;
      }
      if (!context.mounted) return false;
      final accId = s.activeAccountId;
      final completer = Completer<bool>();
      await confirmAutoMode(
        context,
        'strava_auto_unorder_all',
        onConfirm: () => completer.complete(true),
        onCancel: () => completer.complete(false),
      );
      final confirmed = await completer.future;
      if (!confirmed || s.activeAccountId != accId) return false;
      final updates = <String, Object?>{'strava_auto_unorder_all': true};
      if ('${s.get('strava_order_mode', 'confirm')}' == 'auto') {
        updates['strava_order_mode'] = 'confirm';
      }
      final ok = s.save(updates);
      if (!ok && context.mounted) {
        appSnack(context, Strings.get('save_failed'));
      }
      return ok;
    };
    return LunchesView(
      controller: controller,
      narrow: narrow,
      updatedLabel: s.updatedLabelFor('strava'),
      tip: s.widgetTipVisible('lunches')
          ? WidgetTip(
              kind: 'lunches',
              tok: s.appTokens,
              onDismiss: () => s.hideWidgetTip('lunches'),
            )
          : null,
      onOpenSettings: () => s.go('settings'),
      onOpenAiSettings: () {
        s.setSettingsSection('ai');
        s.go('settings');
      },
      onRecommend: () async {
        s.setLunchPrefs(s.lunchPrefs);
        if (!s.startAiRecommend()) {
          s.lastSnackMessage = Strings.get('ai_already_running');
        }
      },
      onSubmit: (_) async {
        // Started: the worker reports sent / failed when it is done.
        if (s.submitOrders()) return null;
        // The reason submitOrders gave (closed days, no login).
        if (s.lastSnackMessage.isNotEmpty) {
          final msg = s.lastSnackMessage;
          s.lastSnackMessage = '';
          return msg;
        }
        if (s.orderRunning || s.refreshRunning) {
          return Strings.get('already_running');
        }
        return Strings.get('no_changes');
      },
    );
  }
}
