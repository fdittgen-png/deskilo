// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- Roster: the sessions of a day with how many came and how many are booked, mine or all of them
// (the server answers all only to those who may see every practitioner's). A tap opens the session's people.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/calendar_days.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../../workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider;
import '../domain/session_roster.dart';
import '../providers/session_roster_providers.dart';

class SessionRosterDayScreen extends ConsumerStatefulWidget {
  const SessionRosterDayScreen({super.key});

  @override
  ConsumerState<SessionRosterDayScreen> createState() =>
      _SessionRosterDayScreenState();
}

class _SessionRosterDayScreenState
    extends ConsumerState<SessionRosterDayScreen> {
  /// Days away from today: the picker moves it forward and back.
  int _offset = 0;
  bool _mine = true;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final today = ref.watch(businessDateOfProvider)(
      ref.watch(clockProvider).now(),
    );
    final day = addCalendarDays(today, _offset);
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(l10n.sessionRosterTitle),
        actions: [
          HelpDot(l10n.sessionRosterTitle, anchor: HelpAnchor.sessionRoster),
        ],
      ),
      body: workspaceId == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            key: const ValueKey('roster-previous-day'),
                            tooltip: l10n.sessionRosterPreviousDay,
                            icon: const Icon(Icons.chevron_left),
                            onPressed: () => setState(() => _offset--),
                          ),
                          Expanded(
                            child: Text(
                              format.datesAndTime(DateShape.weekdayDate, day),
                              key: const ValueKey('roster-day'),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          IconButton(
                            key: const ValueKey('roster-next-day'),
                            tooltip: l10n.sessionRosterNextDay,
                            icon: const Icon(Icons.chevron_right),
                            onPressed: () => setState(() => _offset++),
                          ),
                        ],
                      ),
                      const FormGap(),
                      SegmentedButton<bool>(
                        key: const ValueKey('roster-scope'),
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(
                            value: true,
                            label: Text(
                              l10n.sessionRosterMine,
                              key: const ValueKey('roster-scope-mine'),
                            ),
                          ),
                          ButtonSegment(
                            value: false,
                            label: Text(
                              l10n.sessionRosterAll,
                              key: const ValueKey('roster-scope-all'),
                            ),
                          ),
                        ],
                        selected: {_mine},
                        onSelectionChanged: (s) =>
                            setState(() => _mine = s.first),
                      ),
                      const FormGap(),
                      _Day(workspaceId: workspaceId, day: day, mine: _mine),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _Day extends ConsumerWidget {
  const _Day({
    required this.workspaceId,
    required this.day,
    required this.mine,
  });

  final String workspaceId;
  final DateTime day;
  final bool mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (workspaceId: workspaceId, day: day, mine: mine);
    return AsyncReadBody<List<RosterDaySession>>.part(
      value: ref.watch(rosterDayProvider(key)),
      onRetry: () => ref.invalidate(rosterDayProvider(key)),
      data: (sessions) => sessions.isEmpty
          ? Text(
              context.l10n.sessionRosterNone,
              key: const ValueKey('roster-none'),
            )
          : Column(
              children: [for (final s in sessions) _SessionTile(session: s)],
            ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session});

  final RosterDaySession session;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final where = [
      if (session.room case final room? when room.isNotEmpty) room,
      session.practitioner,
    ];
    return ListTile(
      key: ValueKey('roster-session-${session.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text('${format.time(session.startsAt)} · ${session.service}'),
      subtitle: Text(
        '${where.where((w) => w.isNotEmpty).join(' · ')}\n'
        '${l10n.sessionRosterCounts(session.attended, session.booked, session.capacity)}',
      ),
      isThreeLine: true,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(Routes.sessionRosterOf(session.id)),
    );
  }
}
