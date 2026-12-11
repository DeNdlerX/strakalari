// Komens → Přijaté zprávy: the list rows, a message's detail, marking read,
// confirming and attachments. Markup follows the real web's shapes; all
// names and texts are made up.
import 'dart:convert';

import 'package:test/test.dart';

import 'package:strakalari_core/src/bakalari/client.dart';
import 'package:strakalari_core/src/bakalari/http_session.dart';
import 'package:strakalari_core/src/bakalari/komens.dart';

import 'fake_bakalari.dart';

String inboxPage([String listType = 'prijate']) =>
    '<html><body><form id="formbaka" method="post" action="./komens.aspx">\n'
    '<input type="hidden" name="__VIEWSTATE" value="state-1">\n'
    '<input type="hidden" name="ctl00\$cphmain\$hfListType" id="hfListType" '
    'value="$listType">\n'
    '<span id="cphmain_obdobiLabel">20.8.2026 - 31.8.2027</span>\n'
    '</form></body></html>';

String row(
  String id, {
  String kind = 'OBECNA',
  String sender = 'Mgr. Eva Testová',
  String title = 'Exkurze',
  String preview = 'Dobr&#253; den, v p&#225;tek jedeme&hellip;',
  String sortDate = '0:2026-12-08T09:59:34',
  bool read = true,
  bool toConfirm = false,
  bool confirmed = true,
  bool attachments = false,
}) =>
    '<li data-testid="komens-messages-item">\r\n'
    '<table data-idmsg="$id"\r\n'
    '        data-sortdate="$sortDate"\r\n'
    '        data-msgtype="$kind"\r\n'
    '        data-read="$read"\r\n'
    '        data-confirmed="$confirmed"\r\n'
    '        data-toconfirm="$toConfirm"\r\n'
    '        data-repressed="false"\r\n'
    '         data-canConfirm="False"\r\n'
    '         data-canSuppress="True"\r\n'
    '  class="needsclick link message_list_table_item \r\n\t\t'
    'message_list_table_read_${read ? 'ano' : 'ne'}" onclick="collapseAction()">\r\n'
    '<tr style="height: 25px;">\r\n'
    '<td rowspan="2" class="message_list_flags"><div>\r\n'
    '<div class="checkbox"><input type="checkbox" id="$id"><label for="$id"></label></div>\r\n'
    '<i class="ico20-zpravy-sponka bk-font-20" title="Existuj&#237; p&#345;&#237;lohy" '
    'style="${attachments ? '' : 'visibility:hidden;'}"></i>\r\n'
    '</div></td>\r\n'
    '<td><div class="message_list_header_wrapper">\r\n'
    '<div class="message_list_header">\r\n    \r\n'
    '    <div>$sender</div>\r\n'
    '    <div class="message_list_recipients_count" style="display:none">+ 0</div>\r\n'
    '</div>\r\n'
    '<div class="message_list_header_date"><span class="nowrap">8.12.2026 9:59</span></div>\r\n'
    '</div></td></tr>\r\n'
    '<tr><td class="message_list_preview" colspan="2">\r\n'
    '<div class="message_list_previewtext">\r\n'
    '<div class="message_list_previewtext_title">\r\n'
    '<span class="ratingScale " style="display:none;"></span>\r\n'
    '<div class="message_list_title">$title</div>\r\n'
    '</div>\r\n'
    '<div class="message_list_previewtext_detail">\r\n    $preview\r\n</div>\r\n'
    '</div></td></tr></table>\r\n'
    '</li>\r\n';

String listing(List<String> rows, {bool all = true}) => dxReply(
    '\r\n<ul data-testid="komens-messages-wrapper">\r\n${rows.join()}</ul>\r\n'
    '${rows.isEmpty ? '<div id="emptyData" class="no-data">Žádné zprávy</div>' : ''}'
    '<input type="hidden" name="ctl00\$cphmain\$message_list_content\$hfAllMessagesLoaded" '
    'id="hfAllMessagesLoaded"${all ? ' value="all"' : ''} />\r\n'
    '<input type="hidden" name="ctl00\$cphmain\$message_list_content\$hfLoadedMessagesCount" '
    'id="hfLoadedMessagesCount" value="${rows.length}" />\r\n');

Map<String, Object?> detailData(String id,
        {bool read = true,
        String kind = 'OBECNA',
        bool canConfirm = false,
        bool confirmed = true,
        List<Map<String, Object?>> files = const []}) =>
    {
      'CaptionText': 'Exkurze',
      'Cas': '24.6.2026 10:30',
      'CetlJsem': read,
      'Files': files,
      'Id': id,
      'Jmeno': 'Mgr. Eva Testová',
      'Kind': kind,
      'MessageText': '<p style="margin: 0"><span>Dobr&#253; den,<br><br>'
          'pros&#237;m vypl&#328;te '
          '<a href="https://forms.example.test/x" target="_blank">dotazn&#237;k</a>'
          '.</span></p><ul><li>batoh</li><li>sva&#269;ina</li></ul>'
          '<p>S pozdravem&nbsp;E. T.</p>',
      'MohuOdpovedet': false,
      'MohuPotvrdit': canConfirm,
      'PocetFiles': files.length,
      'Potvrzeno': confirmed,
      'Title': 'Exkurze',
    };

String noticeboardPage({bool boards = true}) =>
    '<html><body><form id="formbaka" method="post" action="./nastenky.aspx">\n'
    '<script id="dxss_1">\n<!--\n'
    "ASPx.createControl(ASPxClientTabControl,'cphmain_NastenkyTab','BoardsTab',"
    "{'uniqueID':'ctl00\$cphmain\$NastenkyTab',"
    "${boards ? "'cpTabs':'[{\"id\":\"_all\",\"kod\":\"@nasttrid@nastred\",\"kodtridy\":null,\"typ\":0,\"nazev\":\"V\u0161e\",\"poradi\":-1},"
        "{\"id\":\"nastred\",\"kod\":\"@nastred\",\"kodtridy\":\"\",\"typ\":1,\"nazev\":\"\\'\u0161koln\u00ed\\'\",\"poradi\":10}]'," : ''}"
    "'emptyHeight':true},{'ActiveTabChanged':BoardsTab_Changed},null,{});\n"
    '//-->\n</script></form></body></html>';

Map<String, Object?> postData(String id,
        {bool read = true, String text = '<div>Ahoj <a>formulář</a></div>'}) =>
    {
      'Id': id,
      'CaptionText': 'Turnaj &amp; bruslení',
      'DateSendText': '4. 12. 2026',
      'SenderFullName': 'ředitelství',
      'SenderType': 'S',
      'MessageText': text,
      'Files': [],
      'pocetfiles': 0,
      'BoardName': '',
      'NoticeBoardKind': 'nassko',
      'CetlJsem': read,
      'IsActive': true,
    };

void main() {
  group('komensRows', () {
    test('readsEveryField', () {
      final rows = komensRows(listingHtml([
        row('42953'),
        row('17155',
            kind: 'HODNOCENI',
            title: 'Pochvala &quot;A&quot;',
            read: false,
            toConfirm: true,
            confirmed: false,
            sortDate: '0:2024-11-29T10:59:03'),
        row('13990', attachments: true),
      ]));
      expect(rows.map((r) => r.id), ['42953', '17155', '13990']);
      final first = rows[0];
      expect(first.kind, 'OBECNA');
      expect(first.sender, 'Mgr. Eva Testová');
      expect(first.title, 'Exkurze');
      expect(first.preview, 'Dobrý den, v pátek jedeme…');
      expect(first.sent, DateTime(2026, 12, 8, 9, 59, 34));
      expect(first.read, isTrue);
      expect(first.needsConfirmation, isFalse);
      expect(first.hasAttachments, isFalse);
      final rating = rows[1];
      expect(rating.kind, 'HODNOCENI');
      expect(rating.title, 'Pochvala "A"');
      expect(rating.read, isFalse);
      expect(rating.needsConfirmation, isTrue);
      expect(rating.sent, DateTime(2024, 11, 29, 10, 59, 3));
      expect(rows[2].hasAttachments, isTrue);
    });

    test('confirmedRequestIsNotPending', () {
      final rows = komensRows(
          listingHtml([row('1', toConfirm: true, confirmed: true)]));
      expect(rows.single.needsConfirmation, isFalse);
    });

    test('garbageGivesNoRows', () {
      expect(komensRows(null), isEmpty);
      expect(komensRows('<div>Chyba</div>'), isEmpty);
    });
  });

  group('komensPlainText', () {
    test('keepsLinesListsAndLinks', () {
      expect(
        komensPlainText(detailData('1')['MessageText']),
        'Dobrý den,\n\nprosím vyplňte dotazník (https://forms.example.test/x).\n'
        '\n• batoh\n• svačina\nS pozdravem E. T.',
      );
    });

    test('bareLinkIsWrittenOnce', () {
      expect(
          komensPlainText(
              '<a href="https://a.example.test/">https://a.example.test/</a>'),
          'https://a.example.test/');
    });

    test('sourceLineBreaksAreNotLineBreaks', () {
      expect(komensPlainText('Dobrý\r\n   den<br/>Ahoj'), 'Dobrý den\nAhoj');
    });
  });

  group('komensDetail', () {
    test('readsTheReply', () {
      final d = komensDetail(detailData('13990',
          canConfirm: true,
          confirmed: false,
          files: [
            {
              'SizeText': '39 KB',
              'name': 'Dotazník.jpg',
              'id': 'abcdef',
              'type': 'image/jpeg',
              'idmsg': '13990',
              'Size': 40185,
            }
          ]))!;
      expect(d.id, '13990');
      expect(d.title, 'Exkurze');
      expect(d.sender, 'Mgr. Eva Testová');
      expect(d.time, '24.6.2026 10:30');
      expect(d.read, isTrue);
      expect(d.needsConfirmation, isTrue);
      expect(d.attachments.single.id, 'abcdef');
      expect(d.attachments.single.name, 'Dotazník.jpg');
      expect(d.attachments.single.sizeText, '39 KB');
      expect(d.attachments.single.size, 40185);
    });

    test('notAMessageIsNull', () {
      expect(komensDetail(null), isNull);
      expect(komensDetail({'Id': ''}), isNull);
    });
  });

  group('cache', () {
    test('roundTrips', () {
      final m = KomensMessage(
        id: '5',
        kind: 'OBECNA',
        sender: 'Mgr. Eva Testová',
        title: 'Exkurze',
        preview: 'Sraz v 8:00',
        sent: DateTime(2026, 12, 9, 10, 30),
        read: false,
        needsConfirmation: true,
        hasAttachments: true,
      );
      final back = komensMessagesFromCache(
          jsonDecode(jsonEncode([m.toCache(), 'broken', {'id': ''}])));
      expect(back.single.toCache(), m.toCache());
      const p = NoticeboardPost(
        id: '9',
        title: 'Ples',
        sender: 'Vedení',
        date: '4. 12. 2026',
        text: 'Vstupenky v kanceláři.',
        attachments: [
          KomensAttachment(id: 'f', name: 'a.pdf', sizeText: '1 KB', size: 900)
        ],
        read: true,
      );
      final post =
          noticeboardFromCache(jsonDecode(jsonEncode([p.toCache()]))).single;
      expect(post.toCache(), p.toCache());
    });
  });

  group('noticeboardAllBoard', () {
    test('readsTheAllTabAndScriptEscapes', () {
      expect(noticeboardAllBoard(noticeboardPage())?['nazev'], 'Vše');
      expect(noticeboardAllBoard(noticeboardPage(boards: false)), isNull);
      expect(noticeboardAllBoard('<html></html>'), isNull);
    });
  });

  group('client', () {
    late FakeBakalari server;
    late List<Map<String, Object?>> posted;

    BakalariClient client(Map<String, Object?> routes) {
      server = FakeBakalari(routes);
      return BakalariClient(Map.of(fakeConfig), transport: server);
    }

    Map<String, Object?> callback(FakeRequest req) =>
        Uri.splitQueryString(utf8.decode(req.body));

    setUp(() => posted = []);

    Object? Function(FakeRequest) recordJson(Object? reply) => (req) {
          posted.add(
              {'path': req.url.path, ...jsonDecode(utf8.decode(req.body)) as Map<String, Object?>});
          return reply;
        };

    test('noticeboardReadsAllBoardsAndMarksNothingRead', () async {
      final bak = client({
        'GET /next/nastenky.aspx': noticeboardPage(),
        'POST /Noticeboard/GetPostsPageAsync': recordJson({
          'success': true,
          'error': null,
          'data': [postData('3', read: false), postData('2'), postData('1')],
        }),
      });
      final folder = await bak.fetchNoticeboard(limit: 2);
      expect(folder.posts.map((p) => p.id), ['3', '2']);
      expect(folder.hasMore, isTrue);
      final first = folder.posts.first;
      expect(first.title, 'Turnaj & bruslení');
      expect(first.sender, 'ředitelství');
      expect(first.date, '4. 12. 2026');
      expect(first.text, 'Ahoj formulář');
      expect(first.read, isFalse);
      expect(posted.single, {
        'path': '/Noticeboard/GetPostsPageAsync',
        'board': {
          'id': '_all',
          'kod': '@nasttrid@nastred',
          'kodtridy': null,
          'typ': 0,
          'nazev': 'Vše',
          'poradi': -1,
        },
        'page': 1,
        'pageSize': 3,
        'onlyValidForMe': true,
      });
    });

    test('noticeboardWithoutBoardsOrPostsRaises', () async {
      final noBoards = client({
        'GET /next/nastenky.aspx': noticeboardPage(boards: false),
      });
      await expectLater(noBoards.fetchNoticeboard(), throwsStateError);
      final noPosts = client({
        'GET /next/nastenky.aspx': noticeboardPage(),
        'POST /Noticeboard/GetPostsPageAsync':
            {'success': true, 'error': null, 'data': {'x': 1}},
      });
      await expectLater(noPosts.fetchNoticeboard(), throwsStateError);
    });

    test('openingAPostGivesItsLinks', () async {
      final bak = client({
        'POST /Noticeboard/GetMessageDataAsync': recordJson({
          'success': true,
          'error': null,
          'data': postData('3',
              text: '<div>Ahoj <a href="https://x.example.test/f.pdf" '
                  'target="_blank">formulář</a></div>'),
        }),
      });
      final post = await bak.openNoticeboardPost('3');
      expect(post.text, 'Ahoj formulář (https://x.example.test/f.pdf)');
      expect(posted.single,
          {'path': '/Noticeboard/GetMessageDataAsync', 'idmsg': '3'});
    });

    test('inboxReadsTheYearAndSaysWhenMoreExist', () async {
      final bak = client({
        'GET /next/komens.aspx': inboxPage(),
        'POST /next/komens.aspx':
            listing([row('3'), row('2'), row('1')], all: false),
      });
      final folder = await bak.fetchKomensInbox(limit: 2);
      expect(folder.messages.map((m) => m.id), ['3', '2']);
      expect(folder.hasMore, isTrue);
      expect(folder.periodLabel, '20.8.2026 - 31.8.2027');
      final get = server.calls('GET', '/next/komens.aspx').single;
      expect(get.url.queryParameters['s'], 'rok');
      final form = callback(server.calls('POST', '/next/komens.aspx').single);
      expect(form['__CALLBACKID'], r'ctl00$cphmain$message_list_content');
      final param = jsonDecode(
          '${form['__CALLBACKPARAM']}'.substring('c0:'.length)) as Map;
      expect(param['pageNumber'], 1);
      expect(param['pageSize'], 3);
      expect(param['onlyUnread'], isFalse);
    });

    test('olderPeriodAndAllLoaded', () async {
      final bak = client({
        'GET /next/komens.aspx': inboxPage(),
        'POST /next/komens.aspx': listing([row('1')]),
      });
      final folder =
          await bak.fetchKomensInbox(period: KomensPeriod.older, limit: 2);
      expect(folder.messages.single.id, '1');
      expect(folder.hasMore, isFalse);
      expect(server.calls('GET', '/next/komens.aspx').single.url
          .queryParameters['s'], 'starsi');
    });

    test('emptyFolderIsARealEmptyList', () async {
      final bak = client({
        'GET /next/komens.aspx': inboxPage(),
        'POST /next/komens.aspx': listing([]),
      });
      final folder = await bak.fetchKomensInbox();
      expect(folder.messages, isEmpty);
      expect(folder.hasMore, isFalse);
    });

    test('anotherFolderOrAFailedListRaises', () async {
      final wrong = client({
        'GET /next/komens.aspx': inboxPage('odeslane'),
        'POST /next/komens.aspx': listing([row('1')]),
      });
      await expectLater(wrong.fetchKomensInbox(), throwsStateError);
      final failed = client({
        'GET /next/komens.aspx': inboxPage(),
        'POST /next/komens.aspx': dxReply('<div>Chyba</div>'),
      });
      await expectLater(failed.fetchKomensInbox(), throwsStateError);
    });

    test('readingADetailDoesNotMarkItRead', () async {
      final bak = client({
        'POST /Komens/GetMessageDataAsync': recordJson(
            {'success': true, 'error': null, 'data': detailData('7', read: false)}),
        'POST /Komens/SetMessageReadAsync': recordJson(true),
      });
      final d = await bak.fetchKomensMessage('7');
      expect(d.read, isFalse);
      expect(posted, [
        {
          'path': '/Komens/GetMessageDataAsync',
          'idmsg': '7',
          'komensMessageListType': 'prijate'
        }
      ]);
    });

    test('openingAnUnreadMessageMarksItRead', () async {
      final bak = client({
        'POST /Komens/GetMessageDataAsync': recordJson(
            {'success': true, 'error': null, 'data': detailData('7', read: false)}),
        'POST /Komens/SetMessageReadAsync': recordJson(true),
      });
      await bak.openKomensMessage('7');
      expect(posted.last, {'path': '/Komens/SetMessageReadAsync', 'idmsg': '7'});
    });

    test('openingAReadMessageOrAnExcuseSendsNothingMore', () async {
      final details = {
        '7': detailData('7'),
        '8': detailData('8', read: false, kind: 'OMLUVENKA'),
      };
      final bak = client({
        'POST /Komens/GetMessageDataAsync': (FakeRequest req) {
          final id = '${(jsonDecode(utf8.decode(req.body)) as Map)['idmsg']}';
          posted.add({'path': req.url.path, 'idmsg': id});
          return {'success': true, 'error': null, 'data': details[id]};
        },
        'POST /Komens/SetMessageReadAsync': recordJson(true),
      });
      await bak.openKomensMessage('7');
      await bak.openKomensMessage('8');
      expect(posted.map((p) => p['path']),
          everyElement('/Komens/GetMessageDataAsync'));
    });

    test('aDetailOfAnotherMessageRaises', () async {
      final bak = client({
        'POST /Komens/GetMessageDataAsync':
            {'success': true, 'error': null, 'data': detailData('9')},
      });
      await expectLater(bak.fetchKomensMessage('7'), throwsStateError);
    });

    test('confirmPostsTheId', () async {
      final bak = client({
        'POST /Komens/SetMessageConfirmedAsync': recordJson(true),
      });
      expect(await bak.confirmKomens('7'), isTrue);
      expect(posted.single,
          {'path': '/Komens/SetMessageConfirmedAsync', 'idmsg': '7'});
    });

    test('confirmWithoutTrueReadsTheMessageBack', () async {
      for (final confirmed in [false, true]) {
        final bak = client({
          'POST /Komens/SetMessageConfirmedAsync': recordJson(null),
          'POST /Komens/GetMessageDataAsync': {
            'success': true,
            'error': null,
            'data': detailData('7', canConfirm: true, confirmed: confirmed),
          },
        });
        expect(await bak.confirmKomens('7'), confirmed);
      }
    });

    test('attachmentDownloads', () async {
      final bak = client({
        'GET /next/getFile.aspx': (FakeRequest req) => HttpResponseData(
              statusCode: 200,
              url: req.url,
              headers: {
                'content-type': ['image/jpeg']
              },
              bodyBytes: req.url.queryParameters['f'] == 'abc' ? [1, 2, 3] : [],
            ),
      });
      final bytes = await bak.downloadKomensAttachment(
          const KomensAttachment(id: 'abc', name: 'a.jpg', size: 3));
      expect(bytes, [1, 2, 3]);
    });

    test('anHtmlReplyOrAHugeFileIsNotAnAttachment', () async {
      final bak = client({
        'GET /next/getFile.aspx': '<html><body>Chyba</body></html>',
      });
      await expectLater(
          bak.downloadKomensAttachment(
              const KomensAttachment(id: 'abc', name: 'a.pdf')),
          throwsStateError);
      await expectLater(
          bak.downloadKomensAttachment(const KomensAttachment(
              id: 'abc', name: 'a.pdf', size: komensMaxAttachmentBytes + 1)),
          throwsStateError);
      expect(server.calls('GET', '/next/getFile.aspx'), hasLength(1));
    });

    test('emptyPrimaryTitleFallsBackAndUppercaseHtmlRejected', () async {
      final d = komensDetail({
        'Id': '11',
        'Title': '',
        'CaptionText': 'Fallback Title',
        'MessageText':
            '<table><tr><td>A</td><td>B</td></tr></table>'
            '<a href="HTTPS://example.test/x">Link</a>'
            '<a href="javascript:alert(1)"></a>',
      });
      expect(d?.title, 'Fallback Title');
      expect(d?.text, contains('A B'));
      expect(d?.text, contains('Link (HTTPS://example.test/x)'));
      expect(d?.text, isNot(contains('javascript:')));

      final p = noticeboardPost({
        'Id': '12',
        'CaptionText': '',
        'Title': 'Board Fallback',
      });
      expect(p?.title, 'Board Fallback');

      final bak = client({
        'POST /Komens/GetMessageDataAsync': {
          'success': true,
          'error': null,
          'data': detailData('7', read: false),
        },
        'POST /Komens/SetMessageReadAsync': recordJson(true),
        'GET /next/getFile.aspx': (FakeRequest req) => HttpResponseData(
              statusCode: 200,
              url: req.url,
              headers: {
                'content-type': ['Text/HTML; charset=utf-8']
              },
              bodyBytes: utf8.encode('<html>error</html>'),
            ),
      });
      final opened = await bak.openKomensMessage('7');
      expect(opened.read, isTrue);
      await expectLater(
          bak.downloadKomensAttachment(
              const KomensAttachment(id: 'abc', name: 'a.pdf')),
          throwsStateError);
    });
  });
}

/// The list HTML of a callback reply (what [komensRows] parses).
String listingHtml(List<String> rows) =>
    '<ul data-testid="komens-messages-wrapper">${rows.join()}</ul>';
