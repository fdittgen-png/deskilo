// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4156 (A1 of #4174) — what a booking refusal means, as plain data.
//
// The server raises a DKK errcode (0739) and, when the refusal names a value,
// that value as JSON in DETAIL; a few refusals have no code of their own yet
// and are read by their words (a bounded compatibility reading, kept here and
// nowhere else). The data boundary turns whatever the transport gave into this
// value ONCE; everything after it — the application, the presentation that
// chooses the words — reads only this. No SDK, no Flutter, no localisation, no
// logger: a refusal is not wording, and a malformed DETAIL is not a second
// failure.
//
// This is the server's refusal, distinct from the client-side `BookingRefusal`
// gate (`booking_gate.dart`), which foresees one before asking.
import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/failure/app_failure.dart' show ReadRefusal;
import 'refusal_detail_from_json.dart';

/// A refusal's kind: a code the server issues, or one of the legacy readings.
enum ReservationRefusalKind {
  /// A DKK code of 0739 (`code` names it).
  coded,

  /// The hierarchy guard: a space whose parent or child is taken in that
  /// period (read by its words).
  spaceChainTaken,

  /// An occupancy refusal by another reservation (read by its words).
  alreadyReserved,

  /// The permission refusal every booking write can raise (DKN01, or 42501
  /// from an older server; by its words, as DKN01 has more than one meaning).
  notAllowed,

  /// The kiosk's answer to a badge it does not know (DKK47, or its words from
  /// an older server).
  badgeRejected,

  /// The kiosk's answer to a check-out of a booking that is not checked in
  /// (by its words).
  notCheckedIn,

  /// Anything else: shown with the screen's own fallback, never with the
  /// server's text.
  unknown,
}

/// A server's booking refusal: its meaning and the values it named.
class ReservationRefusal {
  const ReservationRefusal._({
    required this.kind,
    this.code,
    this.minutes,
    this.days,
    this.limit,
    this.blockedByOther = false,
    this.parentTaken = false,
    this.businessChanges = false,
  });

  /// The meaning of a refusal the server issued under [code], with the values
  /// it carried: used by tests and fakes that stand in for a server.
  const ReservationRefusal.coded(
    String this.code, {
    this.minutes,
    this.days,
    this.limit,
    this.parentTaken = false,
    this.businessChanges = false,
  }) : kind = ReservationRefusalKind.coded,
       blockedByOther = code == DkCode.dkk26;

  /// What the transport could not be read as: no kind, no value, no text.
  static const ReservationRefusal unknown = ReservationRefusal._(
    kind: ReservationRefusalKind.unknown,
  );

  final ReservationRefusalKind kind;

  /// The DKK code, for [ReservationRefusalKind.coded] only.
  final String? code;

  /// The duration the refusal names, in minutes (a slot, a minimum, a
  /// maximum), when it named a valid one.
  final int? minutes;

  /// The number of days the refusal names (a horizon, a series), when it named
  /// a valid one.
  final int? days;

  /// #4841 — how many bookings the member may hold at the same time, when the
  /// simultaneous-bookings refusal (DKK19) named it.
  final int? limit;

  /// Whether ANOTHER reservation caused it (the occupancy refusals): surfaces
  /// offer contacting the reserver. A member's own booking is not this.
  final bool blockedByOther;

  /// #5158 — whether the place taken is one the booked place belongs to (the
  /// seat's desk, office or level reserved as a whole), as its DETAIL said.
  final bool parentTaken;

  /// Whether a rental was refused because only the business that rents it out changes or ends it, as its DETAIL said.
  final bool businessChanges;

  /// Reads what a server answered: its errcode [code], its message and its
  /// DETAIL [details] (an already decoded map, or a JSON string). Never
  /// throws, whatever the shapes: a value that is not a whole non-negative
  /// number is absent, a detail that is not an object names nothing, and a
  /// code this app does not know is not kept.
  factory ReservationRefusal.fromServer({
    String? code,
    String? message,
    Object? details,
  }) {
    final known = code != null && _knownCodes.contains(code);
    final words = message ?? '';
    final other =
        code == DkCode.dkk26 ||
        code == PgCode.exclusionViolation ||
        words.contains('already reserved');
    if (known) {
      final values = refusalDetailFromJson(details);
      return ReservationRefusal._(
        kind: ReservationRefusalKind.coded,
        code: code,
        minutes: values.minutes,
        days: values.days,
        limit: values.limit ?? _limitInWords(code, words),
        blockedByOther: other,
        parentTaken: values.parentTaken,
        businessChanges: values.businessChanges,
      );
    }
    // What is read by its words: the hierarchy guard keeps Postgres's exclusion
    // code (23P01), a taken seat is the exclusion constraint itself, and the
    // permission refusal shares DKN01 with a session that is no kiosk. An older
    // server answers an unknown badge without its code, so its words stay too.
    final kind = code == DkCode.dkk47
        ? ReservationRefusalKind.badgeRejected
        : words.contains('that space is already reserved in that period')
        ? ReservationRefusalKind.spaceChainTaken
        : words.contains('already reserved')
        ? ReservationRefusalKind.alreadyReserved
        : words.contains('not allowed to make reservations')
        ? ReservationRefusalKind.notAllowed
        : words.contains('badge not recognized')
        ? ReservationRefusalKind.badgeRejected
        : words.contains('not checked in')
        ? ReservationRefusalKind.notCheckedIn
        : ReservationRefusalKind.unknown;
    return ReservationRefusal._(kind: kind, blockedByOther: other);
  }
}

/// A server's booking refusal, raised by the reservation data boundary for the
/// application and the presentation to read: the typed refusal, plus the
/// transport's own error ([cause], never shown) so the trace keeps what
/// happened. A timeout, a lost answer or a disconnect is NOT this: it stays an
/// unknown outcome and recovers under its original request id.
class ReservationRefused implements ReadRefusal {
  const ReservationRefused(this.refusal, {this.cause});

  final ReservationRefusal refusal;

  /// The error the transport raised, for diagnostics only.
  @override
  final Object? cause;

  /// The code of what the refusal means, also where the server still answers
  /// without one: a place that is taken is raised by a constraint. A missing
  /// right has none here, because a table's own refusal reads the same and is a
  /// fault; its [cause] tells the two apart.
  @override
  String? get meaningCode => switch (refusal.kind) {
    ReservationRefusalKind.coded => refusal.code,
    ReservationRefusalKind.spaceChainTaken ||
    ReservationRefusalKind.alreadyReserved => DkCode.dkk26,
    ReservationRefusalKind.badgeRejected => DkCode.dkk47,
    ReservationRefusalKind.notCheckedIn => DkCode.dkk25,
    ReservationRefusalKind.notAllowed || ReservationRefusalKind.unknown => null,
  };

  @override
  String toString() =>
      'ReservationRefused(${refusal.kind.name}'
      '${refusal.code == null ? '' : ' ${refusal.code}'})';
}

/// Every code 0739 issues (DKK14 and DKK24 are not issued): the only ones this
/// app reads as a meaning.
const Set<String> _knownCodes = {
  DkCode.dkk01,
  DkCode.dkk02,
  DkCode.dkk03,
  DkCode.dkk04,
  DkCode.dkk05,
  DkCode.dkk06,
  DkCode.dkk07,
  DkCode.dkk08,
  DkCode.dkk09,
  DkCode.dkk10,
  DkCode.dkk11,
  DkCode.dkk12,
  DkCode.dkk13,
  DkCode.dkk15,
  DkCode.dkk16,
  DkCode.dkk17,
  DkCode.dkk18,
  DkCode.dkk19,
  DkCode.dkk20,
  DkCode.dkk21,
  DkCode.dkk22,
  DkCode.dkk23,
  DkCode.dkk25,
  DkCode.dkk26,
  DkCode.dkk27,
  DkCode.dkk28,
  DkCode.dkk29,
  DkCode.dkk30,
  DkCode.dkk31,
  DkCode.dkk32,
  DkCode.dkk33,
  DkCode.dkk34,
  DkCode.dkk35,
  DkCode.dkk36,
  DkCode.dkk37, // #4690 the place holds a class then
  DkCode.dkk38, // #4690 the place has no rental price for this length
  DkCode.dkk39, // #4690 the customer is archived or not a billing customer
  DkCode.dkk40, // #4690 renting spaces out is switched off
  DkCode
      .dkk41, // #4690 not a place of this business, or an end before the start
  DkCode.dkk43, // a booking that has started keeps its place
  DkCode.dkk44, // a booking awaiting a decision keeps its place and times
  DkCode
      .dkk45, // a whole space that needs an approval is booked anew, not moved onto or made longer
  DkCode.dkk46, // a rented booking keeps its place: its rent is priced for it
  DkCode.dkk48, // a room of a rented floor that its lease does not allow then
};

/// #4841 — the allowance a DKK19 refusal names in its words
/// (`… (at most N at a time)`), until the server also carries it in DETAIL
/// as `limit`: a bounded compatibility reading of that one code.
int? _limitInWords(String? code, String words) {
  if (code != DkCode.dkk19) return null;
  final m = _atMostAtATime.firstMatch(words);
  return m == null ? null : wholeDetailValue(int.tryParse(m.group(1)!));
}

final RegExp _atMostAtATime = RegExp(r'at most (\d+) at a time');

/// Whether [error] is an occupancy refusal caused by ANOTHER member's
/// reservation (#622): surfaces use it to offer contacting the reserver. The
/// member's OWN booking ('you already have a reservation in that period') is
/// deliberately not this.
bool isBlockedByOtherError(Object error) =>
    error is ReservationRefused && error.refusal.blockedByOther;
