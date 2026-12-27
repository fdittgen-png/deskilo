// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The calendar's address: what it names comes back as it was written, the words of older links still lead somewhere, and
// what is no day, no view or no tab is left to the page.
import 'package:deskilo/app/calendar/calendar_address.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

CalendarAddress _of(String location) => CalendarAddress.parse(Uri.parse(location).queryParameters);

void main() {
  test('an address reads back what it wrote', () {
    final written = CalendarAddress(
      tab: CalendarTab.places,
      day: Day.of(2026, 5, 13),
      period: BoardPeriod.threeDays,
      form: BoardForm.resources,
      bookingId: 'b 1',
      memberId: 'm&1',
    ).location;
    expect(written, '/calendar?board=places&view=three_days&day=2026-05-13&mode=resources&res=b+1&member=m%261');
    final read = _of(written);
    expect(
      (read.tab, read.day, read.period, read.form),
      (CalendarTab.places, Day.of(2026, 5, 13), BoardPeriod.threeDays, BoardForm.resources),
    );
    expect((read.bookingId, read.memberId), ('b 1', 'm&1'));
  });

  test('an address names one place by its kind and id, and leaves out what is none', () {
    const place = (kind: 'desk', id: 'd 1');
    final written = const CalendarAddress(tab: CalendarTab.places, place: place).location;
    expect(_of(written).place, place);
    // a place alone is one of the places
    expect(_of('/calendar?place=site:s').tab, CalendarTab.places);
    for (final none in ['desk', 'desk:', 'planet:x', '']) {
      expect(_of('/calendar?place=$none').place, isNull, reason: none);
    }
  });

  test('nothing named is left to the page', () {
    final read = _of('/calendar');
    expect(
      (read.tab, read.day, read.period, read.form, read.bookingId, read.memberId),
      (null, null, null, null, null, null),
    );
    expect(const CalendarAddress().location, '/calendar');
  });

  test('older links lead where they led', () {
    expect(_of('/calendar?view=alerts').tab, CalendarTab.alerts, reason: 'the bell and /events');
    expect(_of('/calendar?view=week&mode=alerts').tab, CalendarTab.alerts);
    expect(_of('/calendar?board=sessions&day=2026-05-13').tab, CalendarTab.sessions);
    final booking = _of('/calendar?view=week&day=2026-05-13&res=b1');
    expect((booking.tab, booking.period, booking.bookingId), (CalendarTab.places, BoardPeriod.week, 'b1'));
    final table = _of('/calendar?view=month&mode=table');
    expect((table.tab, table.period, table.form), (CalendarTab.places, BoardPeriod.month, BoardForm.list));
    final agenda = _of('/calendar?mode=agenda');
    expect((agenda.tab, agenda.period, agenda.form), (CalendarTab.mine, BoardPeriod.month, BoardForm.list));
  });

  test('what is no day and no word says nothing', () {
    for (final wrong in ['2026-02-30', '13.05.2026', 'today', '']) {
      expect(_of('/calendar?day=$wrong').day, isNull, reason: wrong);
    }
    final read = _of('/calendar?board=kitchen&view=year&mode=cube&res=&member=');
    expect((read.tab, read.period, read.form, read.bookingId, read.memberId), (null, null, null, null, null));
  });
}
