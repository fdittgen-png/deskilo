// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1643 -- the calendar file format, once: an RFC 5545 file of one or several events, its instants in UTC, its lines
// folded at 75 octets without cutting a UTF-8 sequence, its text escaped. A place booking (reservation_calendar_file.dart),
// the person's calendar (me_calendar_feed.dart) and a booked class (class_calendar_file.dart, #3634) each map their own
// record onto a [CalendarSnapshot] and write it here. Why it is written by hand, and what a file never carries, is said
// where a booking is mapped. Pure Dart.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// The two statuses a booking can export as. There is no `TENTATIVE`:
/// a reservation the server holds is confirmed, and one it released is
/// cancelled — the app has no "maybe".
enum CalendarEventStatus { confirmed, cancelled }

/// Everything the file will say, decided before a byte is written.
///
/// The preview shows exactly these fields, and `save` rebuilds the file
/// from a fresh reading to compare against them, so a booking that moved
/// between preview and save is refused rather than exported stale.
final class CalendarSnapshot {
  const CalendarSnapshot({
    required this.uid,
    required this.stampUtc,
    required this.startUtc,
    required this.endUtc,
    required this.summary,
    required this.location,
    required this.status,
    this.allDay = false,
  });

  final String uid;
  final DateTime stampUtc;
  final DateTime startUtc;
  final DateTime endUtc;

  /// The booked resource — a seat, a desk, an office, a floor.
  final String summary;

  /// The venue — the workspace's name.
  final String location;
  final CalendarEventStatus status;

  /// #4735 — a date that is a whole day (an invoice's due day): [startUtc] is that day at midnight UTC, [endUtc] the
  /// day after, and the file writes them as dates.
  final bool allDay;

  /// What a retime or a cancellation changes: the fields a reimport must
  /// see. The stamp is deliberately NOT part of it — two snapshots of the
  /// same unchanged booking taken a minute apart are the same booking.
  bool sameBookingAs(CalendarSnapshot other) =>
      uid == other.uid &&
      startUtc == other.startUtc &&
      endUtc == other.endUtc &&
      summary == other.summary &&
      location == other.location &&
      status == other.status;
}

/// The product identifier every file carries (RFC 5545 §3.7.3).
@visibleForTesting
const calendarProdId = '-//DesKilo//Reservation//EN';

/// The file: one `VCALENDAR`, one `VEVENT`, CRLF line endings, every
/// content line folded at 75 octets. The text is returned as a `String`
/// whose UTF-8 encoding is the file's bytes.
String serializeCalendarFile(CalendarSnapshot snapshot) =>
    serializeCalendarEvents([snapshot]);

/// #4735 — the file for several dates: one `VCALENDAR`, one `VEVENT` per
/// snapshot, under [prodId]; a whole day is written as dates.
String serializeCalendarEvents(
  Iterable<CalendarSnapshot> events, {
  String prodId = calendarProdId,
}) {
  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:$prodId',
    for (final snapshot in events) ...[
      'BEGIN:VEVENT',
      'UID:${snapshot.uid}',
      'DTSTAMP:${formatCalendarInstant(snapshot.stampUtc)}',
      if (snapshot.allDay) ...[
        'DTSTART;VALUE=DATE:${ymd(snapshot.startUtc.toUtc())}',
        'DTEND;VALUE=DATE:${ymd(snapshot.endUtc.toUtc())}',
      ] else ...[
        'DTSTART:${formatCalendarInstant(snapshot.startUtc)}',
        'DTEND:${formatCalendarInstant(snapshot.endUtc)}',
      ],
      'SUMMARY:${escapeCalendarText(snapshot.summary)}',
      if (snapshot.location.isNotEmpty)
        'LOCATION:${escapeCalendarText(snapshot.location)}',
      'STATUS:${switch (snapshot.status) {
        CalendarEventStatus.confirmed => 'CONFIRMED',
        CalendarEventStatus.cancelled => 'CANCELLED',
      }}',
      'END:VEVENT',
    ],
    'END:VCALENDAR',
  ];
  final buffer = StringBuffer();
  for (final line in lines) {
    for (final piece in foldCalendarLine(line)) {
      buffer
        ..write(piece)
        ..write('\r\n');
    }
  }
  return buffer.toString();
}

/// `DATE-TIME` in UTC form (§3.3.5): `20260329T003000Z`. The argument is
/// converted, so a caller passing a local instant still gets `Z`.
String formatCalendarInstant(DateTime instant) {
  final utc = instant.toUtc();
  return '${ymd(utc)}T${hhmmss(utc, separator: '')}Z';
}

/// `TEXT` escaping (§3.3.11): backslash, semicolon and comma are
/// escaped, any line break becomes `\n`, and the remaining control
/// characters — which no importer needs and which would otherwise
/// smuggle a second content line into the file — are dropped.
@visibleForTesting
String escapeCalendarText(String value) {
  final out = StringBuffer();
  final runes = value.replaceAll('\r\n', '\n').replaceAll('\r', '\n').runes;
  for (final rune in runes) {
    switch (rune) {
      case 0x5C: // backslash
        out.write(r'\\');
      case 0x3B: // ;
        out.write(r'\;');
      case 0x2C: // ,
        out.write(r'\,');
      case 0x0A:
        out.write(r'\n');
      default:
        if (rune < 0x20 || rune == 0x7F) continue;
        out.writeCharCode(rune);
    }
  }
  return out.toString();
}

/// Maximum octets of a content line before its CRLF (§3.1).
@visibleForTesting
const calendarLineOctets = 75;

/// Folds one logical line into physical lines of at most 75 octets,
/// each continuation starting with a single space that counts towards
/// its 75. The cut is measured in UTF-8 BYTES and never falls inside a
/// multi-byte sequence: a continuation byte (`10xxxxxx`) is pushed to
/// the next line with its lead byte, so «é» or an emoji in a seat name
/// arrives whole.
@visibleForTesting
List<String> foldCalendarLine(String line) {
  final bytes = utf8.encode(line);
  if (bytes.length <= calendarLineOctets) return [line];
  final pieces = <String>[];
  var start = 0;
  var first = true;
  while (start < bytes.length) {
    final room = first ? calendarLineOctets : calendarLineOctets - 1;
    var end = start + room;
    if (end >= bytes.length) {
      end = bytes.length;
    } else {
      // Back up to the start of the character that would be cut.
      while (end > start && (bytes[end] & 0xC0) == 0x80) {
        end--;
      }
    }
    final piece = utf8.decode(bytes.sublist(start, end));
    pieces.add(first ? piece : ' $piece');
    first = false;
    start = end;
  }
  return pieces;
}
