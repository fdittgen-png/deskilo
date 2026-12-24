// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A calendar file is the same byte for byte for the same facts, no line is longer than 75 octets, and no text of an
// entry can break out of its line.
import 'dart:convert';

import 'package:schedule_board_core/schedule_board_core.dart';
import 'package:test/test.dart';

import 'paris.dart';

/// Reads a file back as an importer does: unfolds the lines, then takes the properties of each event.
List<Map<String, String>> eventsIn(String file) {
  final events = <Map<String, String>>[];
  for (final line in file.replaceAll('\r\n ', '').split('\r\n')) {
    if (line == 'BEGIN:VEVENT') events.add({});
    final colon = line.indexOf(':');
    if (events.isNotEmpty && colon > 0) events.last[line.substring(0, colon)] = line.substring(colon + 1);
  }
  return events;
}

void main() {
  final stamp = DateTime.utc(2026, 2, 1, 8);
  ICalEvent event({
    String title = 'Yoga',
    String place = '',
    String notes = '',
    bool allDay = false,
    bool busy = true,
  }) => ICalEvent(
    uid: 'a@b',
    start: allDay ? DateTime.utc(2026, 2, 3) : DateTime.utc(2026, 2, 3, 17, 30),
    end: allDay ? DateTime.utc(2026, 2, 5) : DateTime.utc(2026, 2, 3, 18, 30),
    title: title,
    place: place,
    notes: notes,
    allDay: allDay,
    busy: busy,
  );
  String write(List<ICalEvent> events, {String name = ''}) =>
      writeICalendar(events, productId: '-//X//Y//EN', stamp: stamp, name: name);

  test('one event, byte for byte', () {
    expect(
      write([event(place: 'Studio A')]),
      'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//X//Y//EN\r\n'
      'BEGIN:VEVENT\r\nUID:a@b\r\nDTSTAMP:20260201T080000Z\r\nDTSTART:20260203T173000Z\r\nDTEND:20260203T183000Z\r\n'
      'SUMMARY:Yoga\r\nLOCATION:Studio A\r\nSTATUS:CONFIRMED\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n',
    );
  });

  test('a moment has no end: one that equals its start is not allowed', () {
    final at = DateTime.utc(2026, 2, 3, 9);
    final read = eventsIn(write([ICalEvent(uid: 'a@b', start: at, end: at, title: 'Reminder')])).single;
    expect((read['DTSTART'], read.containsKey('DTEND')), ('20260203T090000Z', false));
  });

  test('whole days are dates, the last one excluded, and need not count as taken', () {
    final read = eventsIn(write([event(allDay: true, busy: false)])).single;
    expect(
      (read['DTSTART;VALUE=DATE'], read['DTEND;VALUE=DATE'], read['TRANSP']),
      ('20260203', '20260205', 'TRANSPARENT'),
    );
  });

  test('text cannot break out of its line', () {
    final file = write([event(title: 'A, B; C\\D\r\nSTATUS:CANCELLED\u0007', notes: 'one\ntwo')], name: 'Me, all');
    final read = eventsIn(file).single;
    expect(read['SUMMARY'], r'A\, B\; C\\D\nSTATUS:CANCELLED');
    expect((read['DESCRIPTION'], read['STATUS']), (r'one\ntwo', 'CONFIRMED'));
    expect(file, contains(r'X-WR-CALNAME:Me\, all'));
  });

  test('no line is longer than 75 octets and no character is cut', () {
    final title = 'Séance de méditation 🧘 à l’étage — ' * 6;
    final file = write([event(title: title)]);
    for (final line in file.split('\r\n')) {
      expect(utf8.encode(line).length, lessThanOrEqualTo(75));
    }
    expect(eventsIn(file).single['SUMMARY'], title);
  });

  test('a line of exactly 75 octets stays whole, and a fold moves back to the start of a character', () {
    List<String> lines(String title) =>
        write([event(title: title)]).split('\r\n').skipWhile((line) => !line.startsWith('SUMMARY')).toList();
    expect(lines('x' * 67).first, 'SUMMARY:${'x' * 67}');
    // eight octets of name and two for each é: the 75th octet would be the second half of the 34th
    expect(lines('é' * 40).take(2), ['SUMMARY:${'é' * 33}', ' ${'é' * 7}']);
  });

  test('the same facts are the same event', () {
    expect(event(), event());
    expect(event().hashCode, event().hashCode);
    expect(event(), isNot(event(place: 'Studio B')));
  });

  test('a board gives what it shows: the days asked for, whole days as dates, the state as it is', () {
    const zone = Paris();
    final sunday = Day.of(2026, 3, 29);
    BoardItem<int> item(int id, Day day, {int days = 0, ItemStatus status = ItemStatus.confirmed}) => BoardItem(
      id: '$id',
      title: 'Item $id',
      detail: 'Mila',
      status: status,
      placement: days > 0
          ? Placement(start: zone.instantOf(day, 0), end: zone.instantOf(day + days, 0), allDay: true)
          : Placement(start: zone.instantOf(day, 600), end: zone.instantOf(day, 660), resourceId: 'a'),
      data: id,
    );
    final events = eventsOf(
      [
        item(1, sunday + 1, status: ItemStatus.waiting),
        item(2, sunday, days: 2),
        item(3, sunday + 7),
        item(4, sunday, status: ItemStatus.cancelled),
      ],
      days: DayRange(sunday, sunday + 6),
      zone: zone,
      uid: (item) => '${item.id}@studio',
      place: (item) => item.placement.resourceId == 'a' ? 'Studio A' : '',
    );
    expect([for (final event in events) event.uid], ['2@studio', '4@studio', '1@studio']);
    final read = eventsIn(write(events));
    expect((read[0]['DTSTART;VALUE=DATE'], read[0]['DTEND;VALUE=DATE']), ('20260329', '20260331'));
    expect(
      (read[1]['DTSTART'], read[1]['STATUS'], read[1]['TRANSP']),
      ('20260329T080000Z', 'CANCELLED', 'TRANSPARENT'),
    );
    expect((read[2]['DTSTART'], read[2]['STATUS'], read[2]['LOCATION']), ('20260330T080000Z', 'TENTATIVE', 'Studio A'));
  });
}
