// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the booking sheet's rules, apart from its state.
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet/booking_sheet_rules.dart';
import 'package:flutter_test/flutter_test.dart';

const _me = (id: 'm-me', name: 'Me');
const _ana = (id: 'm-ana', name: 'Ana');

DateTime _t(int hour, [int minute = 0]) => DateTime.utc(2026, 9, 3, hour, minute);

void main() {
  group('whose booking it starts as (#638)', () {
    test('me, with no roster or a roster I am part of', () {
      expect(initialBookingSubject(const [], 'm-me'), 'm-me');
      expect(initialBookingSubject(const [_ana, _me], 'm-me'), 'm-me');
    });
    test('the first candidate, when the roster leaves me out', () {
      expect(initialBookingSubject(const [_ana], 'm-me'), 'm-ana');
    });
  });

  test('the subject is shown when there is a choice, or the only one is not me', () {
    expect(offersBookingSubjectChoice(const [], 'm-me'), isFalse);
    expect(offersBookingSubjectChoice(const [_me], 'm-me'), isFalse);
    expect(offersBookingSubjectChoice(const [_ana], 'm-me'), isTrue);
    expect(offersBookingSubjectChoice(const [_me, _ana], 'm-me'), isTrue);
  });

  group('the live window (#772, #2016)', () {
    final window = (start: _t(9), end: _t(12));
    test('a walk-up never is', () {
      expect(bookingWindowIsLive(window, walkUp: true, now: _t(10), opened: true), isFalse);
    });
    test('without a known now, what the caller saw stands', () {
      expect(bookingWindowIsLive(window, walkUp: false, now: null, opened: true), isTrue);
      expect(bookingWindowIsLive(window, walkUp: false, now: null, opened: false), isFalse);
    });
    test('with now, the edited window decides: start included, end excluded', () {
      expect(bookingWindowIsLive(window, walkUp: false, now: _t(9), opened: false), isTrue);
      expect(bookingWindowIsLive(window, walkUp: false, now: _t(12), opened: true), isFalse);
      expect(bookingWindowIsLive(window, walkUp: false, now: _t(8, 59), opened: true), isFalse);
    });
  });

  group('the longest grid duration (#574)', () {
    test("floored to the step, up to the day's last slot", () {
      expect(longestGridMinutes(_t(22), cap: null, lastSlot: _t(23, 45), step: 30), 90);
    });
    test('the next booking caps it before the last slot', () {
      expect(longestGridMinutes(_t(10), cap: _t(11, 20), lastSlot: _t(23, 45), step: 15), 75);
    });
    test('a cap after the last slot does not lengthen it', () {
      expect(longestGridMinutes(_t(23), cap: _t(23, 59), lastSlot: _t(23, 45), step: 15), 45);
    });
  });

  test('the slider moves in whole grid steps', () {
    expect(gridMinutesOf(52, 15), 45);
    expect(gridMinutesOf(53, 15), 60);
  });

  group('a picked until', () {
    test('after the start, it stands', () {
      expect(endAfterUntilPick(_t(12), start: _t(9), cap: null), _t(12));
    });
    test('not after the start, it is the next day', () {
      expect(endAfterUntilPick(_t(8), start: _t(9), cap: null), DateTime.utc(2026, 9, 4, 8));
    });
    test('it never passes the next booking', () {
      expect(endAfterUntilPick(_t(14), start: _t(9), cap: _t(11)), _t(11));
    });
  });

  test('a picked from keeps the end, unless the window would be empty', () {
    ({DateTime start, DateTime end}) from(DateTime start, {DateTime? cap}) => windowAfterFromPick(
      start,
      window: (start: _t(10), end: _t(12)),
      cap: cap,
      lastSlot: _t(23, 45),
      slot: const Duration(minutes: 15),
    );
    expect(from(_t(18)), (start: _t(18), end: _t(20)), reason: 'the length stays');
    expect(from(_t(8)), (start: _t(8), end: _t(10)));
    expect(from(_t(13), cap: _t(14)), (start: _t(13), end: _t(14)), reason: 'up to the next booking');
    expect(from(_t(15), cap: _t(14)), (start: _t(15), end: _t(17)), reason: 'a booking before it limits nothing');
    expect(from(_t(23)), (start: _t(23), end: _t(23, 45)), reason: 'up to the end of the day');
    expect(from(_t(12), cap: _t(12, 5)),
        (start: _t(12), end: _t(12, 15)));
  });
}
