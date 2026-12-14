// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- Classes: the business's sessions of the next two weeks, how many places each has left, and what
// the person holds in each. They book a place, join the waiting list of a full class, take a place held for them, or
// cancel (told first when it is late). Every rule is the server's (1078); a refusal is worded by the sessions' refusal
// table, and an answer that never came is sent again with the same request (it is never booked twice).
//
// #4689 -- at the desk the classes are a table (day, time, class, room, teacher, places, the act), not a phone column
// stretched wide; on a phone each is a card. A teacher is named only when they agreed to be shown (1103).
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
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/edge_fade_scroll.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/presentation/widgets/session_holdings_button.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, myMemberProvider;
import '../application/session_booking_commands.dart';
import '../domain/class_filter.dart';
import '../domain/session_booking.dart';
import '../providers/session_booking_providers.dart';
import 'appointment_book_button.dart';
import 'appointment_booking_screen.dart' show AppointmentBookingScreen;
import 'session_notices_dialog.dart';

/// The booking page's address: the day to show and the session to bring forward.
const _dayParam = 'day';
const _sessionParam = 'session';

class SessionBookingScreen extends ConsumerWidget {
  const SessionBookingScreen({super.key, this.query = const {}});
  final Map<String, String> query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final memberId = ref.watch(myMemberProvider).value?.id;
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(l10n.sessionBookingTitle),
        actions: [
          IconButton(
            key: const ValueKey('session-booking-calendar'),
            icon: const Icon(Icons.calendar_today_outlined),
            tooltip: l10n.sessionBookingTitle,
            onPressed: () => context.go(Routes.calendar),
          ),
          const SessionHoldingsButton(),
          const AppointmentBookButton(), // #3637 an appointment in a practitioner's free time
          const SessionNoticesButton(), // #3639 the notices this person gets
          HelpDot(l10n.sessionBookingTitle, anchor: HelpAnchor.sessionBooking),
        ],
      ),
      body: workspaceId == null || memberId == null
          ? const SizedBox.shrink()
          : Padding(
              padding: AppSpacing.gutterAll,
              child: _Sessions(workspaceId: workspaceId, memberId: memberId, query: query),
            ),
    );
  }
}

class _Sessions extends ConsumerStatefulWidget {
  const _Sessions({required this.workspaceId, required this.memberId, required this.query});
  final Map<String, String> query;

  final String workspaceId;
  final String memberId;

  @override
  ConsumerState<_Sessions> createState() => _SessionsState();
}

class _SessionsState extends ConsumerState<_Sessions> {
  late DateTime? _day = DateTime.tryParse(widget.query[_dayParam] ?? '');
  bool _focused = true;
  String get workspaceId => widget.workspaceId;
  String get memberId => widget.memberId;

  @override
  void didUpdateWidget(_Sessions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspaceId != workspaceId || oldWidget.memberId != memberId) _day = null;
  }

  @override
  Widget build(BuildContext context) {
    final key = (workspaceId: workspaceId, memberId: memberId);
    // the table fills the page, so each read fills it too
    return AsyncReadBody<List<BookableSession>>(
      value: ref.watch(upcomingSessionsProvider(workspaceId)),
      onRetry: () => ref.invalidate(upcomingSessionsProvider(workspaceId)),
      data: (sessions) => AsyncReadBody<List<MySessionBooking>>(
        value: ref.watch(memberSessionBookingsProvider(key)),
        onRetry: () => ref.invalidate(memberSessionBookingsProvider(key)),
        data: (mine) => _table(
          context,
          sessions,
          {
            for (final b in mine)
              if (b.state != SessionBookingState.cancelled) b.sessionId: b,
          },
          // the teacher's name only labels a class: one not read names nobody
          ref.watch(sessionTeachersProvider(workspaceId)).value ?? const {}, // empty-ok: a name only labels the class
        ),
      ),
    );
  }

  /// #3634 -- the table's chips: a service, a teacher (only one named) or a level narrows the classes, each group offered
  /// when the classes carry two of it; the choices are theirs (the same ones as the class directory's).
  static List<RecordChip<BookableSession>> _chipsOf(List<BookableSession> sessions, Map<String, String> teachers) {
    String serviceKey(BookableSession s) => s.serviceId.isEmpty ? s.serviceName : s.serviceId;
    final groups = [
      ('service', classFilterChoices(sessions, (s) => (key: serviceKey(s), label: s.serviceName)), serviceKey),
      ('practitioner', classFilterChoices(sessions, (s) => (key: s.practitionerId, label: teachers[s.practitionerId] ?? '')),
          (BookableSession s) => s.practitionerId),
      ('level', classFilterChoices(sessions, (s) => (key: s.level, label: s.level)), (BookableSession s) => s.level),
    ];
    return [
      for (final (id, choices, keyOf) in groups)
        if (choices.length > 1)
          for (final c in choices) RecordChip(id: '$id-${c.key}', label: c.label, keeps: (s) => keyOf(s) == c.key),
    ];
  }

  Widget _table(
    BuildContext context,
    List<BookableSession> sessions,
    Map<String, MySessionBooking> mine,
    Map<String, String> teachers,
  ) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    DateTime dateOf(BookableSession s) => DateUtils.dateOnly(format.wall(s.startsAt));
    final focus = widget.query[_sessionParam];
    final exact = _focused && focus != null
        ? sessions.where((s) => s.id == focus || mine[s.id]?.id == focus).toList()
        : const <BookableSession>[];
    final counts = <DateTime, int>{};
    for (final s in sessions) {
      counts.update(dateOf(s), (n) => n + 1, ifAbsent: () => 1);
    }
    final days = counts.keys.toList()..sort();
    final selected = counts.containsKey(_day) ? _day : null;
    _SessionAct act(BookableSession s) =>
        _SessionAct(session: s, mine: mine[s.id], workspaceId: workspaceId, memberId: memberId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (exact.isNotEmpty)
          ActionChip(key: const ValueKey('session-booking-all'), label: Text(l10n.calendarDeskAll), onPressed: () => setState(() => _focused = false))
        else
          Text(l10n.sessionBookingSubtitle),
        if (days.length > 1 && exact.isEmpty)
          EdgeFadeScroll(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Row(
              children: [
                for (final day in <DateTime?>[null, ...days])
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                    child: ChoiceChip(
                      key: ValueKey('class-date-$day'),
                      showCheckmark: false,
                      selected: day == selected,
                      label: Text(
                        day == null ? l10n.calendarDeskAll : format.dates(DateShape.weekdayMonthDay).format(day),
                      ),
                      avatar: CircleAvatar(child: Text('${counts[day] ?? sessions.length}')),
                      onSelected: (choose) => setState(() => _day = choose ? day : null),
                    ),
                  ),
              ],
            ),
          ),
        const FormGap(),
        Expanded(
          child: RecordsTable<BookableSession>(
            tableId: 'session-booking',
            rows: exact.isNotEmpty
                ? exact
                : selected == null
                ? sessions
                : sessions.where((s) => dateOf(s) == selected).toList(),
            chips: exact.isNotEmpty ? const [] : _chipsOf(sessions, teachers),
            keyOf: (s) => s.id,
            searchText: (s) => [
              format.shortDate(s.startsAt),
              format.time(s.startsAt),
              s.serviceName,
              s.roomName,
              s.level,
              ?teachers[s.practitionerId],
            ].join(' '),
            // a class has no page of its own: its act is in its row
            onOpen: (s) => context.go(Routes.calendarSessionsOn(dateOf(s))),
            empty: Text(l10n.sessionBookingNone, key: const ValueKey('session-booking-none')),
            cardBuilder: (context, s) => _SessionTile(
              session: s,
              mine: mine[s.id],
              workspaceId: workspaceId,
              memberId: memberId,
              teacher: teachers[s.practitionerId],
            ),
            columns: [
              RecordColumn(
                id: 'day',
                label: l10n.sessionBookingColumnDay,
                flex: 3,
                hideable: false,
                sortKey: (s) => s.startsAt,
                cell: (_, s) => Text(format.shortDate(s.startsAt), key: ValueKey('session-day-${s.id}')),
              ),
              RecordColumn(
                id: 'time',
                label: l10n.sessionBookingColumnTime,
                flex: 2,
                cell: (_, s) => Text('${format.time(s.startsAt)}–${format.time(s.endsAt)}'),
              ),
              RecordColumn(
                id: 'class',
                label: l10n.sessionBookingColumnClass,
                flex: 3,
                hideable: false,
                sortKey: (s) => s.serviceName.toLowerCase(),
                cell: (_, s) =>
                    Text(s.serviceName, key: ValueKey('session-class-${s.id}'), overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'room',
                label: l10n.sessionTimetableRoom,
                flex: 3,
                shownFrom: WindowClass.expanded,
                sortKey: (s) => s.roomName.toLowerCase(),
                cell: (_, s) => Text(s.roomName, overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'teacher',
                label: l10n.sessionTimetablePractitioner,
                flex: 3,
                shownFrom: WindowClass.expanded,
                cell: (_, s) => Text(
                  teachers[s.practitionerId] ?? '',
                  key: ValueKey('session-teacher-${s.id}'),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              RecordColumn(
                id: 'places',
                label: l10n.sessionBookingColumnPlaces,
                flex: 3,
                cell: (_, s) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      act(s).status(context),
                      key: ValueKey('session-places-${s.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (s.capacity > 0)
                      LinearProgressIndicator(value: (s.taken / s.capacity).clamp(0.0, 1.0).toDouble()),
                  ],
                ),
              ),
              RecordColumn(id: 'act', label: '', flex: 3, hideable: false, cell: (_, s) => act(s)),
            ],
          ),
        ),
      ],
    );
  }
}

/// A class as a card on a phone: what, when, where and with whom, where it stands for the person, and the act.
class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.session,
    required this.mine,
    required this.workspaceId,
    required this.memberId,
    this.teacher,
  });

  final BookableSession session;
  final MySessionBooking? mine;
  final String workspaceId;
  final String memberId;
  final String? teacher;

  @override
  Widget build(BuildContext context) {
    final format = businessClockFormatOf(context);
    final act = _SessionAct(session: session, mine: mine, workspaceId: workspaceId, memberId: memberId);
    final where = [session.roomName, ?teacher].where((p) => p.isNotEmpty).join(' · ');
    // the act under the words: a wide one (leave the waiting list) never squeezes them
    return Column(
      key: ValueKey('session-${session.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(session.serviceName),
          subtitle: Text(
            [
              format.datesAndTime(DateShape.weekdayDate, session.startsAt),
              if (where.isNotEmpty) where,
              act.status(context),
            ].join('\n'),
          ),
          isThreeLine: true,
        ),
        Align(alignment: AlignmentDirectional.centerEnd, child: act),
      ],
    );
  }
}

/// What the person may do with a class -- book it, join its list, take the place held for them, cancel or leave the
/// list -- and the words for where it stands.
class _SessionAct extends ConsumerWidget {
  const _SessionAct({required this.session, required this.mine, required this.workspaceId, required this.memberId});

  final BookableSession session;
  final MySessionBooking? mine;
  final String workspaceId;
  final String memberId;

  /// Where the class stands for the person: in, waiting, a place held, the places left, or full.
  String status(BuildContext context) {
    final l10n = context.l10n;
    final booking = mine;
    return switch (booking?.state) {
      SessionBookingState.booked || SessionBookingState.held => l10n.sessionBookingYouAreIn,
      SessionBookingState.waiting => sessionWaitingText(l10n, booking?.waitingPosition),
      SessionBookingState.offered => l10n.sessionBookingHeldForYou(
        businessClockFormatOf(context).time(booking?.offeredUntil ?? session.startsAt),
      ),
      _ =>
        session.placesLeft > 0
            ? l10n.sessionBookingPlacesLeft(session.placesLeft)
            : l10n.sessionBookingFull(session.waiting),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final booking = mine;
    final cancel = TextButton(
      key: ValueKey('session-cancel-${session.id}'),
      onPressed: booking == null ? null : () => _cancel(context, ref, booking),
      child: Text(
        booking?.state == SessionBookingState.waiting ? l10n.sessionBookingLeaveList : l10n.sessionBookingCancel,
      ),
    );
    return switch (booking?.state) {
      // #3637 -- an appointment is moved to another free time while its free cancellation lasts
      SessionBookingState.booked when session.appointment && !booking!.lateAt(ref.watch(clockProvider).now()) => Wrap(
        children: [
          TextButton(
            key: ValueKey('session-move-${session.id}'),
            onPressed: () => context.push(
              Uri(path: Routes.sessionAppointment, queryParameters: {
                AppointmentBookingScreen.moveQuery: booking.id,
                AppointmentBookingScreen.serviceQuery: session.serviceId,
              })
                  .toString(),
            ),
            child: Text(l10n.appointmentMove),
          ),
          cancel,
        ],
      ),
      SessionBookingState.booked || SessionBookingState.held || SessionBookingState.waiting => cancel,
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
    };
  }

  Future<void> _book(BuildContext context, WidgetRef ref) => _run(
    context,
    ref,
    () => ref.read(sessionBookingCommandsProvider).book(workspaceId, sessionId: session.id, memberId: memberId),
  );

  Future<void> _cancel(BuildContext context, WidgetRef ref, MySessionBooking booking) async {
    final l10n = context.l10n;
    if (booking.lateAt(ref.read(clockProvider).now())) {
      final go = await showAppDialog<bool>(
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
          SessionBookingState.waiting => sessionWaitingText(l10n, answer.waitingPosition, joined: true),
          SessionBookingState.cancelled =>
            answer.late ? l10n.sessionBookingCancelledLate : l10n.sessionBookingCancelled,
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

/// #4804 -- where a person stands on a waiting list: their number when it is known, never "number 0"; [joined] the
/// sentence said as they join it.
@visibleForTesting
String sessionWaitingText(AppLocalizations l10n, int? position, {bool joined = false}) => switch (position) {
  final int at when at > 0 => joined ? l10n.sessionBookingJoined(at) : l10n.sessionBookingWaitingAt(at),
  _ => joined ? l10n.sessionBookingJoinedUnnumbered : l10n.sessionBookingWaitingUnnumbered,
};
