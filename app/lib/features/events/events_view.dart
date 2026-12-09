// Plán akcí screen: the school's events from today on, by day; tapping an
// event shows its description, rooms, classes and the students named.
import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:strakalari_core/strakalari_core.dart' as core;

import '../../l10n/strings.dart';
import '../../widgets/app_widgets.dart' as w;
import '../common/app_tokens.dart';
import '../common/format.dart';
import 'events_controller.dart';

String _hm(DateTime t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

/// When [e] is, for its row: its days, "all day", its lessons or its clock.
String eventWhen(core.SchoolEvent e) {
  if (e.firstDay != e.lastDay) {
    return '${czDay(e.firstDay)} – ${czDay(e.lastDay)}';
  }
  if (e.allDay || e.kind.isHoliday) return Strings.get('events_all_day');
  final time =
      e.end.isAfter(e.start) ? '${_hm(e.start)}–${_hm(e.end)}' : _hm(e.start);
  if (e.fromLesson.isEmpty) return time;
  final lessons = (e.toLesson.isEmpty || e.toLesson == e.fromLesson)
      ? Strings.format('events_lesson', {'n': e.fromLesson})
      : Strings.format(
          'events_lessons', {'from': e.fromLesson, 'to': e.toLesson});
  return '$lessons · $time';
}

class EventsView extends StatelessWidget {
  final EventsController controller;
  final AppTokens tokens;

  const EventsView({super.key, required this.controller, required this.tokens});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final t = tokens;
        return ListView(
          key: const PageStorageKey('events_list'),
          padding: EdgeInsets.zero,
          children: [
            _header(),
            SizedBox(height: t.gap / 2 + 2),
            _filter(),
            SizedBox(height: t.gap / 2 + 2),
            ..._list(),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }

  Widget _header() {
    final c = controller;
    return w.HeaderRow(
      heading: Strings.get('nav_events'),
      updated: '',
      tok: tokens,
      actions: [
        IconButton(
          key: const Key('events:reload'),
          tooltip: Strings.get('refresh_data'),
          onPressed: c.loading ? null : c.load,
          icon: Icon(Icons.refresh, color: tokens.accent),
        ),
      ],
    );
  }

  Widget _filter() {
    final c = controller;
    return SegmentedButton<bool>(
      segments: [
        ButtonSegment(
            value: true,
            icon: const Icon(Icons.person_outline),
            label: Text(Strings.get('events_mine'))),
        ButtonSegment(
            value: false,
            icon: const Icon(Icons.groups_outlined),
            label: Text(Strings.get('events_all'))),
      ],
      selected: {c.onlyMine},
      onSelectionChanged: (sel) => c.setOnlyMine(sel.first),
      showSelectedIcon: false,
    );
  }

  List<Widget> _list() {
    final c = controller;
    final t = tokens;
    final events = c.events;
    if (events == null) {
      if (c.loading || c.error.isEmpty) {
        return const [
          Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          ),
        ];
      }
      return [
        w.EmptyState(
          text: c.error,
          tok: t,
          action: w.GhostButton(
              label: Strings.get('komens_retry'), tok: t, onPressed: c.load),
        ),
      ];
    }
    final now = clock.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = eventDays(events, today);
    return [
      if (c.error.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(c.error,
              style: TextStyle(color: t.red, fontSize: t.fsSmall)),
        ),
      if (days.isEmpty) w.EmptyState(text: Strings.get('events_empty'), tok: t),
      for (final (day, dayEvents) in days) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
          child: Text(
            '${day == today ? '${Strings.get('nav_today')} · ' : ''}'
            '${dayName(day, Strings.lang, short: true)} ${czDay(day)}',
            style: TextStyle(
                color: t.muted,
                fontSize: t.fsSmall,
                fontWeight: FontWeight.w600),
          ),
        ),
        _rows([for (final e in dayEvents) _row(e)]),
      ],
    ];
  }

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

  Widget _row(core.SchoolEvent e) {
    final t = tokens;
    final c = controller;
    final more = [
      if (e.description.isNotEmpty) e.description,
      if (e.rooms.isNotEmpty)
        Strings.format('events_rooms', {'rooms': e.rooms}),
      if (e.classes.isNotEmpty)
        Strings.format('events_classes', {'classes': e.classes}),
      if (e.students.isNotEmpty)
        Strings.format('events_students', {'students': e.students}),
    ];
    final open = more.isNotEmpty && c.expanded == eventKey(e);
    final badge = switch (e.kind) {
      core.SchoolEventKind.schoolHoliday =>
        w.Badge(text: Strings.get('events_holiday'), tok: t, kind: 'ok'),
      core.SchoolEventKind.nationalHoliday => w.Badge(
          text: Strings.get('events_national_holiday'), tok: t, kind: 'late'),
      _ => e.type.isNotEmpty ? w.Badge(text: e.type, tok: t) : null,
    };
    return Material(
      key: Key('events:${eventKey(e)}'),
      color: Colors.transparent,
      child: InkWell(
        onTap: more.isEmpty ? null : () => c.toggle(e),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Text(e.name,
                        style: TextStyle(
                            color: t.text,
                            fontSize: t.fsBody,
                            fontWeight: FontWeight.w600)),
                  ),
                  if (more.isNotEmpty)
                    Icon(open ? Icons.expand_less : Icons.expand_more,
                        size: 20, color: t.faint),
                ],
              ),
              Text(eventWhen(e),
                  style: TextStyle(color: t.muted, fontSize: t.fsSmall)),
              if (badge != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Align(alignment: Alignment.centerLeft, child: badge),
                ),
              if (open)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: SelectableText(more.join('\n\n'),
                      style: TextStyle(
                          color: t.text, fontSize: t.fsSmall, height: 1.4)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
