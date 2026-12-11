// Komens over plain HTTP: Nástěnka (the noticeboards) and Přijaté zprávy
// (the received folder), one message's detail, marking it read,
// confirming it and attachments.
//
// The received folder loads the way the web page does (its list
// callback). Reading a message's detail does not mark it read: the web
// page sends a separate request for that, and so does
// [KomensMixin.markKomensRead]. A noticeboard post is marked read by
// opening it ([KomensMixin.openNoticeboardPost]), as on the web.
//
// Full refreshes keep the newest messages and posts in the data cache
// (`komens_inbox`, `noticeboard`): the screen shows them at once and
// the refresh tells new ones from them.
import 'dart:convert';

import '../automation/cancel.dart';
import 'client.dart';
import 'extractors.dart' show htmlUnescape, parseOutboxSortDate;

/// Komens → Přijaté zprávy, its list callback control and the list type
/// the page reports for the received folder.
const String komensInboxPath = '/next/komens.aspx';
const String _listCallbackId = 'ctl00\$cphmain\$message_list_content';
const String komensInboxListType = 'prijate';

/// Komens → Nástěnka.
const String noticeboardPath = '/next/nastenky.aspx';

/// Attachments larger than this are not downloaded.
const int komensMaxAttachmentBytes = 25 * 1024 * 1024;

/// A period of the received folder (the page's `?s=` query).
enum KomensPeriod {
  /// The current school year.
  year('rok'),

  /// Everything before the current school year.
  older('starsi');

  const KomensPeriod(this.query);
  final String query;
}

/// One row of the received folder.
class KomensMessage {
  final String id;

  /// `data-msgtype`: `OBECNA` (general), `HODNOCENI` (rating),
  /// `komens` (system message), `OMLUVENKA` (excuse).
  final String kind;
  final String sender;
  final String title;
  final String preview;

  /// When it was sent (from `data-sortdate`), null when missing.
  final DateTime? sent;
  final bool read;

  /// The sender asked for a confirmation that was not given yet.
  final bool needsConfirmation;
  final bool hasAttachments;

  const KomensMessage({
    required this.id,
    required this.kind,
    required this.sender,
    required this.title,
    required this.preview,
    required this.sent,
    required this.read,
    required this.needsConfirmation,
    required this.hasAttachments,
  });

  /// This row in the data cache's form.
  Map<String, Object?> toCache() => {
        'id': id,
        'kind': kind,
        'sender': sender,
        'title': title,
        'preview': preview,
        'sent': sent?.toIso8601String(),
        'read': read,
        'needs_confirmation': needsConfirmation,
        'has_attachments': hasAttachments,
      };

  /// A row from [toCache]'s form; null when broken.
  static KomensMessage? fromCache(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}';
    if (id.isEmpty) return null;
    return KomensMessage(
      id: id,
      kind: '${raw['kind'] ?? ''}',
      sender: '${raw['sender'] ?? ''}',
      title: '${raw['title'] ?? ''}',
      preview: '${raw['preview'] ?? ''}',
      sent: DateTime.tryParse('${raw['sent'] ?? ''}'),
      read: raw['read'] == true,
      needsConfirmation: raw['needs_confirmation'] == true,
      hasAttachments: raw['has_attachments'] == true,
    );
  }
}

/// The cached received messages (see [KomensMessage.toCache]).
List<KomensMessage> komensMessagesFromCache(Object? raw) => [
      if (raw is List)
        for (final item in raw) ?KomensMessage.fromCache(item),
    ];

/// The rows of one folder read, newest first.
class KomensFolder {
  final List<KomensMessage> messages;

  /// More messages exist than were asked for.
  final bool hasMore;

  /// The dates the page lists, e.g. `20.8.2026 - 31.8.2027`.
  final String periodLabel;

  const KomensFolder(this.messages,
      {this.hasMore = false, this.periodLabel = ''});
}

/// One attachment of a message.
class KomensAttachment {
  final String id;
  final String name;

  /// Size as the web shows it (`39 KB`).
  final String sizeText;

  /// Size in bytes, 0 when unknown.
  final int size;

  const KomensAttachment(
      {required this.id,
      required this.name,
      this.sizeText = '',
      this.size = 0});

  Map<String, Object?> toCache() =>
      {'id': id, 'name': name, 'size_text': sizeText, 'size': size};

  static KomensAttachment? fromCache(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}';
    if (id.isEmpty) return null;
    return KomensAttachment(
      id: id,
      name: '${raw['name'] ?? ''}',
      sizeText: '${raw['size_text'] ?? ''}',
      size: raw['size'] is int ? raw['size'] as int : 0,
    );
  }
}

/// One message as `/Komens/GetMessageDataAsync` returns it.
class KomensDetail {
  final String id;
  final String kind;
  final String title;
  final String sender;

  /// The send time as the web shows it (`24.6.2024 10:30`).
  final String time;

  /// The message body as plain text (see [komensPlainText]).
  final String text;
  final List<KomensAttachment> attachments;
  final bool read;

  /// The sender asked for a confirmation.
  final bool canConfirm;
  final bool confirmed;

  const KomensDetail({
    required this.id,
    required this.kind,
    required this.title,
    required this.sender,
    required this.time,
    required this.text,
    required this.attachments,
    required this.read,
    required this.canConfirm,
    required this.confirmed,
  });

  bool get needsConfirmation => canConfirm && !confirmed;
}

final _rowRe = RegExp(r'<table\b([^>]*\bdata-idmsg="\d+"[^>]*)>(.*?)</table>',
    dotAll: true, caseSensitive: false);
final _senderRe = RegExp(
    r'class="message_list_header"[^>]*>\s*<div[^>]*>(.*?)</div>',
    dotAll: true);
final _titleRe =
    RegExp(r'class="message_list_title"[^>]*>(.*?)</div>', dotAll: true);
final _previewRe = RegExp(
    r'class="message_list_previewtext_detail"[^>]*>(.*?)</div>',
    dotAll: true);
final _clipRe = RegExp(r'<i\b[^>]*\bico20-zpravy-sponka\b[^>]*>');

String? _attr(String attrs, String name) => RegExp(
        '\\b$name="([^"]*)"',
        caseSensitive: false)
    .firstMatch(attrs)
    ?.group(1);

bool _isTrue(String? value) => (value ?? '').trim().toLowerCase() == 'true';

String _text(String? fragment) => htmlUnescape(
        (fragment ?? '').replaceAll(RegExp(r'<[^>]+>'), ' '))
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// The rows of a Komens list callback reply, in list order. Never raises.
List<KomensMessage> komensRows(Object? listHtml) {
  final out = <KomensMessage>[];
  final seen = <String>{};
  for (final match in _rowRe.allMatches('${listHtml ?? ''}')) {
    final attrs = match.group(1)!;
    final body = match.group(2)!;
    final id = _attr(attrs, 'data-idmsg')!;
    if (!seen.add(id)) continue;
    final clip = _clipRe.firstMatch(body)?.group(0) ?? '';
    out.add(KomensMessage(
      id: id,
      kind: (_attr(attrs, 'data-msgtype') ?? '').trim(),
      sender: _text(_senderRe.firstMatch(body)?.group(1)),
      title: _text(_titleRe.firstMatch(body)?.group(1)),
      preview: _text(_previewRe.firstMatch(body)?.group(1)),
      sent: _sortDateTime(_attr(attrs, 'data-sortdate')),
      read: _isTrue(_attr(attrs, 'data-read')),
      needsConfirmation: _isTrue(_attr(attrs, 'data-toconfirm')) &&
          !_isTrue(_attr(attrs, 'data-confirmed')),
      hasAttachments:
          clip.isNotEmpty && !clip.replaceAll(' ', '').contains('visibility:hidden'),
    ));
  }
  return out;
}

/// `0:2026-12-08T09:59:34` → that local time; null when unparseable.
DateTime? _sortDateTime(String? value) {
  final day = parseOutboxSortDate(value);
  if (day == null) return null;
  final time = RegExp(r'T(\d{2}):(\d{2})(?::(\d{2}))?').firstMatch(value!);
  if (time == null) return day;
  return DateTime(day.year, day.month, day.day, int.parse(time.group(1)!),
      int.parse(time.group(2)!), int.parse(time.group(3) ?? '0'));
}

/// A Komens message body (HTML) as plain text: line breaks and paragraphs
/// kept, list items bulleted, links written as `text (url)` when the text
/// is not the url itself. Never raises.
String komensPlainText(Object? html) {
  var s = '${html ?? ''}';
  s = s.replaceAll(RegExp(r'<(script|style)\b.*?</\1>',
      dotAll: true, caseSensitive: false), '');
  s = s.replaceAllMapped(
      RegExp(r'<a\b[^>]*?\bhref="([^"]*)"[^>]*>(.*?)</a>',
          dotAll: true, caseSensitive: false), (m) {
    final url = htmlUnescape(m.group(1)!).trim();
    final label = _text(m.group(2));
    final isHttp = RegExp(r'^https?://', caseSensitive: false).hasMatch(url);
    if (label.isEmpty) return isHttp ? url : '';
    if (label == url || !isHttp) return label;
    return '$label ($url)';
  });
  s = s.replaceAll(RegExp(r'\s*\n\s*'), ' ');
  s = s.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  s = s.replaceAll(RegExp(r'<li\b[^>]*>', caseSensitive: false), '\n• ');
  s = s.replaceAll(RegExp(r'</(td|th)>', caseSensitive: false), ' ');
  s = s.replaceAll(
      RegExp(r'</(p|div|ul|ol|h[1-6]|tr|table)>', caseSensitive: false),
      '\n');
  s = s.replaceAll(RegExp(r'<[^>]+>'), '');
  s = htmlUnescape(s).replaceAll(' ', ' ');
  final lines = s.split('\n').map((l) => l.replaceAll(RegExp(r'[ \t]+'), ' ').trim());
  return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

String _firstNonEmpty(Object? first, Object? second) {
  final a = _text('${first ?? ''}');
  return a.isNotEmpty ? a : _text('${second ?? ''}');
}

/// The detail reply of `/Komens/GetMessageDataAsync` as a [KomensDetail];
/// null when it is not a message.
KomensDetail? komensDetail(Object? data) {
  if (data is! Map) return null;
  final id = '${data['Id'] ?? ''}'.trim();
  if (id.isEmpty) return null;
  return KomensDetail(
    id: id,
    kind: '${data['Kind'] ?? ''}'.trim(),
    title: _firstNonEmpty(data['Title'], data['CaptionText']),
    sender: _text('${data['Jmeno'] ?? ''}'),
    time: '${data['Cas'] ?? ''}'.trim(),
    text: komensPlainText(data['MessageText']),
    attachments: _attachments(data['Files']),
    read: data['CetlJsem'] == true,
    canConfirm: data['MohuPotvrdit'] == true,
    confirmed: data['Potvrzeno'] == true,
  );
}

List<KomensAttachment> _attachments(Object? files) => [
      if (files is List)
        for (final f in files)
          if (f is Map && '${f['id'] ?? ''}'.trim().isNotEmpty)
            KomensAttachment(
              id: '${f['id']}'.trim(),
              name: '${f['name'] ?? ''}'.trim(),
              sizeText: '${f['SizeText'] ?? ''}'.trim(),
              size: f['Size'] is int ? f['Size'] as int : 0,
            ),
    ];

/// One noticeboard post.
class NoticeboardPost {
  final String id;
  final String title;
  final String sender;

  /// The send date as the web shows it (`4. 12. 2026`).
  final String date;

  /// The post as plain text (see [komensPlainText]). The list leaves the
  /// links' addresses out; an opened post has them.
  final String text;
  final List<KomensAttachment> attachments;
  final bool read;

  const NoticeboardPost({
    required this.id,
    required this.title,
    required this.sender,
    required this.date,
    required this.text,
    required this.attachments,
    required this.read,
  });

  /// This post in the data cache's form.
  Map<String, Object?> toCache() => {
        'id': id,
        'title': title,
        'sender': sender,
        'date': date,
        'text': text,
        'attachments': [for (final f in attachments) f.toCache()],
        'read': read,
      };

  /// A post from [toCache]'s form; null when broken.
  static NoticeboardPost? fromCache(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}';
    if (id.isEmpty) return null;
    final files = raw['attachments'];
    return NoticeboardPost(
      id: id,
      title: '${raw['title'] ?? ''}',
      sender: '${raw['sender'] ?? ''}',
      date: '${raw['date'] ?? ''}',
      text: '${raw['text'] ?? ''}',
      attachments: [
        if (files is List)
          for (final f in files) ?KomensAttachment.fromCache(f),
      ],
      read: raw['read'] == true,
    );
  }
}

/// The cached noticeboard posts (see [NoticeboardPost.toCache]).
List<NoticeboardPost> noticeboardFromCache(Object? raw) => [
      if (raw is List)
        for (final item in raw) ?NoticeboardPost.fromCache(item),
    ];

/// The posts of the noticeboards, newest first.
class NoticeboardFolder {
  final List<NoticeboardPost> posts;

  /// More posts exist than were asked for.
  final bool hasMore;

  const NoticeboardFolder(this.posts, {this.hasMore = false});
}

/// A post of `/Noticeboard/GetPostsPageAsync` or
/// `/Noticeboard/GetMessageDataAsync`; null when it is not one.
NoticeboardPost? noticeboardPost(Object? data) {
  if (data is! Map) return null;
  final id = '${data['Id'] ?? ''}'.trim();
  if (id.isEmpty) return null;
  return NoticeboardPost(
    id: id,
    title: _firstNonEmpty(data['CaptionText'], data['Title']),
    sender: _text('${data['SenderFullName'] ?? ''}'),
    date: _text('${data['DateSendText'] ?? ''}'),
    text: komensPlainText(data['MessageText']),
    attachments: _attachments(data['Files']),
    read: data['CetlJsem'] == true,
  );
}

/// The "Vše" (all boards) tab of the noticeboard page, as its script
/// sends it back; null when the page has none.
Map<String, Object?>? noticeboardAllBoard(String pageHtml) {
  final raw = RegExp(r"'cpTabs':'((?:[^'\\]|\\.)*)'").firstMatch(pageHtml);
  if (raw == null) return null;
  // A single-quoted script string: only its own escapes come off, JSON's
  // (`á`, `\"`) stay for the JSON decoder.
  final json = raw.group(1)!.replaceAllMapped(
      RegExp(r"\\([\\'])"), (m) => m.group(1)!);
  try {
    final tabs = jsonDecode(json);
    if (tabs is! List) return null;
    for (final tab in tabs) {
      if (tab is Map && tab['id'] == '_all') {
        return Map<String, Object?>.from(tab);
      }
    }
  } on FormatException {
    return null;
  }
  return null;
}

/// Mixin of [BakalariClientBase]; uses its session state.
mixin KomensMixin on BakalariClientBase {
  /// Komens → Nástěnka, all boards: the newest [limit] posts, only the
  /// current ones unless [onlyCurrent] is false. Marks nothing read.
  Future<NoticeboardFolder> fetchNoticeboard(
      {bool onlyCurrent = true, int limit = 50}) async {
    raiseIfCancelledNow();
    final session = bakalariSession();
    final board = noticeboardAllBoard(await session.getHtml(noticeboardPath));
    if (board == null) {
      throw StateError('Noticeboard page has no boards (format changed?)');
    }
    // One post more than asked for tells whether more exist (as the page does).
    final data = await session.json(
      'POST',
      '/Noticeboard/GetPostsPageAsync',
      jsonBody: {
        'board': board,
        'page': 1,
        'pageSize': limit + 1,
        'onlyValidForMe': onlyCurrent,
      },
    );
    if (data is! List) {
      throw StateError('Noticeboard posts did not load (format changed?)');
    }
    final posts = [
      for (final item in data) ?noticeboardPost(item),
    ];
    return NoticeboardFolder(
      posts.length > limit ? posts.sublist(0, limit) : posts,
      hasMore: posts.length > limit,
    );
  }

  /// One noticeboard post with its links. The web marks a post read when
  /// it is opened this way.
  Future<NoticeboardPost> openNoticeboardPost(String id) async {
    raiseIfCancelledNow();
    final data = await bakalariSession().json(
        'POST', '/Noticeboard/GetMessageDataAsync',
        jsonBody: {'idmsg': id});
    final post = noticeboardPost(data);
    if (post == null || post.id != id) {
      throw StateError('Noticeboard post $id did not load (format changed?)');
    }
    return post;
  }

  /// Komens → Přijaté zprávy for [period]: its newest [limit] messages.
  Future<KomensFolder> fetchKomensInbox(
      {KomensPeriod period = KomensPeriod.year, int limit = 50}) async {
    raiseIfCancelledNow();
    final session = bakalariSession();
    final path = '$komensInboxPath?s=${period.query}';
    final page = await session.getHtml(path);
    final listType = RegExp('id="hfListType"[^>]*?value="([^"]*)"')
        .firstMatch(page);
    if (listType == null || listType.group(1) != komensInboxListType) {
      throw StateError(
          'Komens page is not the received folder (format changed?)');
    }
    // One row more than asked for tells whether more exist (as the page does).
    final param = jsonEncode({
      'showRepressed': false,
      'pageNumber': 1,
      'pageSize': limit + 1,
      'reloadMessages': true,
      'sortOrder': 0,
      'onlyRating': true,
      'onlyExcuses': true,
      'onlySystemMessages': true,
      'onlyGeneralMessages': true,
      'onlyUnread': false,
    });
    final listing =
        await session.dxCallback(path, page, _listCallbackId, param);
    if (!listing.contains('komens-messages-wrapper')) {
      throw StateError('Komens list did not load (format changed?)');
    }
    final rows = komensRows(listing);
    final label = RegExp('id="cphmain_obdobiLabel"[^>]*>([^<]*)<')
        .firstMatch(page)
        ?.group(1);
    return KomensFolder(
      rows.length > limit ? rows.sublist(0, limit) : rows,
      hasMore: rows.length > limit,
      periodLabel: _text(label),
    );
  }

  /// One received message. Does not mark it read.
  Future<KomensDetail> fetchKomensMessage(String id) async {
    raiseIfCancelledNow();
    final data = await bakalariSession().json(
      'POST',
      '/Komens/GetMessageDataAsync',
      jsonBody: {'idmsg': id, 'komensMessageListType': komensInboxListType},
    );
    final detail = komensDetail(data);
    if (detail == null || detail.id != id) {
      throw StateError('Komens message $id did not load (format changed?)');
    }
    return detail;
  }

  /// One received message, marked read when it was not, as opening it on
  /// the web does (an excuse is marked read only by confirming it).
  Future<KomensDetail> openKomensMessage(String id) async {
    final detail = await fetchKomensMessage(id);
    if (!detail.read && detail.kind != 'OMLUVENKA') {
      try {
        await markKomensRead(id);
        return KomensDetail(
          id: detail.id,
          kind: detail.kind,
          title: detail.title,
          sender: detail.sender,
          time: detail.time,
          text: detail.text,
          attachments: detail.attachments,
          read: true,
          canConfirm: detail.canConfirm,
          confirmed: detail.confirmed,
        );
      } on CancelledError {
        rethrow;
      } on Object catch (e) {
        log('Warning: could not mark Komens message $id read ($e).');
      }
    }
    return detail;
  }

  /// Marks a received message read, as opening it on the web does.
  Future<void> markKomensRead(String id) async {
    raiseIfCancelledNow();
    await bakalariSession().json('POST', '/Komens/SetMessageReadAsync',
        jsonBody: {'idmsg': id});
  }

  /// Confirms a received message ("Potvrdit přečtení"). True when the
  /// server accepted it: a reply other than `true` proves nothing, so the
  /// message is read back and its own confirmed flag decides.
  Future<bool> confirmKomens(String id) async {
    raiseIfCancelledNow();
    final data = await bakalariSession().json(
        'POST', '/Komens/SetMessageConfirmedAsync',
        jsonBody: {'idmsg': id});
    if (data == true) return true;
    return (await fetchKomensMessage(id)).confirmed;
  }

  /// The bytes of one attachment (`/next/getFile.aspx`).
  Future<List<int>> downloadKomensAttachment(KomensAttachment file) async {
    raiseIfCancelledNow();
    if (file.size > komensMaxAttachmentBytes) {
      throw StateError('attachment ${file.name} is too large');
    }
    final resp = await bakalariSession().request(
        'GET', '/next/getFile.aspx?f=${Uri.encodeQueryComponent(file.id)}');
    final contentLen = int.tryParse(resp.firstHeader('content-length') ?? '');
    if ((contentLen != null && contentLen > komensMaxAttachmentBytes) ||
        resp.bodyBytes.length > komensMaxAttachmentBytes) {
      throw StateError('attachment ${file.name} is too large');
    }
    if ((resp.firstHeader('content-type') ?? '').toLowerCase().contains('html') &&
        !file.name.toLowerCase().endsWith('.html') &&
        !file.name.toLowerCase().endsWith('.htm')) {
      throw StateError('attachment ${file.name} did not download');
    }
    return resp.bodyBytes;
  }
}
