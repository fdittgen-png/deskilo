// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'day.dart';
import 'item.dart';
import 'zone.dart';

enum ICalStatus { confirmed, tentative, cancelled }

/// One event of an iCalendar file, decided before a byte is written. Two events are equal when a calendar that imports
/// both would show the same.
final class ICalEvent {
  ICalEvent({
    required this.uid,
    required DateTime start,
    required DateTime end,
    required this.title,
    this.place = '',
    this.notes = '',
    this.status = ICalStatus.confirmed,
    this.allDay = false,
    this.busy = true,
  }) : start = _utc(start),
       end = _utc(end);

  /// The same for the same record in every export, so a second import changes the event instead of adding one.
  final String uid;

  /// In UTC, whatever clock the host read it on.
  final DateTime start;

  /// Excluded, as in the file.
  final DateTime end;
  final String title;
  final String place;
  final String notes;
  final ICalStatus status;

  /// Whole days: [start] and [end] are midnights in UTC and are written as dates.
  final bool allDay;

  /// Whether the time counts as taken in the reader's calendar.
  final bool busy;

  (String, DateTime, DateTime, String, String, String, ICalStatus, bool, bool) get _value =>
      (uid, start, end, title, place, notes, status, allDay, busy);

  static DateTime _utc(DateTime at) => DateTime.fromMicrosecondsSinceEpoch(at.microsecondsSinceEpoch, isUtc: true);

  @override
  bool operator ==(Object other) => other is ICalEvent && other._value == _value;

  @override
  int get hashCode => _value.hashCode;
}

/// [items] as events, those on [days] and no other, in the order of their time: what a person sees is what the file holds.
/// [uid] names each record the same in every file, [place] says where it is.
List<ICalEvent> eventsOf<T>(
  Iterable<BoardItem<T>> items, {
  required DayRange days,
  required BoardZone zone,
  required String Function(BoardItem<T> item) uid,
  String Function(BoardItem<T> item)? place,
}) {
  DateTime end(BoardItem<T> item, DayRange own) => item.placement.allDay ? (own.last + 1).utcMidnight : item.end;
  return [
    for (final item in items)
      if (daysOf(item.start, item.end, zone) case final own when own.first <= days.last && own.last >= days.first)
        ICalEvent(
          uid: uid(item),
          start: item.placement.allDay ? own.first.utcMidnight : item.start,
          end: end(item, own),
          allDay: item.placement.allDay,
          title: item.title,
          place: place?.call(item) ?? '',
          notes: item.detail,
          status: switch (item.status) {
            ItemStatus.confirmed => ICalStatus.confirmed,
            ItemStatus.waiting => ICalStatus.tentative,
            ItemStatus.cancelled => ICalStatus.cancelled,
          },
          busy: item.status != ItemStatus.cancelled,
        ),
  ]..sort((a, b) => a.start.compareTo(b.start));
}

/// [events] as one RFC 5545 file, which Apple Calendar, the iPhone, Outlook and Google Calendar import: instants in UTC,
/// lines ended by CRLF and folded at 75 octets, text escaped. [name] is what a calendar made from the file is called.
/// Encode the text as UTF-8.
String writeICalendar(
  Iterable<ICalEvent> events, {
  required String productId,
  required DateTime stamp,
  String name = '',
}) {
  final lines = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:$productId',
    if (name.isNotEmpty) 'X-WR-CALNAME:${_text(name)}',
    for (final event in events) ...[
      'BEGIN:VEVENT',
      'UID:${event.uid}',
      'DTSTAMP:${iCalInstant(stamp)}',
      if (event.allDay) ...[
        'DTSTART;VALUE=DATE:${iCalInstant(event.start).substring(0, 8)}',
        'DTEND;VALUE=DATE:${iCalInstant(event.end).substring(0, 8)}',
      ] else ...[
        'DTSTART:${iCalInstant(event.start)}',
        // an end must be later than its start (§3.8.2.2): a moment has none
        if (event.end.isAfter(event.start)) 'DTEND:${iCalInstant(event.end)}',
      ],
      'SUMMARY:${_text(event.title)}',
      if (event.place.isNotEmpty) 'LOCATION:${_text(event.place)}',
      if (event.notes.isNotEmpty) 'DESCRIPTION:${_text(event.notes)}',
      'STATUS:${event.status.name.toUpperCase()}',
      if (!event.busy) 'TRANSP:TRANSPARENT',
      'END:VEVENT',
    ],
    'END:VCALENDAR',
  ];
  return lines.map((line) => '${_fold(line)}\r\n').join();
}

/// `20260329T003000Z`.
String iCalInstant(DateTime instant) =>
    '${instant.toUtc().toIso8601String().substring(0, 19).replaceAll(RegExp('[-:]'), '')}Z';

/// TEXT (§3.3.11): backslash, semicolon and comma escaped, a line break as `\n`, other control characters dropped, for
/// they could smuggle a line of their own into the file.
String _text(String value) => value
    .replaceAll(RegExp(r'\r\n?'), '\n')
    .replaceAll(r'\', r'\\')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll('\n', r'\n')
    .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '');

/// Pieces of at most 75 octets (§3.1), each but the first behind a space that counts, never cut inside a character.
String _fold(String line) {
  final out = StringBuffer();
  var room = 75;
  for (final rune in line.runes) {
    final character = String.fromCharCode(rune);
    final octets = utf8.encode(character).length;
    if (octets > room) {
      out.write('\r\n ');
      room = 74;
    }
    out.write(character);
    room -= octets;
  }
  return out.toString();
}
