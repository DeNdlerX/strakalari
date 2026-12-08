// Komens screen: Nástěnka and Přijaté as flat lists, a post or message
// opened beside the list (wide) or in its place (phone).
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:strakalari_core/strakalari_core.dart' as core;

import '../../l10n/strings.dart';
import '../../widgets/app_widgets.dart' as w;
import '../common/app_tokens.dart';
import 'komens_controller.dart';

class KomensView extends StatelessWidget {
  final KomensController controller;
  final AppTokens tokens;
  final bool narrow;
  final void Function(String url) onOpenUrl;

  const KomensView({
    super.key,
    required this.controller,
    required this.tokens,
    required this.onOpenUrl,
    this.narrow = false,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => narrow ? _phone(context) : _wide(context),
    );
  }

  Widget _phone(BuildContext context) {
    final c = controller;
    final t = tokens;
    if (c.detailOpen) {
      return ListView(
        key: ValueKey('komens_detail:${c.openTab?.name}:${c.openId}'),
        padding: EdgeInsets.zero,
        children: [..._detail(context), const SizedBox(height: 24)],
      );
    }
    return ListView(
      key: PageStorageKey('komens_list:${c.tab.name}'),
      padding: EdgeInsets.zero,
      children: [
        _header(),
        SizedBox(height: t.gap / 2 + 2),
        _tabs(),
        SizedBox(height: t.gap / 2 + 2),
        ..._list(context),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _wide(BuildContext context) {
    final c = controller;
    final t = tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(),
        SizedBox(height: t.gap / 2 + 2),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 400,
                child: ListView(
                  key: PageStorageKey('komens_list:${c.tab.name}'),
                  padding: EdgeInsets.zero,
                  children: [
                    _tabs(),
                    SizedBox(height: t.gap / 2 + 2),
                    ..._list(context),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
              SizedBox(width: t.gap),
              Expanded(
                child: c.detailOpen
                    ? ListView(
                        key: ValueKey(
                            'komens_detail:${c.openTab?.name}:${c.openId}'),
                        padding: EdgeInsets.zero,
                        children: [
                          ..._detail(context),
                          const SizedBox(height: 24),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // -- header and tabs ----------------------------------------------------------

  Widget _header() {
    final c = controller;
    final loading =
        c.tab == KomensTab.board ? c.postsLoading : c.messagesLoading;
    return w.HeaderRow(
      heading: Strings.get('nav_komens'),
      updated: '',
      tok: tokens,
      actions: [
        IconButton(
          key: const Key('komens:reload'),
          tooltip: Strings.get('komens_retry'),
          onPressed: loading ? null : c.reload,
          icon: Icon(Icons.refresh, color: tokens.accent),
        ),
      ],
    );
  }

  Widget _tabs() {
    final c = controller;
    return SegmentedButton<KomensTab>(
      segments: [
        ButtonSegment(
            value: KomensTab.board,
            icon: const Icon(Icons.campaign_outlined),
            label: Text(Strings.get('komens_board'))),
        ButtonSegment(
            value: KomensTab.inbox,
            icon: const Icon(Icons.mail_outline),
            label: Text(Strings.get('komens_inbox'))),
      ],
      selected: {c.tab},
      onSelectionChanged: (sel) => c.selectTab(sel.first),
      showSelectedIcon: false,
    );
  }

  // -- lists --------------------------------------------------------------------

  List<Widget> _list(BuildContext context) {
    final c = controller;
    final t = tokens;
    if (c.tab == KomensTab.board) {
      final posts = c.posts;
      final state = _state(posts == null, c.postsLoading, c.postsError);
      if (state != null) return [state];
      if (posts!.isEmpty) {
        return [
          if (c.postsError.isNotEmpty) _inlineError(c.postsError),
          w.EmptyState(text: Strings.get('komens_board_empty'), tok: t),
        ];
      }
      return [
        if (c.postsError.isNotEmpty) _inlineError(c.postsError),
        _rows([
          for (final p in posts)
            _row(
              key: Key('komens:post:${p.id}'),
              selected: c.openTab == KomensTab.board && c.openId == p.id,
              unread: !p.read,
              title: p.title,
              meta: [p.sender, p.date].where((s) => s.isNotEmpty).join(' · '),
              preview: p.text,
              badges: const [],
              onTap: () => c.openBoardPost(p),
            ),
        ]),
      ];
    }
    final messages = c.messages;
    final period = SegmentedButton<core.KomensPeriod>(
      segments: [
        ButtonSegment(
            value: core.KomensPeriod.year,
            label: Text(Strings.get('komens_period_year'))),
        ButtonSegment(
            value: core.KomensPeriod.older,
            label: Text(Strings.get('komens_period_older'))),
      ],
      selected: {c.period},
      onSelectionChanged: (sel) => c.setPeriod(sel.first),
      showSelectedIcon: false,
    );
    final state =
        _state(messages == null, c.messagesLoading, c.messagesError);
    if (state != null) return [period, state];
    return [
      period,
      SizedBox(height: t.gap / 2 + 2),
      if (c.messagesError.isNotEmpty) _inlineError(c.messagesError),
      if (messages!.isEmpty)
        w.EmptyState(text: Strings.get('komens_inbox_empty'), tok: t)
      else
        _rows([
          for (final m in messages)
            _row(
              key: Key('komens:message:${m.id}'),
              selected: c.openTab == KomensTab.inbox && c.openId == m.id,
              unread: !m.read,
              title: m.title,
              meta: [m.sender, if (m.sent != null) _dateTime(m.sent!)]
                  .where((s) => s.isNotEmpty)
                  .join(' · '),
              preview: m.preview,
              badges: [
                if (m.needsConfirmation)
                  w.Badge(
                      text: Strings.get('komens_to_confirm'),
                      tok: t,
                      kind: 'late'),
                if (_kindLabel(m.kind).isNotEmpty)
                  w.Badge(text: _kindLabel(m.kind), tok: t),
                if (m.hasAttachments)
                  Icon(Icons.attach_file, size: 16, color: t.muted),
              ],
              onTap: () => c.openInboxMessage(m),
            ),
        ]),
      if (c.messagesHasMore)
        Padding(
          padding: EdgeInsets.only(top: t.gap / 2 + 2),
          child: Center(
            child: c.messagesLoading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : w.GhostButton(
                    label: Strings.get('komens_load_more'),
                    tok: t,
                    onPressed: c.loadMore),
          ),
        ),
    ];
  }

  /// Loading spinner or error with a retry while a list has nothing to show.
  Widget? _state(bool empty, bool loading, String error) {
    if (!empty) return null;
    if (loading || error.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return w.EmptyState(
      text: error,
      tok: tokens,
      action: w.GhostButton(
          label: Strings.get('komens_retry'),
          tok: tokens,
          onPressed: controller.reload),
    );
  }

  Widget _inlineError(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: TextStyle(color: tokens.red, fontSize: tokens.fsSmall)),
      );

  Widget _rows(List<Widget> rows) {
    final t = tokens;
    return Container(
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: t.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: t.border),
            rows[i],
          ],
        ],
      ),
    );
  }

  Widget _row({
    required Key key,
    required bool selected,
    required bool unread,
    required String title,
    required String meta,
    required String preview,
    required List<Widget> badges,
    required VoidCallback onTap,
  }) {
    final t = tokens;
    return Material(
      key: key,
      color: selected ? tintColor(t.accent, 0.10) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Row(
                spacing: 8,
                children: [
                  if (unread)
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                          color: t.accent, shape: BoxShape.circle),
                    ),
                  Expanded(
                    child: Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: t.text,
                            fontSize: t.fsBody,
                            fontWeight:
                                unread ? FontWeight.w700 : FontWeight.w600)),
                  ),
                ],
              ),
              if (meta.isNotEmpty)
                Text(meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.muted, fontSize: t.fsSmall)),
              if (preview.isNotEmpty)
                Text(preview.replaceAll(RegExp(r'\s+'), ' '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.faint, fontSize: t.fsSmall)),
              if (badges.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: badges,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // -- detail -------------------------------------------------------------------

  List<Widget> _detail(BuildContext context) {
    final c = controller;
    final t = tokens;
    final post = c.post;
    final message = c.message;
    final title = post?.title ?? message?.title ?? '';
    final meta = post != null
        ? [post.sender, post.date]
        : message != null
            ? [message.sender, message.time]
            : const <String>[];
    final text = post?.text ?? message?.text ?? '';
    final attachments = post?.attachments ?? message?.attachments ?? const [];
    return [
      Row(
        children: [
          IconButton(
            key: const Key('komens:close'),
            tooltip: Strings.get('close'),
            onPressed: c.closeDetail,
            icon: Icon(narrow ? Icons.arrow_back : Icons.close,
                color: t.muted),
          ),
          Expanded(
            child: Text(
              c.openTab == KomensTab.board
                  ? Strings.get('komens_board')
                  : Strings.get('komens_inbox'),
              style: TextStyle(color: t.muted, fontSize: t.fsSmall),
            ),
          ),
        ],
      ),
      if (c.openLoading)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: LinearProgressIndicator(minHeight: 2),
        ),
      if (c.openError.isNotEmpty)
        w.EmptyState(
          text: c.openError,
          tok: t,
          action: w.GhostButton(
            label: Strings.get('komens_retry'),
            tok: t,
            onPressed: c.retryOpen,
          ),
        ),
      if (title.isNotEmpty || text.isNotEmpty)
        w.AppCard(
          tok: t,
          children: [
            Text(title,
                style: TextStyle(
                    color: t.text,
                    fontSize: t.fsSection,
                    fontWeight: FontWeight.w700)),
            Text(meta.where((s) => s.isNotEmpty).join(' · '),
                style: TextStyle(color: t.muted, fontSize: t.fsSmall)),
            if (message != null && _kindLabel(message.kind).isNotEmpty)
              w.Badge(text: _kindLabel(message.kind), tok: t),
            const SizedBox(height: 4),
            _LinkText(
              text: text,
              style: TextStyle(color: t.text, fontSize: t.fsBody, height: 1.4),
              linkColor: t.accent,
              onOpenUrl: onOpenUrl,
            ),
          ],
        ),
      if (attachments.isNotEmpty) ...[
        SizedBox(height: t.gap / 2 + 2),
        Text(Strings.get('komens_attachments'),
            style: TextStyle(
                color: t.text,
                fontSize: t.fsSmall,
                fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        _rows([
          for (final f in attachments)
            ListTile(
              key: Key('komens:attachment:${f.id}'),
              dense: true,
              leading: c.downloading == f.id
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(Icons.attach_file, color: t.accent),
              title: Text(f.name,
                  style: TextStyle(color: t.text, fontSize: t.fsBody)),
              subtitle: f.sizeText.isEmpty
                  ? null
                  : Text(f.sizeText,
                      style: TextStyle(color: t.muted, fontSize: t.fsSmall)),
              onTap: c.downloading == null ? () => c.openAttachment(f) : null,
            ),
        ]),
      ],
      if (message != null && message.canConfirm) ...[
        SizedBox(height: t.gap / 2 + 2),
        if (message.confirmed)
          Row(
            spacing: 6,
            children: [
              Icon(Icons.check_circle_outline, color: t.green, size: 18),
              Text(Strings.get('komens_confirmed'),
                  style: TextStyle(color: t.green, fontSize: t.fsSmall)),
            ],
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: w.PrimaryButton(
              key: const Key('komens:confirm'),
              label: Strings.get('komens_confirm'),
              tok: t,
              onPressed: c.confirming ? null : c.confirmOpen,
            ),
          ),
      ],
    ];
  }
}

String _kindLabel(String kind) => switch (kind) {
      'HODNOCENI' => Strings.get('komens_kind_rating'),
      'komens' => Strings.get('komens_kind_system'),
      _ => '',
    };

String _dateTime(DateTime d) =>
    '${d.day}. ${d.month}. ${d.year} ${d.hour}:${d.minute.toString().padLeft(2, '0')}';

final _urlRe = RegExp(r'https?://[^\s()<>]+[^\s()<>.,;:!?]');

/// Selectable text whose web addresses open on tap.
class _LinkText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final Color linkColor;
  final void Function(String url) onOpenUrl;

  const _LinkText({
    required this.text,
    required this.style,
    required this.linkColor,
    required this.onOpenUrl,
  });

  @override
  State<_LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<_LinkText> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _clear() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in _urlRe.allMatches(widget.text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: widget.text.substring(last, m.start)));
      }
      final url = m.group(0)!;
      final tap = TapGestureRecognizer()..onTap = () => widget.onOpenUrl(url);
      _recognizers.add(tap);
      spans.add(TextSpan(
        text: url,
        style: TextStyle(
            color: widget.linkColor, decoration: TextDecoration.underline),
        recognizer: tap,
      ));
      last = m.end;
    }
    if (last < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(last)));
    }
    return SelectableText.rich(TextSpan(style: widget.style, children: spans));
  }
}
