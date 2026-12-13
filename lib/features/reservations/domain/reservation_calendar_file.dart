// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1643 — one owned reservation as an RFC 5545 calendar file.
//
// A member wants their booking in the calendar they already keep. The
// file that does that is one `VCALENDAR` holding one `VEVENT`, and this
// is the whole serializer: no parser, no sync, no subscription feed. No
// pinned package either — `pub.dev` offers iCalendar libraries, but every
// one of them is a general parser-and-model with a licence and a
// dependency tree to review for the sake of the twelve properties below.
// Writing them is fifty lines; the RFC rules that bite (CRLF, folding at
// 75 octets without cutting a UTF-8 sequence, text escaping) are each a
// test here, against an independent unfolding parser, so the choice can
// be revisited on evidence.
//
// ## What the file never carries
//
// No amount, no attendee, no e-mail address, no member name, no note, no
// bearer link, no validation detail, and no `METHOD:REQUEST` — a request
// would make every importer offer to send an invitation, and there is
// nobody to invite. The UID identifies the reservation without naming
// it: a digest of the installation and the reservation id, so a reimport
// lands on the same event and a stranger holding the file learns
// neither the backend nor the row. `STATUS` says what the booking IS —
// a cancelled reservation exports as `CANCELLED`, never as a live one.
//
// ## Instants, not wall clocks
//
// Every stamp is written in UTC from the reservation's own timestamps.
// The screen's "09:00" is a rendering in the workspace zone; the booking
// is an instant, and an instant survives a DST change in the reader's
// calendar where a floating time would not. The end is exclusive, as
// the reservation's is (`coversInstant`) and as `DTEND` is in the RFC.
//
// Pure Dart: the CLI and the tests import it without Flutter.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

import '../../../core/calendar/calendar_file_format.dart';
import 'reservation.dart';

export '../../../core/calendar/calendar_file_format.dart';

/// The UID of a reservation's event, stable across exports and across
/// retimes: `sha256(installation ␟ reservationId)` in hex, at the domain
/// that says which product wrote it.
///
/// [installation] scopes it — the same reservation id on two backends
/// must not collide in a calendar that imported both — and a digest
/// keeps both the backend host and the row id out of the file.
@visibleForTesting
String calendarUidFor({
  required String installation,
  required String reservationId,
}) {
  final digest = sha256.convert(utf8.encode('$installation␟$reservationId'));
  return '$digest@deskilo.app';
}

/// Maps a reservation onto the fields the file may carry.
///
/// [spaceName] is the resolved name of the booked target (or the
/// audit substitution when it was deleted), [workspaceName] the venue,
/// [now] the clock — [CalendarSnapshot.stampUtc] is never read from the
/// wall clock so the file is deterministic under test.
CalendarSnapshot calendarSnapshotOf(
  Reservation reservation, {
  required String installation,
  required String spaceName,
  required String workspaceName,
  required DateTime now,
}) {
  final resource = spaceName.trim();
  return CalendarSnapshot(
    uid: calendarUidFor(
      installation: installation,
      reservationId: reservation.id,
    ),
    stampUtc: now.toUtc(),
    startUtc: reservation.startsAt.toUtc(),
    endUtc: reservation.endsAt.toUtc(),
    summary: resource.isEmpty ? workspaceName.trim() : resource,
    location: workspaceName.trim(),
    status: switch (reservation.status) {
      ReservationStatus.reserved ||
      ReservationStatus.checkedIn ||
      ReservationStatus.completed =>
        CalendarEventStatus.confirmed,
      ReservationStatus.cancelled ||
      ReservationStatus.released =>
        CalendarEventStatus.cancelled,
    },
  );
}
