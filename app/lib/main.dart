// Application entry points: interactive UI and headless Android background worker.
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:strakalari_core/strakalari_core.dart'
    show allAccountSensitiveValues, getUserDataDir, notifierBackend, redactValues;

import 'controllers/app_state.dart';
import 'l10n/strings.dart';
import 'platform/android/background.dart' as android_bg;
import 'platform/desktop/console_log.dart';
import 'platform/desktop/store_package.dart';
import 'platform/notifications.dart';
import 'platform/startup.dart';
import 'shell/router.dart';
import 'shell/theme.dart';
import 'widgets/error_boundary.dart';

/// Headless Android entry point: `WakeReceiver`/`RefreshReceiver` starts a
/// headless FlutterEngine running this instead of the UI.
/// Must stay tear-offable via `vm:entry-point`.
@pragma('vm:entry-point')
Future<void> backgroundMain() => android_bg.androidBackgroundEntry();

final _router = buildRouter();

Future<void> main(List<String> args) async {
  // Store (MSIX) build? Decides the data folder, so it comes first.
  if (Platform.isWindows) registerStorePackageProbe();
  // Windows release builds have no console, so prints and uncaught errors go to console.log.
  if (windowedBuild) {
    final log = openConsoleLog(getUserDataDir());
    if (log != null) return runWithConsoleLog(log, () => _main(args, consoleLog: log));
  }
  return _main(args);
}

Future<void> _main(List<String> args, {ConsoleLog? consoleLog}) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Data dir, key store, single instance, F4 layout move (may exit this process).
  final ctx = await prepareStartup(args);
  if (notifierBackend == null) ensureNotifierBackend(); // tests, iOS
  installErrorWidgetBuilder();
  if (ctx.layoutResult?.isRegistryFailed == true) {
    // Registry unreadable AND rebuild failed: never fall back to root files
    // and never start refreshes/sends/orders (§2.1).
    runApp(_RegistryFailedApp(reason: ctx.layoutResult!.error ?? ''));
    return;
  }
  final container = ProviderContainer(
    overrides: [
      startupLayoutProvider
          .overrideWithValue((layout: ctx.layoutResult, rootDir: ctx.rootDir)),
    ],
  );
  if (consoleLog != null) {
    final rootDir = ctx.rootDir ?? getUserDataDir();
    Set<String> cachedSecrets = const {};
    DateTime? secretsAt;
    consoleLog.scrubber = (line) {
      final base = scrubConsoleLine(line);
      try {
        final now = clock.now();
        if (secretsAt == null ||
            now.difference(secretsAt!) > const Duration(seconds: 30)) {
          cachedSecrets = allAccountSensitiveValues(rootDir: rootDir);
          secretsAt = now;
        }
        return redactValues(base, cachedSecrets);
      } catch (_) {
        return base;
      }
    };
  }
  runApp(UncontrolledProviderScope(container: container, child: const MyApp()));
  // Scheduler, tray, phone background (Python: `main(page)` after render).
  await startPlatformServices(container, ctx);
}

class _RegistryFailedApp extends StatelessWidget {
  final String reason;
  const _RegistryFailedApp({required this.reason});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: Strings.get('app_title'),
      theme: darkTokens.toThemeData(),
      home: Scaffold(
        backgroundColor: darkTokens.bg,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 48, color: darkTokens.red),
                  const SizedBox(height: 16),
                  Text(
                    Strings.get('app_title'),
                    style: TextStyle(
                      color: darkTokens.text,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    reason.isNotEmpty
                        ? reason
                        : 'Account registry could not be loaded or rebuilt.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: darkTokens.muted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Root application widget.
class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (mode, lang) = ref.watch(appStateProvider.select((s) {
      final rawLang = '${s.get('language', 'cs')}';
      return (s.tok.mode, rawLang == 'en' ? 'en' : 'cs');
    }));
    Strings.lang = lang;
    final light = mode == 'light';
    return MaterialApp.router(
      title: Strings.get('app_title'),
      theme: lightTokens.toThemeData(),
      darkTheme: darkTokens.toThemeData(),
      themeMode: light ? ThemeMode.light : ThemeMode.dark,
      // Keep Theme.of(context) locked in the same frame as appState.tok so
      // shell bars and body never split across light and dark during rebuilds.
      themeAnimationStyle: AnimationStyle.noAnimation,
      locale: Locale(lang),
      supportedLocales: const [Locale('cs'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: _router,
    );
  }
}

