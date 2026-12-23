// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- Master data › Timetable: the weekly classes by day, how many weeks ahead their sessions are made, and
// the sheet that adds or changes an entry (session_timetable_editor.dart). Whoever manages the services adds an entry,
// changes it, retires it (its sessions nobody booked go with it) and brings it back.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';

import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../money/domain/service_item.dart';
import '../../money/providers/money_providers.dart' show allServicesProvider;
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../providers/session_providers.dart';
import 'class_directory_panel.dart';
import 'session_leader_words.dart';
import 'session_timetable_board.dart';
import 'session_timetable_editor.dart';

/// The room from which the timetable is the week board rather than the list by day.
const double _boardMinWidth = 720;

class SessionTimetableScreen extends ConsumerWidget {
  const SessionTimetableScreen({super.key, this.agenda});

  /// The day's agenda of the places and rooms, given by the app (it reads the bookings, which this feature does not).
  final Widget Function(DateTime day)? agenda;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    // #4709 -- drawn from the room the page gets: the week board at the desk, the list by day on a phone
    return LayoutBuilder(
      builder: (context, constraints) {
        // content-fit: the week board needs this room for its day columns; below it the list by day reads better
        final board = constraints.maxWidth >= _boardMinWidth;
        void add() => TimetableEditor.open(context, ref, workspace!.id, null);
        return Scaffold(
          appBar: pageBar(
            context,
            title: l10n.sessionTimetableTitle,
            actions: [
              IconButton(
                key: const ValueKey('session-timetable-calendar'),
                icon: const Icon(Icons.calendar_month),
                // #5216 -- named by where it leads, not by the page it is on
                tooltip: l10n.sessionTimetableOpenCalendar,
                onPressed: () => context.go(Routes.calendarSessions),
              ),
              if (agenda case final agenda?) agenda(_today(ref)),
              if (workspace != null) ClassDirectoryButton(workspace: workspace.id),
              HelpDot(l10n.sessionTimetableTitle, anchor: HelpAnchor.sessionTimetable),
            ],
          ),
          // #5216 -- on a phone Add has a footer of its own: the list ends above it, so the last class's details and its
          // archive button are never under it
          bottomNavigationBar: workspace == null || board ? null : _AddFooter(onAdd: add),
          body: workspace == null
              ? const SizedBox.shrink()
              : SingleChildScrollView(
                  padding: AppSpacing.gutterAll,
                  child: board
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _Header(workspaceId: workspace.id, onAdd: add),
                            const FormGap(),
                            _Entries(workspaceId: workspace.id, board: true),
                          ],
                        )
                      : Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(l10n.sessionTimetableSubtitle),
                                const FormGap(),
                                _WeeksAhead(workspaceId: workspace.id),
                                // #3631 -- the days nothing is made: the business's closure days and holidays
                                ListTile(
                                  key: const ValueKey('session-timetable-closures'),
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.event_busy_outlined),
                                  title: Text(l10n.availabilityClosureDays),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => context.push(Routes.openingDays),
                                ),
                                const FormGap(),
                                _Entries(workspaceId: workspace.id, board: false),
                              ],
                            ),
                          ),
                        ),
                ),
        );
      },
    );
  }
}

/// #4709 -- the board's header: what the timetable is, how many weeks ahead its sessions are made and the closure days as
/// two quiet actions, and Add a class as the page's one filled action.
class _Header extends ConsumerWidget {
  const _Header({required this.workspaceId, required this.onAdd});

  final String workspaceId;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final weeks = ref.watch(sessionWeeksAheadProvider(workspaceId)).value;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
          child: Text(l10n.sessionTimetableSubtitle),
        ),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (weeks != null)
              ActionChip(
                key: const ValueKey('session-timetable-weeks'),
                avatar: const Icon(Icons.event_repeat_outlined),
                label: Text(l10n.sessionTimetableWeeksAhead(weeks)),
                onPressed: () => TimetableEditor.openWeeks(context, ref, workspaceId, weeks),
              ),
            ActionChip(
              key: const ValueKey('session-timetable-closures'),
              avatar: const Icon(Icons.event_busy_outlined),
              label: Text(l10n.availabilityClosureDays),
              onPressed: () => context.push(Routes.openingDays),
            ),
            FilledButton.icon(
              key: const ValueKey('session-timetable-add'),
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: Text(l10n.sessionTimetableAdd),
            ),
          ],
        ),
      ],
    );
  }
}

/// #5216 -- Add a class on a phone: a bar below the list, clear of the system's insets, as wide as the list's column.
class _AddFooter extends StatelessWidget {
  const _AddFooter({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Material(
    child: SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: Theme.of(context).dividerColor))),
        padding: AppSpacing.gutterAll,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('session-timetable-add'),
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                label: Text(context.l10n.sessionTimetableAdd, textAlign: TextAlign.center),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// How many weeks ahead the sessions are made; a tap changes it.
class _WeeksAhead extends ConsumerWidget {
  const _WeeksAhead({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weeks = ref.watch(sessionWeeksAheadProvider(workspaceId)).value;
    if (weeks == null) return const SizedBox.shrink();
    return ListTile(
      key: const ValueKey('session-timetable-weeks'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event_repeat_outlined),
      title: Text(context.l10n.sessionTimetableWeeksAhead(weeks)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => TimetableEditor.openWeeks(context, ref, workspaceId, weeks),
    );
  }
}

class _Entries extends ConsumerWidget {
  const _Entries({required this.workspaceId, required this.board});

  final String workspaceId;

  /// Whether the classes are drawn as the week board (the desk) or the list by day.
  final bool board;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncReadBody<List<TimetableEntry>>.part(
    value: ref.watch(sessionTimetableProvider(workspaceId)),
    onRetry: () => ref.invalidate(sessionTimetableProvider(workspaceId)),
    data: (entries) => entries.isEmpty
        ? Text(context.l10n.sessionTimetableEmpty, key: const ValueKey('session-timetable-none'))
        : AsyncReadBody<List<ServiceItem>>.part(
            value: ref.watch(allServicesProvider),
            onRetry: () => ref.invalidate(allServicesProvider),
            data: (serviceList) => AsyncReadBody<List<SessionPractitioner>>.part(
              value: ref.watch(sessionPractitionersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
              onRetry: () => ref.invalidate(sessionPractitionersProvider(workspaceId)),
              data: (practitionerList) => AsyncReadBody<List<SessionRoom>>.part(
                value: ref.watch(sessionRoomsProvider(workspaceId)),
                onRetry: () => ref.invalidate(sessionRoomsProvider(workspaceId)),
                data: (roomList) {
                  final names = (
                    services: {for (final s in serviceList) s.id: s.name},
                    practitioners: {for (final p in practitionerList) p.id: p.displayName},
                    rooms: {for (final r in roomList) r.id: r.name},
                  );
                  return board
                      ? SessionTimetableBoard(workspaceId: workspaceId, entries: entries, names: names)
                      : _list(context, ref, entries, names);
                },
              ),
            ),
          ),
  );

  Widget _list(BuildContext context, WidgetRef ref, List<TimetableEntry> entries, TimetableNames names) {
    final (:services, :practitioners, :rooms) = names;
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final first = weekStartOf(format);
    final dayNames = weekdayHeaders(format);
    final active = [
      for (final e in entries)
        if (!e.retired) e,
    ];
    final retired = [
      for (final e in entries)
        if (e.retired) e,
    ];
    Widget card(TimetableEntry e) {
      final clock = businessClockFormatOf(context).wallTime(DateTime(2000, 1, 1, 0, e.startMinute));
      return Card(
        key: ValueKey('session-timetable-entry-${e.id}'),
        child: ListTile(
          key: ValueKey('session-timetable-open-${e.id}'),
          title: Text('$clock · ${services[e.serviceId] ?? ''}'),
          subtitle: Text(
            [
              timetableLeaderNames(l10n, e, practitioners),
              ?rooms[e.roomId],
              l10n.sessionTimetablePlaces(e.capacity),
            ].join(' · '),
          ),
          onTap: () => TimetableEditor.open(context, ref, workspaceId, e),
          trailing: IconButton(
            key: ValueKey('session-timetable-retire-${e.id}'),
            tooltip: e.retired ? l10n.sessionRestore : l10n.sessionRetire,
            icon: Icon(e.retired ? Icons.unarchive_outlined : Icons.archive_outlined),
            onPressed: () => TimetableEditor.setRetired(context, ref, workspaceId, e, retired: !e.retired),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // the days in the reader's order, each with its entries
        for (var i = 0; i < 7; i++)
          if (active.where((e) => e.weekday == (first - 1 + i) % 7 + 1) case final ofDay when ofDay.isNotEmpty) ...[
            Text(dayNames[i].full, style: Theme.of(context).textTheme.titleSmall),
            const FormGap.small(),
            for (final e in ofDay) card(e),
            const FormGap(),
          ],
        if (retired.isNotEmpty) ...[
          Text(l10n.sessionRetiredSection, style: Theme.of(context).textTheme.titleSmall),
          const FormGap.small(),
          for (final e in retired) card(e),
        ],
      ],
    );
  }
}

/// Today on the business's calendar, from its context; UTC's until it is read.
DateTime _today(WidgetRef ref) => businessDayOf(ref.watch(businessCalendarProvider), ref.watch(clockProvider).now());
