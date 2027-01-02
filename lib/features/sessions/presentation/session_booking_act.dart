// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class in words, and the one button a person has for it: book, join its waiting list, take a place held for them, cancel
// or leave the list; a session of a course is booked with its course. The button names its class to a screen reader (the
// class, its day and time, its room and teacher) while it shows its short word, and the keyboard comes back to it once its
// answer is there.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/class_offer.dart';
import '../domain/session_booking.dart';
import 'class_desk.dart';
import 'session_join_request_acts.dart';
import 'session_leader_words.dart';

/// When [session] takes place: its day and its times.
String sessionWhenText(AppFormat format, BookableSession session, {DateShape day = DateShape.weekdayDate}) =>
    '${format.dates(day).format(format.wall(session.startsAt))}, '
    '${format.time(session.startsAt)}–${format.time(session.endsAt)}';

/// Who leads the class or gives the appointment of [offer], or that nobody of them agreed to be named; after its [activity]'s word for a teacher
/// when everybody named is one.
String classLeadersText(AppLocalizations l10n, ClassOffer offer, {ActivityWords? activity}) =>
    activityLeaderText(l10n, offer.onlyTeachersNamed ? activity : null, offer.leaders) ??
    switch (offer.leaders) {
      [] when offer.session.appointment => l10n.appointmentPractitionerNotNamed,
      [] => l10n.sessionBookingTeacherNotNamed,
      final leaders => leaderNamesJoined(l10n, leaders),
    };

/// The class of [offer] in words a screen reader says with each act: its name, day, time, room and who leads it.
String classSpokenName(AppLocalizations l10n, AppFormat format, ClassOffer offer) => [
  offer.session.serviceName,
  sessionWhenText(format, offer.session),
  offer.session.roomName,
  ?offer.business?.name,
  ?leadersSentence(l10n, offer.leaders),
].where((part) => part.isNotEmpty).join(', ');

/// The places [session] has left, or that it is full (with how many wait): said whatever the person holds in it. An
/// appointment is for one person: still free, or taken.
String sessionPlacesText(AppLocalizations l10n, BookableSession session) => switch (session.placesLeft > 0) {
  final free when session.appointment => free ? l10n.appointmentStillFree : l10n.appointmentTaken,
  true => l10n.sessionBookingPlacesLeft(session.placesLeft),
  false => l10n.sessionBookingFull(session.waiting),
};

/// Where the class stands for the person: in, waiting, a place held; without a place, where their latest request stands;
/// null when there is nothing to say.
String? sessionMineText(AppLocalizations l10n, AppFormat format, ClassOffer offer) => switch (offer.mine?.state) {
  _ when offer.unpaid => l10n.classBuyPending,
  SessionBookingState.booked || SessionBookingState.held =>
    offer.session.appointment ? l10n.appointmentYours : l10n.sessionBookingYouAreIn,
  SessionBookingState.waiting => sessionWaitingText(l10n, offer.mine?.waitingPosition),
  SessionBookingState.offered => l10n.sessionBookingHeldForYou(
    format.time(offer.mine?.offeredUntil ?? offer.session.startsAt),
  ),
  _ => joinRequestText(l10n, offer.request),
};

/// Where a person stands on a waiting list: their number when it is known, never "number 0"; [joined] the sentence said as
/// they join it.
String sessionWaitingText(AppLocalizations l10n, int? position, {bool joined = false}) => switch (position) {
  final int at when at > 0 => joined ? l10n.sessionBookingJoined(at) : l10n.sessionBookingWaitingAt(at),
  _ => joined ? l10n.sessionBookingJoinedUnnumbered : l10n.sessionBookingWaitingUnnumbered,
};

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
  withdraw,

  /// A place held while the pass bought for it is not paid: the purchase is taken up again.
  pay;

  static SessionActKind of(ClassOffer offer) => switch (offer.mine?.state) {
    _ when offer.unpaid => pay,
    SessionBookingState.booked || SessionBookingState.held => cancel,
    SessionBookingState.waiting => leaveList,
    SessionBookingState.offered => takePlace,
    _ when offer.request?.waits ?? false => withdraw,
    _ when offer.session.courseSeriesId != null => offer.onRequest ? askCourse : bookCourse,
    _ when offer.onRequest => ask,
    _ => offer.session.placesLeft > 0 ? book : joinList,
  };

  /// The act's short word, on its button.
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
    pay => l10n.classBuyResume,
  };

  /// The act's part of its button's key, `session-<part>-<session id>`.
  String get _keyPart => switch (this) {
    book || joinList => 'book',
    takePlace => 'take',
    cancel || leaveList => 'cancel',
    bookCourse || askCourse => 'course',
    ask => 'ask',
    withdraw => 'withdraw',
    pay => 'pay',
  };
}

/// The one act of a class for the person: its button.
class SessionBookingAct extends StatefulWidget {
  const SessionBookingAct({
    required this.kind,
    required this.offer,
    required this.acts,
    required this.format,
    super.key,
  });

  final SessionActKind kind;
  final ClassOffer offer;
  final ClassActs acts;
  final AppFormat format;

  @override
  State<SessionBookingAct> createState() => _SessionBookingActState();
}

class _SessionBookingActState extends State<SessionBookingAct> {
  /// One focus for whichever button the class shows, so a keyboard stays on the class once its state changed.
  final _focus = FocusNode(debugLabel: 'sessionAct');
  bool _running = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, kind = widget.kind, word = kind.word(l10n);
    final key = ValueKey('session-${kind._keyPart}-${widget.offer.session.id}');
    // the short word on the button, the class it acts on for a screen reader
    final label = Text(
      word,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      semanticsLabel: l10n.sessionActOn(word, classSpokenName(l10n, widget.format, widget.offer)),
    );
    return switch (kind) {
      SessionActKind.cancel ||
      SessionActKind.leaveList ||
      SessionActKind.withdraw => TextButton(key: key, focusNode: _focus, onPressed: _act, child: label),
      SessionActKind.takePlace ||
      SessionActKind.pay => FilledButton(key: key, focusNode: _focus, onPressed: _act, child: label),
      _ => FilledButton.tonal(key: key, focusNode: _focus, onPressed: _act, child: label),
    };
  }

  Future<void> _act() async {
    if (_running) return;
    final focused = _focus.hasFocus;
    _running = true;
    await widget.acts.run(widget.offer);
    _running = false;
    if (!focused || !mounted) return;
    // the button the class now shows is another one: the keyboard comes back to it
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }
}
