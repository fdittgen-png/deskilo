// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- what a person may do with a class on Classes: book it, join its waiting list, take a place held
// for them, cancel or leave the list; and the words for where it stands. Every rule is the server's (1078); a refusal is
// worded by the sessions' refusal table, and an answer that never came is sent again with the same request.
//
// #4816 -- the places a class has left stay said after the person booked (their own place is a line of its own), and a
// booking is cancelled, or the list left, only once the person confirmed it.
//
// #4951 -- each act names its class to a screen reader (the class, its day and time, its room and teacher) while the
// button keeps its short word, and keyboard focus comes back to the class's act once its answer is shown.
//
// A class joined on request is asked for instead of booked; while the request waits the class says so and offers to
// withdraw it (session_join_request_acts.dart).
//
// A session of a course is booked, or asked for, with its course (session_course_sheet.dart); a person who is in the course
// may still give up one date of it, which changes no amount.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/session_booking_commands.dart';
import '../application/session_refusal_reads.dart' show courseToBookOf;
import '../domain/session_booking.dart';
import '../domain/session_join_requests.dart';
import '../providers/class_price_providers.dart' show classPricesProvider;
import '../providers/session_booking_providers.dart';
import 'appointment_booking_screen.dart' show AppointmentBookingScreen;
import 'class_unpaid_booking.dart';
import 'roster_refusal_text.dart';
import 'session_course_refusal_words.dart';
import 'session_course_sheet.dart';
import 'session_course_strip.dart' show joinedCourseOf;
import 'session_join_request_acts.dart';

/// The class [session] in words a screen reader says with each act: its name, day, time, room and [teacher], who leads it.
String sessionSpokenName(AppFormat format, BookableSession session, String? teacher) => [
  session.serviceName,
  format.dates(DateShape.weekdayDate).format(format.wall(session.startsAt)),
  '${format.time(session.startsAt)}–${format.time(session.endsAt)}',
  session.roomName,
  ?teacher,
].where((part) => part.isNotEmpty).join(', ');

/// The places [session] has left, or that it is full (with how many wait): said whatever the person holds in it.
String sessionPlacesText(AppLocalizations l10n, BookableSession session) => session.placesLeft > 0
    ? l10n.sessionBookingPlacesLeft(session.placesLeft)
    : l10n.sessionBookingFull(session.waiting);

/// Where the class stands for the person who holds [mine]: in, waiting, a place held; without a place, where their
/// latest [request] stands; null when there is nothing to say.
String? sessionMineText(BuildContext context, BookableSession session, MySessionBooking? mine, {JoinRequest? request}) {
  final l10n = context.l10n;
  return switch (mine?.state) {
    SessionBookingState.booked || SessionBookingState.held => l10n.sessionBookingYouAreIn,
    SessionBookingState.waiting => sessionWaitingText(l10n, mine?.waitingPosition),
    SessionBookingState.offered => l10n.sessionBookingHeldForYou(
      businessClockFormatOf(context).time(mine?.offeredUntil ?? session.startsAt),
    ),
    _ => joinRequestText(l10n, request),
  };
}

/// What the person may do with a class, by what they hold in it.
enum SessionActKind {
  book,
  joinList,
  takePlace,
  cancel,
  leaveList,

  /// A session of a course: its course is booked whole, or asked for where it is joined on request.
  bookCourse,
  askCourse,

  /// A class joined on request: a request is sent; while it waits, it is withdrawn.
  ask,
  withdraw;

  /// The act of [session] for the person who holds [mine] in it: where the class is joined on request ([onRequest]) and
  /// they hold no place, the request they may send or the waiting [request] they may withdraw.
  static SessionActKind of(BookableSession session, MySessionBooking? mine,
      {bool onRequest = false, JoinRequest? request}) => switch (mine?.state) {
    SessionBookingState.booked || SessionBookingState.held => cancel,
    SessionBookingState.waiting => leaveList,
    SessionBookingState.offered => takePlace,
    _ when request?.waits ?? false => withdraw,
    _ when session.courseSeriesId != null => onRequest ? askCourse : bookCourse,
    _ when onRequest => ask,
    _ => session.placesLeft > 0 ? book : joinList,
  };

  /// The act's short word, on its button and in its row's menu.
  String word(AppLocalizations l10n) => switch (this) {
    book => l10n.sessionBookingBook,
    joinList => l10n.sessionBookingJoinList,
    takePlace => l10n.sessionBookingTakePlace,
    cancel => l10n.sessionBookingCancel,
    leaveList => l10n.sessionBookingLeaveList,
    bookCourse => l10n.courseBook,
    askCourse => l10n.courseAsk,
    ask => l10n.sessionRequestAsk,
    withdraw => l10n.sessionRequestWithdraw,
  };

  /// Whether the act gives up what the person holds (a place, a turn on the list, a request): asked first, said as
  /// destructive.
  bool get givesUp => this == cancel || this == leaveList || this == withdraw;

  /// The act's id in its row's menu, as in its button's key `session-<id>-<session id>` (book and joinList share `book`,
  /// cancel and leaveList `cancel`).
  String get keyPart => switch (this) {
    book || joinList => 'book',
    takePlace => 'take',
    cancel || leaveList => 'cancel',
    bookCourse || askCourse => 'course',
    ask => 'ask',
    withdraw => 'withdraw',
  };
}

/// The acts on the classes of [workspaceId] for [memberId], run from a class's button or from its row's menu at the desk
/// (#4951: the desk table's rows take no focus of their own, so the keyboard reaches the act through the row's menu).
class SessionActs {
  SessionActs(this.context, this.ref, {required this.workspaceId, required this.memberId});

  final BuildContext context;
  final WidgetRef ref;
  final String workspaceId;
  final String memberId;

  /// Runs the act [kind] on [session], which the person holds as [mine] (or asked for as [request]); [spoken] names the
  /// class in a question.
  Future<void> run(SessionActKind kind, BookableSession session, MySessionBooking? mine, String spoken,
      {JoinRequest? request}) => switch (kind) {
    SessionActKind.cancel || SessionActKind.leaveList => _cancel(session, mine!, spoken),
    SessionActKind.bookCourse || SessionActKind.askCourse => _openCourse(session.courseSeriesId!),
    SessionActKind.ask => JoinRequestActs.ask(context, workspaceId: workspaceId, memberId: memberId, session: session),
    SessionActKind.withdraw => JoinRequestActs.withdraw(context, ref, workspaceId: workspaceId, memberId: memberId,
        request: request!, spoken: spoken),
    _ => _run(
      () => ref.read(sessionBookingCommandsProvider).book(workspaceId, sessionId: session.id, memberId: memberId),
      booked: session,
    ),
  };

  /// #4816 -- asked first: a late cancellation says what it may cost, an in-time one which class it frees, leaving the
  /// list that the person's turn is given up. One date of a course the person is in never costs anything by itself.
  Future<void> _cancel(BookableSession session, MySessionBooking booking, String spoken) async {
    final l10n = context.l10n;
    final waiting = booking.state == SessionBookingState.waiting;
    final inCourse = !waiting &&
        joinedCourseOf(ref, workspaceId: workspaceId, memberId: memberId, session: session) != null;
    final late = !waiting && !inCourse && booking.lateAt(ref.read(clockProvider).now());
    final go = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          late ? l10n.sessionBookingLateTitle : (waiting ? l10n.sessionBookingLeaveTitle : l10n.sessionBookingCancelTitle),
        ),
        content: Text(
          late
              ? '$spoken\n\n${l10n.sessionBookingLateBody}'
              : (waiting ? l10n.sessionBookingLeaveBody(spoken) : [
                  l10n.sessionBookingCancelBody(spoken),
                  if (inCourse) l10n.courseEvening,
                ].join('\n\n')),
        ),
        actions: [
          TextButton(
            key: const ValueKey('session-cancel-keep'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.sessionBookingKeep),
          ),
          FilledButton(
            key: ValueKey(late ? 'session-cancel-late' : 'session-cancel-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(waiting ? l10n.sessionBookingLeaveList : l10n.sessionBookingCancel),
          ),
        ],
      ),
    );
    if (go != true || !context.mounted) return;
    await _run(() => ref.read(sessionBookingCommandsProvider).cancel(workspaceId, bookingId: booking.id));
  }

  /// Opens the course [courseSeriesId], booked or asked for as one thing.
  Future<void> _openCourse(String courseSeriesId) =>
      showCourseSheet(context, workspaceId: workspaceId, courseSeriesId: courseSeriesId, memberId: memberId);

  /// Sends the command and says its outcome; a refused booking of [booked] that nothing pays for also says what the class
  /// costs and how to buy the place.
  Future<void> _run(Future<SessionCommandOutcome> Function() send, {BookableSession? booked}) async {
    final outcome = await send();
    if (!context.mounted) return;
    final l10n = context.l10n;
    switch (outcome) {
      case SessionCommandDone(:final answer):
        ref
          ..invalidate(upcomingSessionsProvider(workspaceId))
          ..invalidate(memberSessionBookingsProvider((workspaceId: workspaceId, memberId: memberId)))
          // a place taken or given back changes what the person's passes still cover
          ..invalidate(classPricesProvider(workspaceId));
        AppSnack.success(context, switch (answer.state) {
          SessionBookingState.waiting => sessionWaitingText(l10n, answer.waitingPosition, joined: true),
          SessionBookingState.cancelled => answer.late ? l10n.sessionBookingCancelledLate : l10n.sessionBookingCancelled,
          _ => l10n.sessionBookingBooked,
        });
      case SessionCommandRefused(:final error) when booked != null && UnpaidBooking.refuses(error):
        await UnpaidBooking(context, ref, workspaceId: workspaceId, session: booked).say(error);
      case SessionCommandRefused(:final error) when courseToBookOf(error) != null:
        AppSnack.error(
          context,
          courseRefusedText(context, error),
          action: SnackBarAction(
            key: const ValueKey('session-see-course'),
            label: l10n.courseLook,
            onPressed: () => unawaited(_openCourse(courseToBookOf(error)!)),
          ),
        );
      case SessionCommandRefused(:final error):
        AppSnack.error(context, rosterRefusalText(context, error) ?? l10n.sessionBookingFailed);
      case SessionCommandLost():
        AppSnack.error(
          context,
          l10n.sessionBookingLost,
          action: SnackBarAction(
            key: const ValueKey('session-send-again'),
            label: l10n.sessionBookingSendAgain,
            onPressed: () => _run(send, booked: booked),
          ),
        );
    }
  }
}

/// The act of a class for the person who holds [mine] in it: its button.
class SessionBookingAct extends ConsumerStatefulWidget {
  const SessionBookingAct({
    super.key,
    required this.session,
    required this.mine,
    required this.workspaceId,
    required this.memberId,
    this.teacher,
    this.onRequest = false,
    this.request,
  });

  final BookableSession session;
  final MySessionBooking? mine;

  /// The class is joined on request: it is asked for, never booked.
  final bool onRequest;

  /// The person's latest request for the class, if any.
  final JoinRequest? request;
  final String workspaceId;
  final String memberId;

  /// The names of who leads the class, as far as this person may see them: part of what the act says it acts on.
  final String? teacher;

  @override
  ConsumerState<SessionBookingAct> createState() => _SessionBookingActState();
}

class _SessionBookingActState extends ConsumerState<SessionBookingAct> {
  /// One focus for whichever button the class shows, so a keyboard stays on the class once its state changed.
  final _focus = FocusNode(debugLabel: 'sessionAct');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = widget.session;
    final kind = SessionActKind.of(session, widget.mine, onRequest: widget.onRequest, request: widget.request);
    final spoken = sessionSpokenName(businessClockFormatOf(context), session, widget.teacher);
    final word = kind.word(l10n);
    // the short word on the button, the class it acts on for a screen reader
    final label = Text(
      word,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      semanticsLabel: l10n.sessionActOn(word, spoken),
    );
    final key = switch (kind) {
      SessionActKind.book || SessionActKind.joinList => ValueKey('session-book-${session.id}'),
      SessionActKind.takePlace => ValueKey('session-take-${session.id}'),
      SessionActKind.cancel || SessionActKind.leaveList => ValueKey('session-cancel-${session.id}'),
      SessionActKind.bookCourse || SessionActKind.askCourse => ValueKey('session-course-${session.id}'),
      SessionActKind.ask => ValueKey('session-ask-${session.id}'),
      SessionActKind.withdraw => ValueKey('session-withdraw-${session.id}'),
    };
    void onPressed() => _act(kind, spoken);
    final button = switch (kind) {
      SessionActKind.cancel || SessionActKind.leaveList || SessionActKind.withdraw =>
        TextButton(key: key, focusNode: _focus, onPressed: onPressed, child: label),
      SessionActKind.takePlace => FilledButton(key: key, focusNode: _focus, onPressed: onPressed, child: label),
      _ => FilledButton.tonal(key: key, focusNode: _focus, onPressed: onPressed, child: label),
    };
    final mine = widget.mine;
    // #3637 -- an appointment is moved to another free time while its free cancellation lasts
    if (session.appointment && mine?.state == SessionBookingState.booked &&
        !mine!.lateAt(ref.watch(clockProvider).now())) {
      return Wrap(children: [
        TextButton(
          key: ValueKey('session-move-${session.id}'),
          onPressed: () => context.push(Uri(path: Routes.sessionAppointment, queryParameters: {
            AppointmentBookingScreen.moveQuery: mine.id,
            AppointmentBookingScreen.serviceQuery: session.serviceId,
          }).toString()),
          child: Text(l10n.appointmentMove, semanticsLabel: l10n.sessionActOn(l10n.appointmentMove, spoken)),
        ),
        button,
      ]);
    }
    return button;
  }

  Future<void> _act(SessionActKind kind, String spoken) async {
    final focused = _focus.hasFocus;
    await SessionActs(context, ref, workspaceId: widget.workspaceId, memberId: widget.memberId)
        .run(kind, widget.session, widget.mine, spoken, request: widget.request);
    // the button the class now shows is another one: the keyboard comes back to it
    if (focused && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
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
