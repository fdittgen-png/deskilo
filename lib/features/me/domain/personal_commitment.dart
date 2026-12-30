// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3548 -- what a person has to turn up for, whatever the business sells:
// a place they booked today, an appointment or a session tomorrow. Me reads
// commitments only through this type, so it never learns what a seat, a desk
// or a floor plan is. Pure Dart: the adapters that make one live beside the
// feature that owns the source (`application/personal_commitments.dart`).
import 'package:meta/meta.dart';

import '../../../core/data/host_read.dart' show PersonalSource;

/// What the commitment is.
enum CommitmentKind { place, appointment, session, other }

/// What a place commitment holds; [other] for a place a reader does not
/// know (a business of a later version): the row still shows.
enum CommitmentPlace { seat, desk, office, level, other }

/// Where a commitment stands: still to come, [begun] without the person checked in, [ongoing] with them checked in, over
/// or cancelled.
enum CommitmentState { upcoming, begun, ongoing, done, cancelled }

/// One commitment of the person's, in one business.
@immutable
class PersonalCommitment {
  const PersonalCommitment({
    required this.id,
    required this.businessId,
    required this.businessName,
    required this.kind,
    required this.label,
    required this.startsAt,
    required this.endsAt,
    required this.zone,
    required this.state,
    required this.canCheckIn,
    required this.source,
    this.place,
    this.cancelDeadline,
    this.leaderNames = const [],
  });

  final String id;
  final String businessId;
  final String businessName;
  final CommitmentKind kind;

  /// What a [CommitmentKind.place] commitment holds; null for the others.
  final CommitmentPlace? place;

  /// The name of what was booked; may be empty (an unnamed seat).
  final String label;
  final DateTime startsAt;
  final DateTime endsAt;

  /// The IANA zone of the business; null when its host named none.
  final String? zone;
  final CommitmentState state;

  /// The person may check in now (inside the window the source opens).
  final bool canCheckIn;

  /// The installation the commitment was read from.
  final String source;

  /// #3634 -- until when it may be cancelled without losing what paid it, as its host says; null when it names none.
  final DateTime? cancelDeadline;

  /// The names of who leads it (a session's leaders), the lead first; empty when nobody is named.
  final List<String> leaderNames;

  /// #3634 -- who gives it, the lead of a session; empty when nobody is named.
  String get givenBy => leaderNames.firstOrNull ?? '';

  /// #3637 -- a booking of a session, a class or an appointment: checked in and detailed as a session is.
  bool get ofSession => kind == CommitmentKind.session || kind == CommitmentKind.appointment;

  /// Still to come or under way: what "Next up" is made of.
  bool get stands => switch (state) {
    CommitmentState.upcoming || CommitmentState.begun || CommitmentState.ongoing => true,
    CommitmentState.done || CommitmentState.cancelled => false,
  };
}

/// #3634 -- a place the person waits for, or that is offered to them, in one business: its own row beside the
/// commitments, never one of them (decision of 11 Nov) -- it offers no check-in and no calendar entry, only giving it
/// back, or taking the place while it is offered. Keyed, like a commitment, by its host, business and record.
@immutable
class PersonalWaitingPlace {
  const PersonalWaitingPlace({
    required this.id,
    required this.host,
    required this.businessId,
    required this.businessName,
    required this.label,
    required this.startsAt,
    required this.zone,
    required this.sessionId,
    this.memberId,
    this.position,
    this.offeredUntil,
  });

  /// The booking's id on its host.
  final String id;

  /// The host it was read from, where it is given back or taken.
  final PersonalSource host;
  final String businessId;
  final String businessName;

  /// What is waited for (the class's service).
  final String label;
  final DateTime startsAt;

  /// The IANA zone of the business; null when its host named none.
  final String? zone;
  final String sessionId;

  /// The person's membership the place would be booked for; null when the host does not name it (it is then not
  /// taken from here).
  final String? memberId;

  /// The place in the waiting list; null for an offered place.
  final int? position;

  /// Until when an offered place is held; null while still waiting.
  final DateTime? offeredUntil;

  /// The place is offered: it can be taken until [offeredUntil].
  bool get offered => offeredUntil != null;
}
