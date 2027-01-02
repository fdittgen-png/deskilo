// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- one session's people: who is booked, who came, and the three things staff do: check a person in,
// mark them as not come (after the start), bring a no-show back. Every rule is the server's (1097); a refusal is worded by
// the sessions' refusal table, and an answer that never came is sent again with the same request (nobody acts twice).
// Once the attendance is closed the page says so, and a person left as not come can only be reported as checked in late:
// a request validators decide (1178), the place unchanged until they do. A client is added from here: booked, and
// checked in as well once the check-in is open. #5254 -- a command whose answer was lost waits on the device: its place
// says "not sent yet" (and offers nothing else until it is sent), and a check-in delivered after the close says "needs
// review" until someone has seen it. #5253 -- the session's logistical note stands above its people. A booked place
// still to come may be cancelled for the business by whoever manages the bookings or the services. The session's way to
// join and its requests waiting for a decision stand under the note. Who waits for a place stands below the people, and the
// courses given up and still owed below them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/providers/activity_words_provider.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider, myPermissionsProvider;
import '../application/session_roster_commands.dart';
import '../domain/roster_outbox.dart';
import '../domain/session_roster.dart';
import '../providers/session_roster_providers.dart';
import 'business_cancel_sheet.dart';
import 'roster_command_notice.dart';
import 'roster_course_owed.dart';
import 'roster_place_payment.dart';
import 'roster_waiting_list.dart';
import 'session_add_client_sheet.dart';
import 'session_join_requests_panel.dart';
import 'session_leader_words.dart';
import 'session_note_card.dart';
import 'session_roster_words.dart';

class SessionRosterScreen extends ConsumerWidget {
  const SessionRosterScreen({required this.sessionId, super.key});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.sessionRosterTitle,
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
      value: ref.watch(sessionRosterProvider(key)).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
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
    final permissions = ref.watch(myPermissionsProvider);
    final mayCheckIn = permissions.contains(WorkspacePermission.checkInSessions);
    // who manages the bookings or the services cancels for the business; the server decides it again from the caller
    final mayCancel = permissions.contains(WorkspacePermission.manageReservations) ||
        permissions.contains(WorkspacePermission.manageServices);
    final started = !ref.watch(clockProvider).now().isBefore(roster.startsAt);
    final key = (workspaceId: workspaceId, sessionId: roster.sessionId);
    final queued = {
      // what waits on the device only adds marks; unread, the roster stands as the server says
      for (final e
          in ref.watch(rosterOutboxEntriesProvider(key)).value ?? const <RosterOutboxEntry>[]) // empty-ok: marks only
        e.bookingId: e,
    };
    final unsent = queued.values.where((e) => e.mark == RosterOutboxMark.unsent).length;
    // the roster is told the service by its name alone
    final activity = ref.watch(serviceActivityWordsProvider(workspaceId)).named(roster.service);
    final where = sessionWhereAndWho(
      l10n,
      room: roster.room,
      leaders: roster.leaders,
      practitioner: roster.practitioner,
      activity: activity,
    );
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
          '$where',
        ),
        if (roster.closed) ...[
          const FormGap(),
          Text(
            l10n.sessionRosterClosedNote,
            key: const ValueKey('roster-closed'),
          ),
        ],
        // #5253 -- the session's logistical note, for whoever may see it
        SessionNoteCard(workspaceId: workspaceId, sessionId: roster.sessionId),
        // how the session is joined, and its requests waiting for a decision
        SessionJoinModeControl(workspaceId: workspaceId, sessionId: roster.sessionId),
        SessionJoinRequestsPanel(workspaceId: workspaceId, sessionId: roster.sessionId),
        const FormGap(),
        Text(
          lexiconText(
            context,
            key: 'sessionRosterParticipants',
            fallback: l10n.sessionRosterParticipants,
            activity: activity,
          ),
          key: const ValueKey('roster-participants'),
          style: theme.textTheme.titleMedium,
        ),
        RosterOpenTotal(roster: roster),
        const SizedBox(height: AppSpacing.sm),
        // #5254 -- what waits on the device, and sending it now (the roster's read delivers it)
        if (unsent > 0)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            children: [
              Text(l10n.sessionRosterNotSentCount(unsent), key: const ValueKey('roster-unsent')),
              TextButton(
                key: const ValueKey('roster-send-queued'),
                onPressed: () => ref.invalidate(sessionRosterProvider(key)),
                child: Text(l10n.sessionRosterSendAgain),
              ),
            ],
          ),
        // a client added to the class: booked, and checked in as well once the check-in is open
        if (!roster.closed && (mayCheckIn || mayCancel && !started))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('roster-add-client'),
              icon: const Icon(Icons.person_add_alt_outlined),
              label: Text(l10n.sessionAddClientAction),
              onPressed: () => showAddClientSheet(
                context,
                workspaceId: workspaceId,
                sessionId: roster.sessionId,
                heldFor: roster.heldFor,
              ),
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
              cancels: mayCancel && !roster.closed && !started,
              started: started,
              sessionId: roster.sessionId,
              queued: queued[p.bookingId],
            ),
        RosterWaitingList(roster: roster),
        RosterCourseOwed(roster: roster, workspaceId: workspaceId),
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
    required this.cancels,
    required this.started,
    required this.sessionId,
    this.queued,
  });

  final RosterPlace place;
  final String sessionId;

  /// #5254 -- this place's command kept on the device, if any.
  final RosterOutboxEntry? queued;
  final String workspaceId;

  /// The person may act and the attendance is open.
  final bool acts;

  /// The person may act and the attendance is closed: a no-show can be reported as checked in late.
  final bool reportsLate;

  /// The person may cancel a booked place for the business: the session is still to come and its attendance open.
  final bool cancels;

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
    final waits = queued?.mark == RosterOutboxMark.unsent;
    return Card(
      key: ValueKey('roster-place-${place.bookingId}'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(place.person, style: Theme.of(context).textTheme.titleSmall),
            Text(status, key: ValueKey('roster-state-${place.bookingId}')),
            RosterPlacePayment(place: place, workspaceId: workspaceId),
            if (queued case final q?) _QueuedNote(entry: q, workspaceId: workspaceId),
            if (acts &&
                !waits &&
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
                      child: _forPerson(l10n.sessionRosterCheckIn),
                    ),
                  if (state.canMarkAbsent)
                    TextButton(
                      key: ValueKey('roster-absent-${place.bookingId}'),
                      onPressed: started
                          ? () => _mark(context, ref, came: false)
                          : null,
                      child: _forPerson(l10n.sessionRosterDidNotCome),
                    ),
                  if (state == RosterPlaceState.noShow)
                    TextButton(
                      key: ValueKey('roster-undo-${place.bookingId}'),
                      onPressed: () => _mark(context, ref, came: true),
                      child: _forPerson(l10n.sessionRosterUndo),
                    ),
                ],
              ),
            ],
            if (cancels && !waits && (state == RosterPlaceState.booked || state == RosterPlaceState.held))
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: ValueKey('roster-business-cancel-${place.bookingId}'),
                  onPressed: () => BusinessCancelSheet.open(context, ref, workspaceId: workspaceId, place: place),
                  child: _forPerson(l10n.sessionBusinessCancelAction),
                ),
              ),
            if (reportsLate && !waits && state == RosterPlaceState.noShow) ...[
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
                  child: _forPerson(l10n.sessionRosterReportLate),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The words of a button; a screen reader also says whose it is, as the same button stands in every row.
  Widget _forPerson(String action) => Text(action, semanticsLabel: '$action, ${place.person}');

  Future<void> _checkIn(BuildContext context, WidgetRef ref) => _run(
    context,
    ref,
    () => ref
        .read(sessionRosterCommandsProvider)
        .checkIn(workspaceId, bookingId: place.bookingId, sessionId: sessionId),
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
        .markAttendance(workspaceId, bookingId: place.bookingId, came: came, sessionId: sessionId),
    (l10n) => came
        ? l10n.sessionRosterBookedAgain(place.person)
        : l10n.sessionRosterMarkedAbsent(place.person),
  );

  /// Sends [send] and says how it ended.
  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<RosterCommandOutcome> Function() send,
    String Function(AppLocalizations l10n) done,
  ) => runRosterCommand(
    context,
    ProviderScope.containerOf(context, listen: false),
    person: place.person,
    send: send,
    done: done,
  );
}

/// #5254 -- a place's command kept on the device: not sent yet, or delivered after the close and waiting for a decision
/// (seen, the note goes).
class _QueuedNote extends ConsumerWidget {
  const _QueuedNote({required this.entry, required this.workspaceId});

  final RosterOutboxEntry entry;
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = entry.bookingId;
    if (entry.mark == RosterOutboxMark.unsent) {
      return Text(l10n.sessionRosterNotSent, key: ValueKey('roster-not-sent-$id'));
    }
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      children: [
        Text(l10n.sessionRosterNeedsReview, key: ValueKey('roster-needs-review-$id')),
        TextButton(
          key: ValueKey('roster-review-seen-$id'),
          onPressed: () async {
            final owner = ref.read(rosterOutboxOwnerProvider)(workspaceId);
            if (owner == null) return;
            await ref.read(rosterOutboxProvider).dismiss(owner, entry.requestId);
            ref.invalidate(rosterOutboxEntriesProvider);
          },
          child: Text(l10n.commonOk),
        ),
      ],
    );
  }
}
