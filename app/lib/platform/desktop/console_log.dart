// Captures stdout prints and uncaught zone errors of windowed Windows release
// builds into `console.log` inside the data directory (redacting secrets first).
import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

/// `CONSOLE_LOG` (relative to the data dir) and its rotation size.
const String consoleLogFile = 'console.log';
const int consoleLogMaxBytes = 1024 * 1024;

final RegExp _consoleKeyPattern = RegExp(r'AIza[0-9A-Za-z_\-]{20,}');
final RegExp _consoleAuthPattern = RegExp(
  r'(x-goog-api-key|authorization|cookie|set-cookie|password)\s*[:=]\s*'
  r'(?:(?:bearer|basic|token)\s+)?[^\s,;]+',
  caseSensitive: false,
);

/// Default pattern-based secret redaction applied to every `console.log` line.
String scrubConsoleLine(String line) {
  var out = line.replaceAll(_consoleKeyPattern, '***');
  out = out.replaceAllMapped(_consoleAuthPattern, (m) => '${m.group(1)}=***');
  return out;
}

/// A line-buffered append handle on `console.log` (each line is flushed and scrubbed).
class ConsoleLog {
  ConsoleLog._(this._path, this._file);
  final String _path;
  RandomAccessFile? _file;
  bool _writing = false;
  String Function(String)? scrubber;

  void writeln(String line) {
    if (_writing) return;
    _writing = true;
    try {
      final f = _file ??= File(_path).openSync(mode: FileMode.append);
      final clean = scrubber != null ? scrubber!(line) : scrubConsoleLine(line);
      f.writeStringSync('$clean\n');
      f.flushSync();
      // The tray app runs for weeks: rotate while running, not only at start.
      if (f.lengthSync() > consoleLogMaxBytes) _rotate();
    } catch (_) {
      // stdio must never break the app.
    } finally {
      _writing = false;
    }
  }

  void _rotate() {
    final old = _file;
    _file = null;
    try {
      old?.closeSync();
    } catch (_) {}
    try {
      File(_path).renameSync('$_path.old');
    } on FileSystemException {
      // Keep appending to the full file; a later line retries.
    }
    _file = File(_path).openSync(mode: FileMode.append);
  }

  void close() {
    final old = _file;
    _file = null;
    try {
      old?.closeSync();
    } catch (_) {}
  }
}

/// `_console_log()`: rotates a file over 1 MiB to `console.log.old`,
/// opens it for appending and writes the `=== <time> pid <pid> ===`
/// header. Null when it cannot be opened (startup never fails over it).
ConsoleLog? openConsoleLog(String dataDir, {DateTime? now}) {
  try {
    final path = '$dataDir${Platform.pathSeparator}$consoleLogFile';
    try {
      if (File(path).lengthSync() > consoleLogMaxBytes) {
        File(path).renameSync('$path.old');
      }
    } on FileSystemException {
      // Missing, or another process is rotating it.
    }
    final log = ConsoleLog._(path, File(path).openSync(mode: FileMode.append));
    final t = now ?? clock.now();
    String two(int n) => n.toString().padLeft(2, '0');
    log.writeln('\n=== ${t.year}-${two(t.month)}-${two(t.day)} '
        '${two(t.hour)}:${two(t.minute)}:${two(t.second)} pid $pid ===');
    return log;
  } catch (_) {
    return null;
  }
}

/// True where Python's windowed build had no stdio: the Windows release
/// build (the Flutter runner is a GUI app without a console). Debug runs
/// and the other desktops keep their terminal, like Python's source runs.
bool get windowedBuild => Platform.isWindows && kReleaseMode;

/// Runs [body] with its prints and uncaught errors going to [log] (and
/// still to the parent zone's print, harmless without a console).
Future<void> runWithConsoleLog(ConsoleLog log, Future<void> Function() body) {
  final done = Completer<void>();
  runZonedGuarded(
    () async {
      await body();
      if (!done.isCompleted) done.complete();
    },
    (error, stack) {
      log.writeln('Unhandled error: $error\n$stack');
      if (!done.isCompleted) done.complete();
    },
    zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) {
      log.writeln(line);
      parent.print(zone, line);
    }),
  );
  return done.future;
}
