// Komens screen state: Nástěnka and Přijaté lists, the open post or
// message, confirming it and its attachments. The work with Bakaláři goes
// through [KomensSource], so tests need no server.
import 'package:flutter/foundation.dart';
import 'package:strakalari_core/strakalari_core.dart' as core;

import '../../l10n/strings.dart';

/// What the Komens screen asks Bakaláři. Each call returns null when
/// another refresh or submit holds the session, and throws on failure.
abstract class KomensSource {
  Future<core.NoticeboardFolder?> board();

  /// Marks the post read, as opening it on the web does.
  Future<core.NoticeboardPost?> openPost(String id);
  Future<core.KomensFolder?> inbox(core.KomensPeriod period, int limit);

  /// Marks the message read, as opening it on the web does.
  Future<core.KomensDetail?> openMessage(String id);
  Future<bool?> confirm(String id);

  /// Downloads the attachment and hands it to the system (open/share).
  Future<bool?> openAttachment(core.KomensAttachment file);
}

enum KomensTab { board, inbox }

/// Inbox rows asked for at a time.
const int komensPageSize = 50;

class KomensController extends ChangeNotifier {
  final KomensSource source;

  /// [cachedPosts] and [cachedMessages] (the refresh's copies) show until
  /// the lists load.
  KomensController(this.source,
      {List<core.NoticeboardPost>? cachedPosts,
      List<core.KomensMessage>? cachedMessages})
      : posts = cachedPosts,
        messages = cachedMessages;

  bool _postsLoaded = false;
  bool _messagesLoaded = false;

  KomensTab tab = KomensTab.board;

  List<core.NoticeboardPost>? posts;
  bool postsHasMore = false;
  bool postsLoading = false;
  String postsError = '';

  core.KomensPeriod period = core.KomensPeriod.year;
  int inboxLimit = komensPageSize;
  List<core.KomensMessage>? messages;
  bool messagesHasMore = false;
  bool messagesLoading = false;
  String messagesError = '';

  /// The open post or message (null = the list is shown).
  String? openId;
  KomensTab? openTab;
  core.NoticeboardPost? post;
  core.KomensDetail? message;
  bool openLoading = false;
  String openError = '';
  String? _confirmingId;
  core.KomensMessage? _openListedMessage;
  core.NoticeboardPost? _openListedPost;

  bool get confirming => _confirmingId != null && _confirmingId == message?.id;

  /// The attachment being downloaded.
  String? downloading;

  /// A one-off message for a snack bar ('' = none); [takeNotice] clears it.
  String notice = '';

  bool get detailOpen => openId != null;

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  String takeNotice() {
    final n = notice;
    notice = '';
    return n;
  }

  /// Loads the current tab's list when it has not been loaded yet.
  Future<void> ensureLoaded() async {
    if (tab == KomensTab.board) {
      if (!_postsLoaded && !postsLoading && postsError.isEmpty) {
        await loadBoard();
      }
    } else if (!_messagesLoaded &&
        !messagesLoading &&
        messagesError.isEmpty) {
      await loadInbox();
    }
  }

  /// Opens what a notification named: a message, a post or the inbox.
  Future<void> openLaunched(Map<String, String> launch) async {
    final messageId = launch['message'];
    final postId = launch['post'];
    if (messageId != null) {
      tab = KomensTab.inbox;
      await openInboxMessage(
          messages?.where((m) => m.id == messageId).firstOrNull ??
              core.KomensMessage(
                id: messageId,
                kind: '',
                sender: '',
                title: '',
                preview: '',
                sent: null,
                read: false,
                needsConfirmation: false,
                hasAttachments: false,
              ));
    } else if (postId != null) {
      tab = KomensTab.board;
      await openBoardPost(posts?.where((p) => p.id == postId).firstOrNull ??
          core.NoticeboardPost(
            id: postId,
            title: '',
            sender: '',
            date: '',
            text: '',
            attachments: const [],
            read: false,
          ));
    } else if (launch['tab'] == 'inbox') {
      if (detailOpen) closeDetail();
      await selectTab(KomensTab.inbox);
    }
  }

  Future<void> selectTab(KomensTab next) async {
    if (tab == next) return;
    tab = next;
    _emit();
    await ensureLoaded();
  }

  /// Reloads the current tab's list.
  Future<void> reload() =>
      tab == KomensTab.board ? loadBoard() : loadInbox();

  Future<void> loadBoard() async {
    if (postsLoading) return;
    postsLoading = true;
    postsError = '';
    _emit();
    try {
      final folder = await source.board();
      if (folder == null) {
        postsError = Strings.get('session_busy');
      } else {
        posts = folder.posts;
        postsHasMore = folder.hasMore;
        _postsLoaded = true;
      }
    } catch (e) {
      postsError = Strings.get('komens_load_failed');
      debugPrint('Warning: Komens noticeboard failed: $e');
    } finally {
      postsLoading = false;
      _emit();
    }
  }

  Future<void> loadInbox({int? limit}) async {
    if (messagesLoading) return;
    final requestedLimit = limit ?? inboxLimit;
    messagesLoading = true;
    messagesError = '';
    _emit();
    try {
      final folder = await source.inbox(period, requestedLimit);
      if (folder == null) {
        messagesError = Strings.get('session_busy');
      } else {
        inboxLimit = requestedLimit;
        messages = folder.messages;
        messagesHasMore = folder.hasMore;
        _messagesLoaded = true;
      }
    } catch (e) {
      messagesError = Strings.get('komens_load_failed');
      debugPrint('Warning: Komens inbox failed: $e');
    } finally {
      messagesLoading = false;
      _emit();
    }
  }

  Future<void> setPeriod(core.KomensPeriod next) async {
    if (period == next || messagesLoading) return;
    period = next;
    inboxLimit = komensPageSize;
    messages = null;
    _messagesLoaded = false;
    messagesHasMore = false;
    await loadInbox();
  }

  Future<void> loadMore() async {
    if (!messagesHasMore || messagesLoading) return;
    await loadInbox(limit: inboxLimit + komensPageSize);
  }

  /// Opens a noticeboard post: shown from the list at once, then with its
  /// links once loaded (which marks it read).
  Future<void> openBoardPost(core.NoticeboardPost listed) async {
    openId = listed.id;
    openTab = KomensTab.board;
    _openListedPost = listed;
    _openListedMessage = null;
    post = listed;
    message = null;
    openError = '';
    openLoading = true;
    _emit();
    try {
      final full = await source.openPost(listed.id);
      if (openId != listed.id || openTab != KomensTab.board) return;
      if (full != null) {
        post = full;
        _markPostRead(listed.id);
      }
    } catch (e) {
      // The list's copy stays readable; only its links' addresses are missing.
      debugPrint('Warning: Komens post ${listed.id} failed: $e');
    } finally {
      if (openId == listed.id && openTab == KomensTab.board) {
        openLoading = false;
        _emit();
      }
    }
  }

  /// Opens a received message (which marks it read).
  Future<void> openInboxMessage(core.KomensMessage listed) async {
    openId = listed.id;
    openTab = KomensTab.inbox;
    _openListedMessage = listed;
    _openListedPost = null;
    post = null;
    message = null;
    openError = '';
    openLoading = true;
    _emit();
    try {
      final detail = await source.openMessage(listed.id);
      if (openId != listed.id || openTab != KomensTab.inbox) return;
      if (detail == null) {
        openError = Strings.get('session_busy');
      } else {
        message = detail;
        _markMessageRead(listed.id);
      }
    } catch (e) {
      if (openId == listed.id && openTab == KomensTab.inbox) {
        openError = Strings.get('komens_load_failed');
      }
      debugPrint('Warning: Komens message ${listed.id} failed: $e');
    } finally {
      if (openId == listed.id && openTab == KomensTab.inbox) {
        openLoading = false;
        _emit();
      }
    }
  }

  /// Retries loading the currently open post or message after an error.
  Future<void> retryOpen() async {
    if (openTab == KomensTab.inbox && _openListedMessage != null) {
      await openInboxMessage(_openListedMessage!);
    } else if (openTab == KomensTab.board && _openListedPost != null) {
      await openBoardPost(_openListedPost!);
    }
  }

  void closeDetail() {
    if (openId == null) return;
    openId = null;
    openTab = null;
    _openListedMessage = null;
    _openListedPost = null;
    post = null;
    message = null;
    openError = '';
    openLoading = false;
    _emit();
  }

  Future<void> confirmOpen() async {
    final open = message;
    if (open == null || !open.needsConfirmation || _confirmingId == open.id) {
      return;
    }
    _confirmingId = open.id;
    _emit();
    try {
      final ok = await source.confirm(open.id);
      if (ok == null) {
        notice = Strings.get('session_busy');
      } else if (ok) {
        if (message?.id == open.id) {
          message = core.KomensDetail(
            id: open.id,
            kind: open.kind,
            title: open.title,
            sender: open.sender,
            time: open.time,
            text: open.text,
            attachments: open.attachments,
            read: true,
            canConfirm: open.canConfirm,
            confirmed: true,
          );
        }
        _markMessageConfirmed(open.id);
        notice = Strings.get('komens_confirmed');
      } else {
        notice = Strings.get('komens_confirm_failed');
      }
    } catch (e) {
      notice = Strings.get('komens_confirm_failed');
      debugPrint('Warning: Komens confirm ${open.id} failed: $e');
    } finally {
      if (_confirmingId == open.id) _confirmingId = null;
      _emit();
    }
  }

  Future<void> openAttachment(core.KomensAttachment file) async {
    if (downloading != null) return;
    downloading = file.id;
    _emit();
    try {
      final ok = await source.openAttachment(file);
      if (ok == null) {
        notice = Strings.get('session_busy');
      } else if (!ok) {
        notice = Strings.get('komens_attachment_failed');
      }
    } catch (e) {
      notice = Strings.get('komens_attachment_failed');
      debugPrint('Warning: Komens attachment ${file.name} failed: $e');
    } finally {
      downloading = null;
      _emit();
    }
  }

  void _markPostRead(String id) {
    final list = posts;
    if (list == null) return;
    posts = [
      for (final p in list)
        p.id == id && !p.read
            ? core.NoticeboardPost(
                id: p.id,
                title: p.title,
                sender: p.sender,
                date: p.date,
                text: p.text,
                attachments: p.attachments,
                read: true)
            : p,
    ];
  }

  void _markMessageRead(String id) => _updateMessage(id, read: true);

  void _markMessageConfirmed(String id) =>
      _updateMessage(id, read: true, confirmed: true);

  void _updateMessage(String id, {bool read = false, bool confirmed = false}) {
    final list = messages;
    if (list == null) return;
    messages = [
      for (final m in list)
        m.id == id
            ? core.KomensMessage(
                id: m.id,
                kind: m.kind,
                sender: m.sender,
                title: m.title,
                preview: m.preview,
                sent: m.sent,
                read: m.read || read,
                needsConfirmation: m.needsConfirmation && !confirmed,
                hasAttachments: m.hasAttachments)
            : m,
    ];
  }
}
