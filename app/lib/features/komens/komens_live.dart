// Bridges [AppState] (Riverpod) to [KomensController] / [KomensView].
import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:strakalari_core/strakalari_core.dart' as core;

import '../../controllers/app_state.dart';
import '../../l10n/strings.dart';
import '../../widgets/app_widgets.dart' as w;
import '../common/open_url.dart';
import 'komens_controller.dart';
import 'komens_view.dart';

/// Reserved Windows device names that must never be used as a file basename.
final RegExp _reservedWindowsName = RegExp(
  r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)',
  caseSensitive: false,
);

/// Extensions safe to hand directly to the desktop OS launcher without risk
/// of executing an untrusted attachment. Anything else is revealed in its
/// containing folder instead of launched.
const Set<String> safeDesktopAttachmentExtensions = {
  'pdf',
  'png',
  'jpg',
  'jpeg',
  'gif',
  'webp',
  'bmp',
  'svg',
  'txt',
  'csv',
  'rtf',
  'doc',
  'docx',
  'xls',
  'xlsx',
  'ppt',
  'pptx',
  'odt',
  'ods',
  'odp',
  'mp3',
  'wav',
  'm4a',
  'ogg',
  'mp4',
  'mov',
  'webm',
  'zip',
  '7z',
  'rar',
  'ics',
  'epub',
};

/// Sanitizes an untrusted attachment filename into a single safe basename
/// that cannot traverse directories on Windows, macOS, or Linux.
String sanitizeAttachmentName(String raw) {
  // Replace path separators (both / and \), control chars, and invalid
  // Windows filename characters.
  var name = raw.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_');
  // Prevent any parent-directory dots from surviving inside the filename.
  name = name.replaceAll(RegExp(r'\.{2,}'), '_');
  // Strip leading/trailing dots and whitespace (prevents ".", "..", hidden
  // dotfiles, and Windows trailing-dot/space quirks).
  name = name.replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
  if (name.isEmpty) return 'priloha';
  if (_reservedWindowsName.hasMatch(name)) {
    name = '_$name';
  }
  return name;
}

/// True when [fileName] has an allowlisted non-executable document/media
/// extension safe for direct desktop opening.
bool isSafeDesktopAttachment(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot <= 0 || dot == fileName.length - 1) return false;
  final ext = fileName.substring(dot + 1).toLowerCase();
  return safeDesktopAttachmentExtensions.contains(ext);
}

/// Windows only: tags the file at [path] as downloaded from the internet
/// (the `Zone.Identifier` NTFS stream a browser writes), so Office opens
/// it in Protected View and blocks its macros. Best effort: a volume
/// without streams (FAT, network shares) just keeps the file untagged.
Future<void> markFromInternet(String path) async {
  try {
    await File('$path:Zone.Identifier')
        .writeAsString('[ZoneTransfer]\r\nZoneId=3\r\n', flush: true);
  } catch (_) {
    // Opening still works; only the internet tag is missing.
  }
}

/// Best-effort cleanup of old Komens attachment temp folders (> 24 h).
Future<void> _pruneOldAttachments(Directory root) async {
  try {
    final cutoff = clock.now().subtract(const Duration(hours: 24));
    await for (final entity in root.list(followLinks: false)) {
      try {
        final stat = await entity.stat();
        if (stat.modified.isBefore(cutoff)) {
          await entity.delete(recursive: true);
        }
      } catch (_) {
        // Ignore locked/in-use temp files.
      }
    }
  } catch (_) {
    // Temp cleanup is best-effort only.
  }
}

/// [KomensSource] over this account's Bakaláři session.
class LiveKomensSource implements KomensSource {
  final AppState state;
  Future<void> _queue = Future<void>.value();
  LiveKomensSource(this.state);

  /// Serializes UI requests within Komens so switching tabs or tapping
  /// another message does not self-collide on `withSessionLockAsync`, while
  /// still failing fast when a background refresh or submit holds the lock.
  Future<T?> _serialized<T>(Future<T?> Function() fn) {
    final prev = _queue;
    final done = Completer<void>();
    _queue = done.future;
    return prev.catchError((_) {}).then((_) async {
      try {
        return await fn();
      } finally {
        if (!done.isCompleted) done.complete();
      }
    });
  }

  @override
  Future<core.NoticeboardFolder?> board() =>
      _serialized(() => state.withBakalariClient((c) => c.fetchNoticeboard()));

  @override
  Future<core.NoticeboardPost?> openPost(String id) => _serialized(
      () => state.withBakalariClient((c) => c.openNoticeboardPost(id)));

  @override
  Future<core.KomensFolder?> inbox(core.KomensPeriod period, int limit) =>
      _serialized(() => state.withBakalariClient(
          (c) => c.fetchKomensInbox(period: period, limit: limit)));

  @override
  Future<core.KomensDetail?> openMessage(String id) => _serialized(
      () => state.withBakalariClient((c) => c.openKomensMessage(id)));

  @override
  Future<bool?> confirm(String id) =>
      _serialized(() => state.withBakalariClient((c) => c.confirmKomens(id)));

  @override
  Future<bool?> openAttachment(core.KomensAttachment file) async {
    final bytes = await _serialized(() => state
        .withBakalariClient((c) => c.downloadKomensAttachment(file)));
    if (bytes == null) return null;
    final tmp = await getTemporaryDirectory();
    final rootDir = Directory('${tmp.path}${Platform.pathSeparator}komens');
    await rootDir.create(recursive: true);
    unawaited(_pruneOldAttachments(rootDir));
    final safeId = sanitizeAttachmentName(file.id);
    final uniqueTag = clock.now().microsecondsSinceEpoch.toRadixString(36);
    final dir = Directory(
        '${rootDir.path}${Platform.pathSeparator}${safeId}_$uniqueTag');
    await dir.create(recursive: true);
    final name = sanitizeAttachmentName(file.name);
    final saved = File('${dir.path}${Platform.pathSeparator}$name');
    final resolvedDir = await dir.resolveSymbolicLinks();
    final parentResolved = await saved.parent.resolveSymbolicLinks();
    if (parentResolved != resolvedDir) {
      throw StateError('Refused attachment path outside temp directory');
    }
    await saved.writeAsBytes(bytes, flush: true);
    if (Platform.isWindows) await markFromInternet(saved.path);
    if (Platform.isAndroid || Platform.isIOS) {
      await SharePlus.instance.share(ShareParams(files: [XFile(saved.path)]));
      return true;
    }
    final safeOpen = isSafeDesktopAttachment(name);
    final (exe, args) = Platform.isWindows
        ? safeOpen
            ? ('explorer', [saved.path])
            : ('explorer', ['/select,${saved.path}'])
        : Platform.isMacOS
            ? safeOpen
                ? ('open', [saved.path])
                : ('open', ['-R', saved.path])
            : safeOpen
                ? ('xdg-open', [saved.path])
                : ('xdg-open', [dir.path]);
    // explorer.exe reports 1 even when it opened the file.
    final r = await Process.run(exe, args);
    return Platform.isWindows || r.exitCode == 0;
  }
}

/// Live Riverpod-backed Komens screen.
class LiveKomensView extends ConsumerStatefulWidget {
  final bool narrow;
  const LiveKomensView({super.key, this.narrow = false});

  @override
  ConsumerState<LiveKomensView> createState() => _LiveKomensViewState();
}

class _LiveKomensViewState extends ConsumerState<LiveKomensView> {
  KomensController? _controller;
  AppState? _state;

  KomensController _controllerFor(AppState s) {
    // Kept on the state so leaving the screen does not reload it; an
    // account switch drops it.
    final kept = s.komensScreen;
    if (kept is KomensController) {
      if (!identical(kept, _controller)) _attach(s, kept);
      return kept;
    }
    final c = KomensController(
      LiveKomensSource(s),
      cachedPosts: s.data['noticeboard'] == null
          ? null
          : core.noticeboardFromCache(s.data['noticeboard']),
      cachedMessages: s.data['komens_inbox'] == null
          ? null
          : core.komensMessagesFromCache(s.data['komens_inbox']),
    );
    s.komensScreen = c;
    s.komensDispose = c.dispose;
    _attach(s, c);
    // Not in this build: loading notifies its listeners.
    Future.microtask(c.ensureLoaded);
    return c;
  }

  void _attach(AppState s, KomensController c) {
    _controller?.removeListener(_onChange);
    _controller = c;
    _state = s;
    c.addListener(_onChange);
    _syncBack(inBuild: true);
  }

  void _detach({bool inBuild = false}) {
    if (_controller == null) return;
    _controller?.removeListener(_onChange);
    _controller = null;
    final s = _state;
    _state = null;
    if (s != null && s.komensCloseDetail != null) {
      s.komensCloseDetail = null;
      if (inBuild) {
        WidgetsBinding.instance.addPostFrameCallback((_) => s.onChanged());
      } else {
        s.onChanged();
      }
    }
  }

  /// Tells the shell's Back handling whether a post or message is open.
  void _syncBack({bool inBuild = false}) {
    final c = _controller;
    final s = _state;
    if (c == null || s == null) return;
    final close = c.detailOpen ? c.closeDetail : null;
    if ((s.komensCloseDetail == null) == (close == null)) return;
    s.komensCloseDetail = close;
    if (inBuild) {
      WidgetsBinding.instance.addPostFrameCallback((_) => s.onChanged());
    } else {
      s.onChanged();
    }
  }

  void _onChange() {
    _syncBack();
    final c = _controller;
    if (c == null || !mounted) return;
    final notice = c.takeNotice();
    if (notice.isNotEmpty) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(notice)));
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onChange);
    _state?.komensCloseDetail = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStateProvider);
    final tok = s.appTokens;
    if (!s.komensAvailable) {
      _detach(inBuild: true);
      return ListView(
        padding: EdgeInsets.zero,
        children: [
          w.HeaderRow(
              heading: Strings.get('nav_komens'), updated: '', tok: tok),
          w.EmptyState(text: Strings.get('need_credentials'), tok: tok),
        ],
      );
    }
    final controller = _controllerFor(s);
    final launch = s.komensLaunch;
    if (launch != null) {
      s.komensLaunch = null;
      // Not in this build: opening notifies its listeners.
      Future.microtask(() => controller.openLaunched(launch));
    }
    return KomensView(
      controller: controller,
      tokens: tok,
      narrow: widget.narrow,
      onOpenUrl: (url) => openUrl(url),
    );
  }
}
