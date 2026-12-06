// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- Classes: the business's sessions of the next two weeks, how many places each has left, and what
// the person holds in each. They book a place, join the waiting list of a full class, take a place held for them, or
// cancel (told first when it is late). Every rule is the server's (1078); a refusal is worded by the sessions' refusal
// table, and an answer that never came is sent again with the same request (it is never booked twice).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../money/presentation/widgets/session_holdings_button.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, myMemberProvider;
import '../application/session_booking_commands.dart';
import '../domain/session_booking.dart';
import '../providers/session_booking_providers.dart';

class SessionBookingScreen extends ConsumerWidget {
  const SessionBookingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final memberId = ref.watch(myMemberProvider).value?.id;
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(l10n.sessionBookingTitle),
        actions: [const SessionHoldingsButton(), HelpDot(l10n.sessionBookingTitle, anchor: HelpAnchor.sessionBooking)],
      ),
      body: workspaceId == null || memberId == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
                  child: _Sessions(workspaceId: workspaceId, memberId: memberId),
                ),
              ),
            ),
    );
  }
}

class _Sessions extends ConsumerWidget {
  const _Sessions({required this.workspaceId, required this.memberId});

  final String workspaceId;
  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (workspaceId: workspaceId, memberId: memberId);
    return AsyncReadBody<List<BookableSession>>.part(
      value: ref.watch(upcomingSessionsProvider(workspaceId)),
      onRetry: () => ref.invalidate(upcomingSessionsProvider(workspaceId)),
      data: (sessions) => AsyncReadBody<List<MySessionBooking>>.part(
        value: ref.watch(memberSessionBookingsProvider(key)),
        onRetry: () => ref.invalidate(memberSessionBookingsProvider(key)),
        data: (mine) => sessions.isEmpty
            ? Text(context.l10n.sessionBookingNone)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(context.l10n.sessionBookingSubtitle),
                  const FormGap(),
                  for (final s in sessions)
                    _SessionTile(
                      session: s,
                      mine: mine.where((b) => b.sessionId == s.id && b.state != SessionBookingState.cancelled).firstOrNull,
                      workspaceId: workspaceId,
                      memberId: memberId,
                    ),
                ],
              ),
      ),
    );
  }
}

class _SessionTile extends ConsumerWidget {
  const _SessionTile({required this.session, required this.mine, required this.workspaceId, required this.memberId});

  final BookableSession session;
  final MySessionBooking? mine;
  final String workspaceId;
  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final when = format.datesAndTime(DateShape.weekdayDate, session.startsAt);
    final booking = mine;
    final status = switch (booking?.state) {
      SessionBookingState.booked || SessionBookingState.held => l10n.sessionBookingYouAreIn,
      SessionBookingState.waiting => l10n.sessionBookingWaitingAt(booking?.waitingPosition ?? 0),
      SessionBookingState.offered => l10n.sessionBookingHeldForYou(
        format.time(booking?.offeredUntil ?? session.startsAt),
      ),
      _ => session.placesLeft > 0
          ? l10n.sessionBookingPlacesLeft(session.placesLeft)
          : l10n.sessionBookingFull(session.waiting),
    };
    return ListTile(
      key: ValueKey('session-${session.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(session.serviceName),
      subtitle: Text('$when\n$status'),
      isThreeLine: true,
      trailing: switch (booking?.state) {
        SessionBookingState.booked || SessionBookingState.held || SessionBookingState.waiting => TextButton(
          key: ValueKey('session-cancel-${session.id}'),
          onPressed: () => _cancel(context, ref, booking!),
          child: Text(booking?.state == SessionBookingState.waiting ? l10n.sessionBookingLeaveList : l10n.sessionBookingCancel),
        ),
        SessionBookingState.offered => FilledButton(
          key: ValueKey('session-take-${session.id}'),
          onPressed: () => _book(context, ref),
          child: Text(l10n.sessionBookingTakePlace),
        ),
        _ => FilledButton.tonal(
          key: ValueKey('session-book-${session.id}'),
          onPressed: () => _book(context, ref),
          child: Text(session.placesLeft > 0 ? l10n.sessionBookingBook : l10n.sessionBookingJoinList),
        ),
      },
    );
  }

  Future<void> _book(BuildContext context, WidgetRef ref) => _run(
    context,
    ref,
    () => ref.read(sessionBookingCommandsProvider).book(workspaceId, sessionId: session.id, memberId: memberId),
  );

  Future<void> _cancel(BuildContext context, WidgetRef ref, MySessionBooking booking) async {
    final l10n = context.l10n;
    if (booking.lateAt(ref.read(clockProvider).now())) {
      final go = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.sessionBookingLateTitle),
          content: Text(l10n.sessionBookingLateBody),
          actions: [
            TextButton(
              key: const ValueKey('session-cancel-keep'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.sessionBookingKeep),
            ),
            FilledButton(
              key: const ValueKey('session-cancel-late'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.sessionBookingCancel),
            ),
          ],
        ),
      );
      if (go != true || !context.mounted) return;
    }
    await _run(context, ref, () => ref.read(sessionBookingCommandsProvider).cancel(workspaceId, bookingId: booking.id));
  }

  Future<void> _run(BuildContext context, WidgetRef ref, Future<SessionCommandOutcome> Function() send) async {
    final l10n = context.l10n;
    final outcome = await send();
    if (!context.mounted) return;
    switch (outcome) {
      case SessionCommandDone(:final answer):
        ref
          ..invalidate(upcomingSessionsProvider(workspaceId))
          ..invalidate(memberSessionBookingsProvider((workspaceId: workspaceId, memberId: memberId)));
        AppSnack.success(context, switch (answer.state) {
          SessionBookingState.waiting => l10n.sessionBookingJoined(answer.waitingPosition ?? 0),
          SessionBookingState.cancelled => answer.late ? l10n.sessionBookingCancelledLate : l10n.sessionBookingCancelled,
          _ => l10n.sessionBookingBooked,
        });
      case SessionCommandRefused(:final error):
        AppSnack.error(context, knownRefusalText(l10n, error) ?? l10n.sessionBookingFailed);
      case SessionCommandLost():
        AppSnack.error(
          context,
          l10n.sessionBookingLost,
          action: SnackBarAction(
            key: const ValueKey('session-send-again'),
            label: l10n.sessionBookingSendAgain,
            onPressed: () => _run(context, ref, send),
          ),
        );
    }
  }
}
