// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- why the server refused a roster or a check-in (DKO14, 1097): the reason its detail names, decoded
// once. Pure: the detail may be a JSON text or a map; an unknown reason is named, never thrown.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// The reason of a refused roster command; [refused] answers a reason this app does not know.
enum SessionRosterRefusal {
  unknown('unknown'),
  closed('closed'),
  notHeld('not_held'),
  tooEarly('too_early'),
  notBooked('not_booked'),
  notFromMe('not_from_me'),
  markedAbsent('marked_absent'),
  badgeUnknown('badge_unknown'),
  noBooking('no_booking'),
  span('span'),
  // #3635 (1178) -- a late check-in asked for a place already reviewed, not a no-show, or while the attendance is open
  reviewed('reviewed'),
  notNoShow('not_no_show'),
  notClosed('not_closed'),
  // #5255 (1221) -- a substitute asked for a session no longer planned, under way, already asked for, or with too long
  // a note
  notScheduled('not_scheduled'),
  started('started'),
  asked('asked'),
  note('note'),
  // #5253 (1230) -- a session note of another practitioner's session, without the booking rights
  notAssigned('not_assigned'),
  // a class place settled: paid already in another way, owing nothing, or being paid online at this moment
  settled('settled'),
  nothingOpen('nothing_open'),
  purchaseRunning('purchase_running'),
  // a place of a course, which no pass pays (the detail names the course)
  courseNoPass('course_no_pass'),
  refused('');

  const SessionRosterRefusal(this.wire);

  /// The reason as the server writes it.
  final String wire;

  /// The refusal [reason] names; [refused] for anything else.
  static SessionRosterRefusal of(String? reason) =>
      values.where((r) => r != refused && r.wire == reason).firstOrNull ??
      refused;

  /// The refusal a DKO14 [details] names: a map's `reason`, or the same in JSON text.
  static SessionRosterRefusal ofDetails(Object? details) =>
      of(switch (details) {
        final Map<Object?, Object?> map => JsonReader.of(
          map,
          context: 'session_roster_refusal',
        ).textOrAbsent('reason'),
        final String text => _reasonInText.firstMatch(text)?.group(1),
        _ => null,
      });

  static final _reasonInText = RegExp(r'"reason"\s*:\s*"(\w+)"');

  /// When the check-in opens, as the detail of a [tooEarly] refusal says; null when it does not, or for another reason.
  static DateTime? opensAtOf(Object? details) => ofDetails(details) != tooEarly
      ? null
      : DateTime.tryParse(switch (details) {
          final Map<Object?, Object?> map =>
            JsonReader.of(map, context: 'session_roster_refusal').textOrAbsent('opens_at') ?? '',
          final String text => _opensInText.firstMatch(text)?.group(1) ?? '',
          _ => '',
        });

  static final _opensInText = RegExp(r'"opens_at"\s*:\s*"([^"]+)"');
}
