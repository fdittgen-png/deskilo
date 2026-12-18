// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- one session's people: who is booked, who came, and the three things staff do: check a person in,
// mark them as not come (after the start), bring a no-show back. Every rule is the server's (1097); a refusal is worded by
// the sessions' refusal table, and an answer that never came is sent again with the same request (nobody acts twice).
// Once the attendance is closed the page says so, and a person left as not come can only be reported as checked in late:
// a request validators decide (1178), the place unchanged until they do. #3635 (1198) -- and someone who walks in is added
// from here: booked and checked in in one step.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider, myPermissionsProvider;
import '../application/session_roster_commands.dart';
import '../domain/session_roster.dart';
import '../providers/session_roster_providers.dart';
import 'session_roster_words.dart';
import 'session_walk_in_sheet.dart';

class SessionRosterScreen extends ConsumerWidget {
  const SessionRosterScreen({required this.sessionId, super.key});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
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
                  child: SessionRosterView(
                    workspaceId: workspaceId,
                    sessionId: sessionId,
                  ),
                ),
              ),
            ),
    );
  }
}

/// One session's people and what staff do with them: the page's body, and the pane beside the day's classes at the desk.
class SessionRosterView extends ConsumerWidget {
  const SessionRosterView({
    required this.workspaceId,
    required this.sessionId,
    super.key,
  });

  final String workspaceId;
  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (workspaceId: workspaceId, sessionId: sessionId);
    return AsyncReadBody<SessionRoster>.part(
      value: ref.watch(sessionRosterProvider(key)),
      onRetry: () => ref.invalidate(sessionRosterProvider(key)),
      data: (roster) => _Places(roster: roster, workspaceId: workspaceId),
    );
  }
}

class _Places extends ConsumerWidget {
  const _Places({required this.roster, required this.workspaceId});

  final SessionRoster roster;
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final theme = Theme.of(context);
    final mayCheckIn = ref
        .watch(myPermissionsProvider)
        .contains(WorkspacePermission.checkInSessions);
    final started = !ref.watch(clockProvider).now().isBefore(roster.startsAt);
    final where = [
      if (roster.room case final room? when room.isNotEmpty) room,
      roster.practitioner,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          roster.service,
          key: const ValueKey('roster-service'),
          style: theme.textTheme.titleLarge,
        ),
        Text(
          // #4691 -- the day once, then the times: the start is not said twice.
          '${format.dates(DateShape.weekdayDate).format(format.wall(roster.startsAt))} · '
          '${format.time(roster.startsAt)}–${format.time(roster.endsAt)}\n'
          '${where.where((w) => w.isNotEmpty).join(' · ')}',
        ),
        if (roster.closed) ...[
          const FormGap(),
          Text(
            l10n.sessionRosterClosedNote,
            key: const ValueKey('roster-closed'),
          ),
        ],
        const FormGap(),
        Text(
          lexiconText(
            context,
            key: 'sessionRosterParticipants',
            fallback: l10n.sessionRosterParticipants,
          ),
          key: const ValueKey('roster-participants'),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        // #3635 -- someone who walks in: booked and checked in in one step, while the attendance is open
        if (mayCheckIn && !roster.closed)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('roster-walk-in'),
              icon: const Icon(Icons.person_add_alt_outlined),
              label: Text(l10n.sessionWalkInAction),
              onPressed: () => showWalkInSheet(context, workspaceId: workspaceId, sessionId: roster.sessionId),
            ),
          ),
        if (roster.places.isEmpty)
          Text(
            l10n.sessionRosterPeopleNone,
            key: const ValueKey('roster-people-none'),
          )
        else
          for (final p in roster.places)
            _PlaceTile(
              place: p,
              workspaceId: workspaceId,
              acts: mayCheckIn && !roster.closed,
              reportsLate: mayCheckIn && roster.closed,
              started: started,
            ),
      ],
    );
  }
}

class _PlaceTile extends ConsumerWidget {
  const _PlaceTile({
    required this.place,
    required this.workspaceId,
    required this.acts,
    required this.reportsLate,
    required this.started,
  });

  final RosterPlace place;
  final String workspaceId;

  /// The person may act and the attendance is open.
  final bool acts;

  /// The person may act and the attendance is closed: a no-show can be reported as checked in late.
  final bool reportsLate;

  /// The session has started: only then is anyone marked as not come.
  final bool started;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final state = place.state;
    final at = place.checkedInAt;
    final status = state == RosterPlaceState.attended && at != null
        ? [
            l10n.sessionRosterCameAt(format.time(at)),
            ?rosterViaWords(l10n, place.path),
          ].join(' · ')
        : rosterStateWords(l10n, state);
    return Card(
      key: ValueKey('roster-place-${place.bookingId}'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(place.person, style: Theme.of(context).textTheme.titleSmall),
            Text(status, key: ValueKey('roster-state-${place.bookingId}')),
            if (acts &&
                (state.canCheckIn ||
                    state.canMarkAbsent ||
                    state == RosterPlaceState.noShow)) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  if (state.canCheckIn)
                    FilledButton.tonal(
                      key: ValueKey('roster-checkin-${place.bookingId}'),
                      onPressed: () => _checkIn(context, ref),
                      child: Text(l10n.sessionRosterCheckIn),
                    ),
                  if (state.canMarkAbsent)
                    TextButton(
                      key: ValueKey('roster-absent-${place.bookingId}'),
                      onPressed: started
                          ? () => _mark(context, ref, came: false)
                          : null,
                      child: Text(l10n.sessionRosterDidNotCome),
                    ),
                  if (state == RosterPlaceState.noShow)
                    TextButton(
                      key: ValueKey('roster-undo-${place.bookingId}'),
                      onPressed: () => _mark(context, ref, came: true),
                      child: Text(l10n.sessionRosterUndo),
                    ),
                ],
              ),
            ],
            if (reportsLate && state == RosterPlaceState.noShow) ...[
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: ValueKey('roster-late-${place.bookingId}'),
                  onPressed: () => _run(
                    context,
                    ref,
                    () => ref
                        .read(sessionRosterCommandsProvider)
                        .reportLateCheckIn(workspaceId, bookingId: place.bookingId),
                    (l10n) => l10n.sessionRosterLateSent(place.person),
                  ),
                  child: Text(l10n.sessionRosterReportLate),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _checkIn(BuildContext context, WidgetRef ref) => _run(
    context,
    ref,
    () => ref
        .read(sessionRosterCommandsProvider)
        .checkIn(workspaceId, bookingId: place.bookingId),
    (l10n) => l10n.sessionRosterCheckedIn(place.person),
  );

  Future<void> _mark(
    BuildContext context,
    WidgetRef ref, {
    required bool came,
  }) => _run(
    context,
    ref,
    () => ref
        .read(sessionRosterCommandsProvider)
        .markAttendance(workspaceId, bookingId: place.bookingId, came: came),
    (l10n) => came
        ? l10n.sessionRosterBookedAgain(place.person)
        : l10n.sessionRosterMarkedAbsent(place.person),
  );

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<RosterCommandOutcome> Function() send,
    String Function(AppLocalizations l10n) done,
  ) async {
    final l10n = context.l10n;
    final outcome = await send();
    if (!context.mounted) return;
    switch (outcome) {
      case RosterCommandDone():
        ref
          ..invalidate(sessionRosterProvider)
          ..invalidate(rosterDayProvider);
        AppSnack.success(context, done(l10n));
      case RosterCommandRefused(:final error):
        // a refusal may mean the roster moved (the attendance closed meanwhile): read it again
        ref.invalidate(sessionRosterProvider);
        AppSnack.error(
          context,
          knownRefusalText(l10n, error) ?? l10n.sessionRosterFailed,
        );
      case RosterCommandLost():
        AppSnack.error(
          context,
          l10n.sessionRosterLost,
          action: SnackBarAction(
            key: const ValueKey('roster-send-again'),
            label: l10n.sessionRosterSendAgain,
            onPressed: () => _run(context, ref, send, done),
          ),
        );
    }
  }
}
