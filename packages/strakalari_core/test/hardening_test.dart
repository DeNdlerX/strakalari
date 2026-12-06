import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:strakalari_core/strakalari_core.dart';
import 'package:test/test.dart';

class _CircuitTestApp extends Strakalari {
  final List<Map<String, Object?>> _pending;
  final List<String> _outcomes;
  int sendCalls = 0;

  _CircuitTestApp(String configPath, this._pending, this._outcomes,
      {super.dataDir})
      : super(configFile: configPath);

  @override
  List<Map<String, Object?>> pendingExcuses() => _pending;

  @override
  Future<String> sendExcuse(Map<String, Object?> excuse, String? customText,
      {String source = 'manual'}) async {
    final idx = sendCalls < _outcomes.length ? sendCalls : _outcomes.length - 1;
    sendCalls++;
    return _outcomes[idx];
  }
}

void main() {
  group('auto-excuse circuit breaker', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('circuit_'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('trips after two consecutive unconfirmed submits and pauses automation',
        () async {
      final cfgPath = p.join(dir.path, 'config.json');
      File(cfgPath).writeAsStringSync(jsonEncode({
        'excuse_mode': 'auto',
        'automation_paused': false,
      }));
      final pending = [
        {'type': 'pure days', 'starting_day': '01.10.2026', 'ending_day': '01.10.2026'},
        {'type': 'pure days', 'starting_day': '02.10.2026', 'ending_day': '02.10.2026'},
        {'type': 'pure days', 'starting_day': '03.10.2026', 'ending_day': '03.10.2026'},
      ];
      final app = _CircuitTestApp(cfgPath, pending, ['unconfirmed', 'unconfirmed', 'sent'],
          dataDir: dir.path);
      final sent = await app.excusePending();
      expect(sent, 0);
      expect(app.sendCalls, 2);
      expect(app.lastExcuseCircuitTripped, isTrue);
      final saved = jsonDecode(File(cfgPath).readAsStringSync()) as Map;
      expect(saved['automation_paused'], isTrue);
    });

    test('resets consecutive failure counter after a successful send', () async {
      final cfgPath = p.join(dir.path, 'config.json');
      File(cfgPath).writeAsStringSync(jsonEncode({
        'excuse_mode': 'auto',
        'automation_paused': false,
      }));
      final pending = [
        {'type': 'pure days', 'starting_day': '01.10.2026', 'ending_day': '01.10.2026'},
        {'type': 'pure days', 'starting_day': '02.10.2026', 'ending_day': '02.10.2026'},
        {'type': 'pure days', 'starting_day': '03.10.2026', 'ending_day': '03.10.2026'},
      ];
      final app = _CircuitTestApp(cfgPath, pending, ['unconfirmed', 'sent', 'unconfirmed'],
          dataDir: dir.path);
      final sent = await app.excusePending();
      expect(sent, 1);
      expect(app.sendCalls, 3);
      expect(app.lastExcuseCircuitTripped, isFalse);
      final saved = jsonDecode(File(cfgPath).readAsStringSync()) as Map;
      expect(saved['automation_paused'], isFalse);
    });
  });

  group('Store migration dual-install guard', () {
    late Directory root;
    setUp(() {
      root = Directory.systemTemp.createTempSync('store_mig_');
      clearDataDirCaches();
    });
    tearDown(() {
      dataDirPlatformOverride = null;
      setEnvironmentOverride(null);
      installDirOverride = null;
      setStorePackageProbe(null);
      clearDataDirCaches();
      root.deleteSync(recursive: true);
    });

    test('pauses automation in classic install config after Store migration', () {
      final localAppData = p.join(root.path, 'LocalAppData');
      final legacyDir = p.join(localAppData, 'Programs', 'Strakalari');
      Directory(legacyDir).createSync(recursive: true);
      final legacyCfg = p.join(legacyDir, 'config.json');
      File(legacyCfg).writeAsStringSync(jsonEncode({
        'excuse_mode': 'auto',
        'automation_paused': false,
      }));
      dataDirPlatformOverride = 'win32';
      setEnvironmentOverride({'LOCALAPPDATA': localAppData});
      setStorePackageProbe(() => true);
      carryKeyHook = (_, _) => true;
      addTearDown(() => carryKeyHook = null);

      final storeDir = getUserDataDir();
      final storeCfg = jsonDecode(
          File(p.join(storeDir, 'config.json')).readAsStringSync()) as Map;
      final classicAfter =
          jsonDecode(File(legacyCfg).readAsStringSync()) as Map;

      expect(storeCfg['automation_paused'], isFalse);
      expect(classicAfter['automation_paused'], isTrue);
    });
  });
}
