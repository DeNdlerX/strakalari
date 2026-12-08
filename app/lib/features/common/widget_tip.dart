// The "this screen also fits on your home screen" tip (Android only).
import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../../platform/android/android_channel.dart';
import 'app_tokens.dart';

/// One line on the Timetable / Lunches screen: the same data is available
/// as a home-screen widget. Tapping it explains more and offers to add the
/// widget (the launcher shows its preview first); the cross hides the tip
/// for good. It stays hidden while that widget is already on a home screen.
class WidgetTip extends StatefulWidget {
  /// The widget to offer: `timetable` or `lunches`.
  final String kind;
  final Tokens tok;

  /// The cross: never show this tip again.
  final VoidCallback onDismiss;
  final AndroidChannel channel;

  const WidgetTip({
    super.key,
    required this.kind,
    required this.tok,
    required this.onDismiss,
    this.channel = const AndroidChannel(),
  });

  @override
  State<WidgetTip> createState() => _WidgetTipState();
}

class _WidgetTipState extends State<WidgetTip> with WidgetsBindingObserver {
  ({bool placed, bool canPin})? _state;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the launcher's "add widget" dialog or the home screen.
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final state = await widget.channel.widgetState(widget.kind);
    if (mounted) setState(() => _state = state);
  }

  String _text(String part) => Strings.get('widget_tip_${widget.kind}_$part');

  @override
  Widget build(BuildContext context) {
    final state = _state;
    if (state == null || state.placed) return const SizedBox.shrink();
    final t = widget.tok;
    return Material(
      color: t.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radiusMd),
        side: BorderSide(color: t.border),
      ),
      child: InkWell(
        key: ValueKey('widget_tip:${widget.kind}'),
        onTap: () => _showDetails(context, state.canPin),
        child: Padding(
          padding: EdgeInsets.only(left: t.pad, top: 2, bottom: 2, right: 2),
          child: Row(
            children: [
              Icon(Icons.widgets_outlined, color: t.accent, size: 20),
              SizedBox(width: t.gap),
              Expanded(
                child: Text(
                  _text('title'),
                  style: TextStyle(
                    color: t.text,
                    fontSize: t.fsBody,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('widget_tip_hide:${widget.kind}'),
                tooltip: Strings.get('widget_tip_hide'),
                icon: Icon(Icons.close, size: 18, color: t.muted),
                onPressed: widget.onDismiss,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showDetails(BuildContext context, bool canPin) {
    final t = widget.tok;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: t.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(t.radiusMd)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.all(t.pad * 1.5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: t.gap,
            children: [
              Row(
                children: [
                  Icon(Icons.widgets_outlined, color: t.accent),
                  SizedBox(width: t.gap),
                  Expanded(
                    child: Text(
                      _text('title'),
                      style: TextStyle(
                        color: t.text,
                        fontSize: t.fsBody + 2,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                _text('body'),
                style: TextStyle(color: t.muted, fontSize: t.fsBody),
              ),
              Text(
                Strings.get(
                    canPin ? 'widget_tip_how_pin' : 'widget_tip_how_manual'),
                style: TextStyle(color: t.faint, fontSize: t.fsSmall),
              ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: t.gap,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(sheetCtx).pop(),
                    child: Text(Strings.get('widget_tip_later')),
                  ),
                  if (canPin)
                    FilledButton.icon(
                      key: ValueKey('widget_tip_add:${widget.kind}'),
                      icon: const Icon(Icons.add),
                      label: Text(Strings.get('widget_tip_add')),
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        widget.channel.pinWidget(widget.kind);
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
