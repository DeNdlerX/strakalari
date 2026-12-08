// Bridges [AppState] (Riverpod) to [KomensController] / [KomensView].
import 'dart:io';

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

/// [KomensSource] over this account's Bakaláři session.
class LiveKomensSource implements KomensSource {
  final AppState state;
  LiveKomensSource(this.state);

  @override
  Future<core.NoticeboardFolder?> board() =>
      state.withBakalariClient((c) => c.fetchNoticeboard());

  @override
  Future<core.NoticeboardPost?> openPost(String id) =>
      state.withBakalariClient((c) => c.openNoticeboardPost(id));

  @override
  Future<core.KomensFolder?> inbox(core.KomensPeriod period, int limit) =>
      state.withBakalariClient(
          (c) => c.fetchKomensInbox(period: period, limit: limit));

  @override
  Future<core.KomensDetail?> openMessage(String id) =>
      state.withBakalariClient((c) => c.openKomensMessage(id));

  @override
  Future<bool?> confirm(String id) =>
      state.withBakalariClient((c) => c.confirmKomens(id));

  @override
  Future<bool?> openAttachment(core.KomensAttachment file) async {
    final bytes = await state
        .withBakalariClient((c) => c.downloadKomensAttachment(file));
    if (bytes == null) return null;
    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}${Platform.pathSeparator}komens')
      ..createSync(recursive: true);
    var name = file.name.replaceAll(RegExp(r'[\/:*?"<>|\x00-\x1f]'), '_');
    if (name.trim().isEmpty) name = 'priloha';
    final saved = File('${dir.path}${Platform.pathSeparator}$name')
      ..writeAsBytesSync(bytes, flush: true);
    if (Platform.isAndroid || Platform.isIOS) {
      await SharePlus.instance.share(ShareParams(files: [XFile(saved.path)]));
      return true;
    }
    final (exe, args) = Platform.isWindows
        ? ('explorer', [saved.path])
        : Platform.isMacOS
            ? ('open', [saved.path])
            : ('xdg-open', [saved.path]);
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
    final c = KomensController(LiveKomensSource(s));
    s.komensScreen = c;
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
      return ListView(
        padding: EdgeInsets.zero,
        children: [
          w.HeaderRow(
              heading: Strings.get('nav_komens'), updated: '', tok: tok),
          w.EmptyState(text: Strings.get('need_credentials'), tok: tok),
        ],
      );
    }
    return KomensView(
      controller: _controllerFor(s),
      tokens: tok,
      narrow: widget.narrow,
      onOpenUrl: (url) => openUrl(url),
    );
  }
}
