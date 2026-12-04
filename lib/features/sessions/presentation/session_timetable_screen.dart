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
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_back_button.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../money/domain/service_item.dart';
import '../../money/providers/money_providers.dart' show allServicesProvider;
import '../../workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider;
import '../domain/session_resources.dart';
import '../domain/session_timetable.dart';
import '../providers/session_providers.dart';
import 'session_timetable_editor.dart';

class SessionTimetableScreen extends ConsumerWidget {
  const SessionTimetableScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: AppBar(
        leading: PageBackButton.fallback(context),
        title: PageTitle(l10n.sessionTimetableTitle),
        actions: [
          HelpDot(
            l10n.sessionTimetableTitle,
            anchor: HelpAnchor.sessionTimetable,
          ),
        ],
      ),
      floatingActionButton: workspace == null
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('session-timetable-add'),
              onPressed: () =>
                  TimetableEditor.open(context, ref, workspace.id, null),
              icon: const Icon(Icons.add),
              label: Text(l10n.sessionTimetableAdd),
            ),
      body: workspace == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: Center(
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
                      AsyncReadBody<List<TimetableEntry>>.part(
                        value: ref.watch(
                          sessionTimetableProvider(workspace.id),
                        ),
                        onRetry: () => ref.invalidate(
                          sessionTimetableProvider(workspace.id),
                        ),
                        data: (entries) => _Entries(
                          workspaceId: workspace.id,
                          entries: entries,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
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
  const _Entries({required this.workspaceId, required this.entries});

  final String workspaceId;
  final List<TimetableEntry> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (entries.isEmpty) {
      return Text(
        l10n.sessionTimetableEmpty,
        key: const ValueKey('session-timetable-none'),
      );
    }
    return AsyncReadBody<List<ServiceItem>>.part(
      value: ref.watch(allServicesProvider),
      onRetry: () => ref.invalidate(allServicesProvider),
      data: (serviceList) => AsyncReadBody<List<SessionPractitioner>>.part(
        value: ref.watch(sessionPractitionersProvider(workspaceId)),
        onRetry: () =>
            ref.invalidate(sessionPractitionersProvider(workspaceId)),
        data: (practitionerList) => AsyncReadBody<List<SessionRoom>>.part(
          value: ref.watch(sessionRoomsProvider(workspaceId)),
          onRetry: () => ref.invalidate(sessionRoomsProvider(workspaceId)),
          data: (roomList) => _list(
            context,
            ref,
            {for (final s in serviceList) s.id: s.name},
            {for (final p in practitionerList) p.id: p.displayName},
            {for (final r in roomList) r.id: r.name},
          ),
        ),
      ),
    );
  }

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    Map<String, String> services,
    Map<String, String> practitioners,
    Map<String, String> rooms,
  ) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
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
      final clock = material.formatTimeOfDay(
        TimeOfDay(hour: e.startMinute ~/ 60, minute: e.startMinute % 60),
      );
      return Card(
        key: ValueKey('session-timetable-entry-${e.id}'),
        child: ListTile(
          key: ValueKey('session-timetable-open-${e.id}'),
          title: Text('$clock · ${services[e.serviceId] ?? ''}'),
          subtitle: Text(
            [
              practitioners[e.practitionerId] ?? '',
              ?rooms[e.roomId],
              l10n.sessionTimetablePlaces(e.capacity),
            ].join(' · '),
          ),
          onTap: () => TimetableEditor.open(context, ref, workspaceId, e),
          trailing: IconButton(
            key: ValueKey('session-timetable-retire-${e.id}'),
            tooltip: e.retired ? l10n.sessionRestore : l10n.sessionRetire,
            icon: Icon(
              e.retired ? Icons.unarchive_outlined : Icons.archive_outlined,
            ),
            onPressed: () => TimetableEditor.setRetired(
              context,
              ref,
              workspaceId,
              e,
              retired: !e.retired,
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // the days in the reader's order, each with its entries
        for (var i = 0; i < 7; i++)
          if (active.where((e) => e.weekday == (first - 1 + i) % 7 + 1)
              case final ofDay when ofDay.isNotEmpty) ...[
            Text(
              dayNames[i].full,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const FormGap.small(),
            for (final e in ofDay) card(e),
            const FormGap(),
          ],
        if (retired.isNotEmpty) ...[
          Text(
            l10n.sessionRetiredSection,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const FormGap.small(),
          for (final e in retired) card(e),
        ],
      ],
    );
  }
}
