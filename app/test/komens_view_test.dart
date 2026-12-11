// Komens screen: the lists, opening a post or message, confirming, the
// phone's Back and failures. All names and texts are made up.
import 'dart:io';

import 'package:app/controllers/app_state.dart';
import 'package:app/features/common/app_tokens.dart';
import 'package:app/features/komens/komens_controller.dart';
import 'package:app/features/komens/komens_live.dart';
import 'package:app/features/komens/komens_view.dart';
import 'package:app/l10n/strings.dart';
import 'package:app/shell/scaffold.dart' show closeSubpage, subpageOpen;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:strakalari_core/strakalari_core.dart' as core;

core.NoticeboardPost post(String id, {bool read = true, String text = 'Ahoj'}) =>
    core.NoticeboardPost(
      id: id,
      title: 'Turnaj $id',
      sender: 'ředitelství',
      date: '4. 12. 2026',
      text: text,
      attachments: const [],
      read: read,
    );

core.KomensMessage message(String id,
        {bool read = true, bool confirm = false}) =>
    core.KomensMessage(
      id: id,
      kind: 'OBECNA',
      sender: 'Mgr. Eva Testová',
      title: 'Exkurze $id',
      preview: 'V pátek jedeme',
      sent: DateTime(2026, 12, 8, 9, 59),
      read: read,
      needsConfirmation: confirm,
      hasAttachments: false,
    );

class FakeSource implements KomensSource {
  List<core.NoticeboardPost> posts = [post('2', read: false), post('1')];
  List<core.KomensMessage> messages = [message('7', read: false, confirm: true)];
  bool messagesHasMore = false;
  bool busy = false;
  bool fail = false;
  final List<String> calls = [];

  T? _reply<T>(String call, T value) {
    calls.add(call);
    if (fail) throw StateError('boom');
    return busy ? null : value;
  }

  @override
  Future<core.NoticeboardFolder?> board() async =>
      _reply('board', core.NoticeboardFolder(posts));

  @override
  Future<core.NoticeboardPost?> openPost(String id) async => _reply(
      'openPost:$id',
      post(id, text: 'Přihláška: https://forms.example.test/x'));

  @override
  Future<core.KomensFolder?> inbox(core.KomensPeriod period, int limit) async =>
      _reply('inbox:${period.query}:$limit',
          core.KomensFolder(messages, hasMore: messagesHasMore));

  @override
  Future<core.KomensDetail?> openMessage(String id) async =>
      _reply('openMessage:$id', core.KomensDetail(
        id: id,
        kind: 'OBECNA',
        title: 'Exkurze $id',
        sender: 'Mgr. Eva Testová',
        time: '8.12.2026 9:59',
        text: 'V pátek jedeme.',
        attachments: const [],
        read: false,
        canConfirm: true,
        confirmed: false,
      ));

  @override
  Future<bool?> confirm(String id) async => _reply('confirm:$id', true);

  @override
  Future<bool?> openAttachment(core.KomensAttachment file) async =>
      _reply('attachment:${file.id}', true);
}

Future<void> pumpView(WidgetTester tester, KomensController c,
    {List<String>? opened}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: KomensView(
        controller: c,
        tokens: AppTokens.dark(),
        narrow: true,
        onOpenUrl: (url) => opened?.add(url),
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  setUp(() => Strings.lang = 'cs');

  group('controller', () {
    test('loadsTheBoardFirstAndTheInboxOnItsTab', () async {
      final source = FakeSource();
      final c = KomensController(source);
      await c.ensureLoaded();
      expect(c.posts!.map((p) => p.id), ['2', '1']);
      expect(source.calls, ['board']);
      await c.selectTab(KomensTab.inbox);
      expect(c.messages!.single.id, '7');
      expect(source.calls, ['board', 'inbox:rok:50']);
      // Back on the board nothing reloads.
      await c.selectTab(KomensTab.board);
      expect(source.calls, hasLength(2));
    });

    test('cachedListsShowUntilTheyLoad', () async {
      final source = FakeSource();
      final c = KomensController(source,
          cachedPosts: [post('9')], cachedMessages: [message('8')]);
      expect(c.posts!.single.id, '9');
      await c.ensureLoaded();
      expect(c.posts!.map((p) => p.id), ['2', '1']);
      await c.selectTab(KomensTab.inbox);
      expect(c.messages!.single.id, '7');
      expect(source.calls, ['board', 'inbox:rok:50']);
    });

    test('aNotificationOpensItsMessageOrPost', () async {
      final source = FakeSource();
      final c = KomensController(source, cachedMessages: [message('7')]);
      await c.openLaunched({'message': '7'});
      expect(c.tab, KomensTab.inbox);
      expect(c.message?.id, '7');
      await c.openLaunched({'post': '3'});
      expect(c.tab, KomensTab.board);
      expect(c.post?.text, contains('Přihláška'));
      expect(source.calls, ['openMessage:7', 'openPost:3']);
    });

    test('openingAMessageMarksItsRowReadAndConfirmingClearsIt', () async {
      final source = FakeSource();
      final c = KomensController(source);
      await c.selectTab(KomensTab.inbox);
      await c.openInboxMessage(c.messages!.single);
      expect(c.detailOpen, isTrue);
      expect(c.message!.needsConfirmation, isTrue);
      expect(c.messages!.single.read, isTrue);
      expect(c.messages!.single.needsConfirmation, isTrue);
      await c.confirmOpen();
      expect(source.calls.last, 'confirm:7');
      expect(c.message!.confirmed, isTrue);
      expect(c.messages!.single.needsConfirmation, isFalse);
      expect(c.takeNotice(), Strings.get('komens_confirmed'));
      c.closeDetail();
      expect(c.detailOpen, isFalse);
    });

    test('openingAPostShowsItAtOnceThenWithLinks', () async {
      final source = FakeSource();
      final c = KomensController(source);
      await c.ensureLoaded();
      final opening = c.openBoardPost(c.posts!.first);
      expect(c.post!.text, 'Ahoj');
      await opening;
      expect(c.post!.text, contains('https://forms.example.test/x'));
      expect(c.posts!.first.read, isTrue);
    });

    test('busyAndFailedLoadsSayWhy', () async {
      final source = FakeSource()..busy = true;
      final c = KomensController(source);
      await c.ensureLoaded();
      expect(c.posts, isNull);
      expect(c.postsError, Strings.get('session_busy'));
      source
        ..busy = false
        ..fail = true;
      await c.reload();
      expect(c.postsError, Strings.get('komens_load_failed'));
      source.fail = false;
      await c.reload();
      expect(c.postsError, isEmpty);
      expect(c.posts, hasLength(2));
    });

    test('olderPeriodAndLoadMore', () async {
      final source = FakeSource();
      final c = KomensController(source);
      await c.selectTab(KomensTab.inbox);
      await c.setPeriod(core.KomensPeriod.older);
      expect(source.calls.last, 'inbox:starsi:50');
      c.messagesHasMore = true;
      await c.loadMore();
      expect(source.calls.last, 'inbox:starsi:100');
    });
  });

  testWidgets('phone: a post opens in place of the list and its link opens',
      (tester) async {
    final source = FakeSource();
    final c = KomensController(source);
    final opened = <String>[];
    await c.ensureLoaded();
    await pumpView(tester, c, opened: opened);
    expect(find.text('Turnaj 2'), findsOneWidget);
    expect(find.text('Turnaj 1'), findsOneWidget);

    await tester.tap(find.byKey(const Key('komens:post:2')));
    await tester.pumpAndSettle();
    expect(find.text('Turnaj 1'), findsNothing);
    expect(find.textContaining('Přihláška'), findsOneWidget);

    // Tap the link's end, where only the address is.
    final text = find.byType(SelectableText);
    await tester.tapAt(tester.getBottomLeft(text) + const Offset(200, -8));
    await tester.pump();
    expect(opened, ['https://forms.example.test/x']);

    await tester.tap(find.byKey(const Key('komens:close')));
    await tester.pumpAndSettle();
    expect(find.text('Turnaj 1'), findsOneWidget);
  });

  testWidgets('phone: a message asking for confirmation can be confirmed',
      (tester) async {
    final source = FakeSource();
    final c = KomensController(source);
    await c.selectTab(KomensTab.inbox);
    await pumpView(tester, c);
    expect(find.text(Strings.get('komens_to_confirm')), findsOneWidget);

    await tester.tap(find.byKey(const Key('komens:message:7')));
    await tester.pumpAndSettle();
    expect(find.text('V pátek jedeme.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('komens:confirm')));
    await tester.pumpAndSettle();
    expect(source.calls.last, 'confirm:7');
    expect(find.byKey(const Key('komens:confirm')), findsNothing);
    expect(find.text(Strings.get('komens_confirmed')), findsOneWidget);
  });

  testWidgets('a failed list offers a retry', (tester) async {
    final source = FakeSource()..fail = true;
    final c = KomensController(source);
    await c.ensureLoaded();
    await pumpView(tester, c);
    expect(find.text(Strings.get('komens_load_failed')), findsOneWidget);
    source.fail = false;
    await tester.tap(find.text(Strings.get('komens_retry')));
    await tester.pumpAndSettle();
    expect(find.text('Turnaj 2'), findsOneWidget);
  });

  test('phone Back closes an open post first', () {
    final state = AppState();
    expect(subpageOpen(route: 'komens', narrow: true, state: state), '');
    var closed = 0;
    state.komensCloseDetail = () => closed++;
    expect(subpageOpen(route: 'komens', narrow: true, state: state), 'komens');
    expect(subpageOpen(route: 'komens', narrow: false, state: state), '');
    closeSubpage(route: 'komens', narrow: true, state: state);
    expect(closed, 1);
  });

  test('sanitizeAttachmentName blocks Windows traversal and reserved names', () {
    final winTraversal = sanitizeAttachmentName(r'..\..\Startup\evil.bat');
    expect(winTraversal, isNot(contains(r'\')));
    expect(winTraversal, isNot(contains('/')));
    expect(winTraversal, isNot(contains('..')));
    expect(winTraversal, endsWith('evil.bat'));
    expect(sanitizeAttachmentName('foo/bar/baz.pdf'), 'foo_bar_baz.pdf');
    expect(sanitizeAttachmentName('..'), '_');
    expect(sanitizeAttachmentName('...'), '_');
    expect(sanitizeAttachmentName('   '), 'priloha');
    expect(sanitizeAttachmentName('CON'), '_CON');
    expect(sanitizeAttachmentName('nul.txt'), '_nul.txt');
    expect(sanitizeAttachmentName('rozvrh.pdf... '), 'rozvrh.pdf_');
  });

  test('isSafeDesktopAttachment allows documents and blocks executables', () {
    expect(isSafeDesktopAttachment('rozvrh.pdf'), isTrue);
    expect(isSafeDesktopAttachment('foto.PNG'), isTrue);
    expect(isSafeDesktopAttachment('seznam.docx'), isTrue);
    expect(isSafeDesktopAttachment('setup.exe'), isFalse);
    expect(isSafeDesktopAttachment('script.bat'), isFalse);
    expect(isSafeDesktopAttachment('run.ps1'), isFalse);
    expect(isSafeDesktopAttachment('shortcut.lnk'), isFalse);
    expect(isSafeDesktopAttachment('install.sh'), isFalse);
    expect(isSafeDesktopAttachment('noext'), isFalse);
  });

  test('markFromInternet tags a saved attachment as downloaded', () async {
    final dir = Directory.systemTemp.createTempSync('komens_motw_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}${Platform.pathSeparator}rozvrh.doc')
      ..writeAsBytesSync([1, 2, 3]);
    await markFromInternet(file.path);
    expect(File('${file.path}:Zone.Identifier').readAsStringSync(),
        contains('ZoneId=3'));
    expect(file.readAsBytesSync(), [1, 2, 3]);
  }, skip: Platform.isWindows ? false : 'NTFS streams are Windows-only');

  testWidgets('empty noticeboard shows reload error and detail error has retry',
      (tester) async {
    final source = FakeSource()..posts = const [];
    final c = KomensController(source);
    await c.ensureLoaded();
    source.fail = true;
    await c.reload();
    await pumpView(tester, c);
    expect(find.text(Strings.get('komens_load_failed')), findsOneWidget);

    // Detail error shows Retry and recovers when tapped.
    source.fail = false;
    await c.selectTab(KomensTab.inbox);
    source.fail = true;
    await c.openInboxMessage(source.messages.first);
    await pumpView(tester, c);
    expect(find.text(Strings.get('komens_retry')), findsOneWidget);
    source.fail = false;
    await tester.tap(find.text(Strings.get('komens_retry')));
    await tester.pumpAndSettle();
    expect(find.text('V pátek jedeme.'), findsOneWidget);
  });

  test('failed loadMore does not inflate inboxLimit', () async {
    final source = FakeSource()..messagesHasMore = true;
    final c = KomensController(source);
    await c.selectTab(KomensTab.inbox);
    expect(c.inboxLimit, komensPageSize);
    source.fail = true;
    await c.loadMore();
    expect(c.inboxLimit, komensPageSize);
    source.fail = false;
    await c.loadMore();
    expect(c.inboxLimit, komensPageSize * 2);
  });
}
