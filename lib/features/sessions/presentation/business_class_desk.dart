// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes of one business, booked by one of its people: read whole for the weeks its timetable makes ahead. Every rule is
// the server's (1078): a refusal is worded by the sessions' refusal table, and an answer that never came is sent again
// with the same request.
//
// One tap books or moves, and the notice takes it back while that costs nothing. A place that is given up may go to somebody
// waiting, so that is asked first. A session of a course is booked with its course, which opens instead.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart' show BoardPeriod, BoardWords;

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/board/board_preferences.dart';
import '../../../core/ui/board/board_words.dart';
import '../../../core/ui/open_modal.dart';
import '../../money/providers/activity_words_provider.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../application/session_booking_commands.dart';
import '../application/session_refusal_reads.dart' show courseToBookOf;
import '../domain/class_calendar_file.dart' show classUid;
import '../domain/class_offer.dart';
import '../domain/session_booking.dart';
import '../providers/class_offer_providers.dart';
import '../providers/session_booking_providers.dart';
import '../providers/session_providers.dart' show sessionWeeksAheadProvider;
import 'appointment_booking_screen.dart' show AppointmentBookingScreen;
import 'appointment_terms_lines.dart' show cancelTermsLines;
import 'class_desk.dart';
import 'class_price_words.dart';
import 'class_unpaid_booking.dart';
import 'roster_refusal_text.dart';
import 'session_booking_act.dart';
import 'session_course_refusal_words.dart';
import 'session_course_sheet.dart';
import 'session_course_strip.dart';
import 'session_join_request_acts.dart';

class BusinessClassDesk implements ClassDesk {
  const BusinessClassDesk(this.owner, this.ground);

  final ClassOffersKey owner;

  @override
  final ClassGround ground;

  @override
  BoardPeriod firstPeriod(WidgetRef ref, {required bool wide}) => ref.read(boardPreferencesProvider).first(wide: wide);

  @override
  ClassOffers watch(WidgetRef ref) => ref.watch(classOffersProvider(owner));

  @override
  ActivityWords? activityOf(WidgetRef ref, ClassOffer offer) =>
      ref.watch(serviceActivityWordsProvider(owner.workspaceId)).of(offer.session.serviceId);

  @override
  void readAgain(WidgetRef ref) => readClassOffersAgain(ref, owner);

  /// The weeks ahead are read at once.
  @override
  void readUntil(WidgetRef ref, DateTime until) {}

  @override
  ClassActs acts(BuildContext context, WidgetRef ref) => BusinessClassActs(context, ref, owner);

  @override
  AppFormat formatOf(BuildContext context) => businessClockFormatOf(context);

  @override
  BoardWords wordsOf(BuildContext context) => AppBoardWords.of(context);

  /// The page keeps the business's clock.
  @override
  String? otherClockOf(BuildContext context, WidgetRef ref, ClassOffer offer) => null;

  @override
  String? siteTimeOf(BuildContext context, WidgetRef ref, ClassOffer offer) => null;

  @override
  String nothing(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(sessionWeeksAheadProvider(owner.workspaceId)).settled) {
        final weeks? => context.l10n.sessionBookingNone(weeks),
        null => context.l10n.meCalendarEmpty,
      };

  @override
  String placeOf(WidgetRef ref, ClassOffer offer) => [
    offer.session.roomName,
    ref.read(currentWorkspaceProvider).value?.name ?? '',
  ].where((part) => part.isNotEmpty).join(', ');

  @override
  String uidOf(ClassOffer offer) => classUid(owner.workspaceId, offer.mine?.id ?? offer.session.id);

  /// The courses the person is in, each as one entry.
  @override
  Widget? above(BuildContext context, WidgetRef ref) {
    final (:classes, :pricesError, read: _) = watch(ref);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pricesError != null) ClassPricesUnread(error: pricesError, onRetry: () => readAgain(ref)),
        if (classes != null)
          SessionCourseStrip(
            workspaceId: owner.workspaceId,
            memberId: owner.memberId,
            sessions: [for (final offer in classes) offer.session],
            mine: {for (final ClassOffer(:session, :mine) in classes) session.id: ?mine},
          ),
      ],
    );
  }
}

/// The acts of one person on the classes of a business. The page holds them, not the line of a class: a notice still offers
/// to take an act back once that line is scrolled away.
class BusinessClassActs implements ClassActs {
  BusinessClassActs(this.context, this.ref, this.owner);

  final BuildContext context;
  final WidgetRef ref;
  final ClassOffersKey owner;

  String get _workspaceId => owner.workspaceId;
  DateTime get _now => ref.read(clockProvider).now();
  SessionBookingCommands get _commands => ref.read(sessionBookingCommandsProvider);

  @override
  SessionActKind of(ClassOffer offer) => SessionActKind.of(offer);

  @override
  Future<void> run(ClassOffer offer) {
    final session = offer.session;
    return switch (SessionActKind.of(offer)) {
      SessionActKind.cancel || SessionActKind.leaveList => _cancel(offer),
      SessionActKind.bookCourse || SessionActKind.askCourse => _openCourse(session.courseSeriesId!),
      SessionActKind.ask => JoinRequestActs.ask(
        context,
        workspaceId: _workspaceId,
        memberId: owner.memberId,
        session: session,
      ),
      SessionActKind.withdraw => JoinRequestActs.withdraw(
        context,
        ref,
        workspaceId: _workspaceId,
        memberId: owner.memberId,
        request: offer.request!,
        spoken: _spoken(offer),
      ),
      SessionActKind.book || SessionActKind.joinList || SessionActKind.takePlace || SessionActKind.pay => _send(
        () => _commands.book(_workspaceId, sessionId: session.id, memberId: owner.memberId),
        paid: session,
        back: (answer) => _send(() => _commands.cancel(_workspaceId, bookingId: answer.bookingId)),
      ),
    };
  }

  @override
  bool moves(ClassOffer offer) => offer.movableAt(_now);

  @override
  Future<bool> move(ClassOffer offer, ClassOffer to) => _move(offer.mine!.id, offer.session, to.session);

  Future<bool> _move(String bookingId, BookableSession from, BookableSession to) => _send(
    () => _commands.move(_workspaceId, bookingId: bookingId, sessionId: to.id),
    paid: to,
    says: context.l10n.classMoved(sessionWhenText(businessClockFormatOf(context), to)),
    back: (answer) => _move(answer.bookingId, to, from),
  );

  /// The course is one thing to a person: it is booked, or asked for, whole.
  Future<void> _openCourse(String courseSeriesId) =>
      showCourseSheet(context, workspaceId: _workspaceId, courseSeriesId: courseSeriesId, memberId: owner.memberId);

  String _spoken(ClassOffer offer) => classSpokenName(context.l10n, businessClockFormatOf(context), offer);

  /// The question about the class [spoken]: late, what it may cost; waiting, that the turn is given up; of a course, that
  /// only this date is.
  String _cancelBody(String spoken, {required bool late, required bool waiting, required bool inCourse}) {
    final l10n = context.l10n;
    if (late) return '$spoken\n\n${l10n.sessionBookingLateBody}';
    if (waiting) return l10n.sessionBookingLeaveBody(spoken);
    return [l10n.sessionBookingCancelBody(spoken), if (inCourse) l10n.courseEvening].join('\n\n');
  }

  /// An appointment's cancellation says what it does to a deposit or to the price. A late cancellation of a class says what it may cost, one in time which class it frees, leaving the list that the person's turn is
  /// given up. One date of a course the person is in never costs anything by itself.
  Future<void> _cancel(ClassOffer offer) async {
    final l10n = context.l10n, booking = offer.mine!, spoken = _spoken(offer);
    final waiting = booking.state == SessionBookingState.waiting;
    final inCourse = !waiting && (offer.course?.joined ?? false);
    // what an appointment's cancellation does to the money is read from the server, which decides it
    final told = offer.session.appointment && !waiting;
    final terms = told ? await _commands.cancelTerms(_workspaceId, bookingId: booking.id) : null;
    if (!context.mounted) return;
    final late = !waiting && !inCourse && (terms?.late ?? booking.lateAt(_now));
    final money = told ? cancelTermsLines(l10n, businessClockFormatOf(context), terms) : const <String>[];
    final go = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          late
              ? l10n.sessionBookingLateTitle
              : waiting
              ? l10n.sessionBookingLeaveTitle
              : l10n.sessionBookingCancelTitle,
        ),
        scrollable: true,
        content: Text(
          told
              ? [l10n.sessionBookingCancelBody(spoken), ...money].join('\n\n')
              : _cancelBody(spoken, late: late, waiting: waiting, inCourse: inCourse),
        ),
        actions: [
          TextButton(
            key: const ValueKey('session-cancel-keep'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l10n.sessionBookingKeep),
          ),
          FilledButton(
            key: ValueKey(late ? 'session-cancel-late' : 'session-cancel-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(waiting ? l10n.sessionBookingLeaveList : l10n.sessionBookingCancel),
          ),
        ],
      ),
    );
    if (go != true || !context.mounted) return;
    await _send(() => _commands.cancel(_workspaceId, bookingId: booking.id));
  }

  /// Sends [command] and says its outcome, true once it is done: in the words of [says] or in those of the answer, with
  /// [back] offered while the place is given back in time. A place in [paid] that nothing pays for says what the class costs
  /// and how to buy it.
  Future<bool> _send(
    Future<SessionCommandOutcome> Function() command, {
    BookableSession? paid,
    String? says,
    Future<void> Function(SessionBookingAnswer answer)? back,
  }) async {
    final outcome = await command();
    if (!context.mounted) return false;
    final l10n = context.l10n;
    switch (outcome) {
      case SessionCommandDone(:final answer):
        readClassOffersAgain(ref, owner);
        final inTime = answer.cancelDeadline?.isAfter(_now) ?? true;
        AppSnack.success(
          context,
          says ??
              switch (answer.state) {
                SessionBookingState.waiting => sessionWaitingText(l10n, answer.waitingPosition, joined: true),
                SessionBookingState.cancelled =>
                  answer.late ? l10n.sessionBookingCancelledLate : l10n.sessionBookingCancelled,
                _ => l10n.sessionBookingBooked,
              },
          replace: true,
          action: back == null || !inTime
              ? null
              : SnackBarAction(
                  key: const ValueKey('session-undo'),
                  label: l10n.shortcutUndo,
                  onPressed: () => unawaited(back(answer)),
                ),
        );
        return true;
      case SessionCommandRefused(:final error) when paid != null && UnpaidBooking.refuses(error):
        await UnpaidBooking(context, ref, workspaceId: _workspaceId, session: paid).say(error);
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
            onPressed: () => unawaited(_send(command, paid: paid, says: says, back: back)),
          ),
        );
    }
    return false;
  }

  /// An appointment goes to another free time, in the picker it was booked with.
  @override
  List<Widget> more(ClassOffer offer) => [
    if (offer.session.appointment && offer.mine != null && !offer.mine!.lateAt(_now))
      OutlinedButton(
        key: ValueKey('session-move-${offer.session.id}'),
        onPressed: () => _moveAppointment(offer),
        child: Text(context.l10n.appointmentMove),
      ),
  ];

  void _moveAppointment(ClassOffer offer) {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    unawaited(
      router.push(
        Uri(
          path: Routes.sessionAppointment,
          queryParameters: {
            AppointmentBookingScreen.moveQuery: offer.mine!.id,
            AppointmentBookingScreen.serviceQuery: offer.session.serviceId,
          },
        ).toString(),
      ),
    );
  }
}
