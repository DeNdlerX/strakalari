// Komens access: runs one Bakaláři job for the Komens screen.
part of 'app_state.dart';

extension KomensAccess on AppState {
  /// Komens needs the Bakaláři login.
  bool get komensAvailable => _hasCredentials();

  /// Runs [job] with this account's Bakaláři client, never alongside a
  /// refresh or a submit (here or in the tray). Null when one is running.
  Future<T?> withBakalariClient<T extends Object>(
      Future<T> Function(BakalariClient client) job) async {
    final dir = activeAccountDir;
    if (dir != null) await ensureWarmedFn(dir);
    T? result;
    await withSessionLockAsync((held) async {
      if (!held || checkDegradedMigratedElsewhere()) return;
      final app = buildAppForAccount(onLog: coreLog, dataDir: dir);
      try {
        final client = app.bakalariClient;
        if (client == null) throw StateError('Bakaláři is not set up');
        result = await job(client);
      } finally {
        try {
          app.close();
        } catch (exc) {
          // ignore: avoid_print
          print('Warning: session close failed: $exc');
        }
      }
    });
    return result;
  }
}
