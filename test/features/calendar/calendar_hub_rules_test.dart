// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which kinds of entries a person's calendar asks for, and in which order it offers them.
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/features/calendar/presentation/screens/calendar_hub/calendar_hub_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the kinds asked for', () {
    test('a choice is asked as chosen', () {
      expect(askedCalendarKinds({CalendarKind.reservation}, validations: false), {CalendarKind.reservation});
    });
    test('with decisions on the timeline, no choice asks for everything the workspace offers', () {
      expect(askedCalendarKinds(null, validations: true), isNull);
    });
    test('with decisions off, the query never asks for them (#843)', () {
      final asked = askedCalendarKinds(null, validations: false)!;
      expect(asked, isNot(contains(CalendarKind.validation)));
      expect(asked, isNot(contains(CalendarKind.project)));
      expect(asked.length, CalendarKind.values.length - 2);
    });
    test('the projects\' work is the app\'s to read: never asked of the server (#5012)', () {
      expect(askedCalendarKinds({CalendarKind.session, CalendarKind.project}, validations: true), {CalendarKind.session});
      expect(askedCalendarKinds({CalendarKind.project}, validations: true), isEmpty);
    });
  });

  test('the projects\' chip stands directly beside the classes\' chip; every kind has its one chip (#5012)', () {
    expect(calendarChipOrder.toSet(), CalendarKind.values.toSet());
    expect(calendarChipOrder, hasLength(CalendarKind.values.length));
    expect(calendarChipOrder[calendarChipOrder.indexOf(CalendarKind.session) + 1], CalendarKind.project);
  });
}
