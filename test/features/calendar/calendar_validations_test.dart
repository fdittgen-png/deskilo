// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #843 — the calendar carried eleven kinds and none of them was a
// validation. A decision that released or refused an invoice, a refund
// or a deletion left no mark on the timeline. It does now, and it sits
// at the moment of the DECISION rather than of the event: the two are
// often days apart, and "when was this released" is the question.
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/features/calendar/presentation/calendar_entry_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/board_finders.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/business_calendar.dart';

CalendarItem _decision({required bool accepted, String type = 'expense'}) => CalendarItem(
  kind: CalendarKind.validation,
  id: 'dec-1',
  at: DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, 15),
  memberId: 'member-2',
  title: '$type.${accepted ? 'validated' : 'refused'}',
  status: accepted ? 'accept' : 'reject',
  link: const EventLink('evt-1'),
);

void main() {
  test('the kind belongs to the activity family, not to money', () {
    expect(CalendarKind.validation.group, CalendarGroup.activity);
    expect(CalendarKind.validation.isMoney, isFalse);
    expect(CalendarKind.fromWire('validation'), CalendarKind.validation);
  });

  test('an accepted decision reads as validated, a refused one as refused, and both name what was decided', () {
    final l10n = AppLocalizationsEn();
    String title({required bool accepted}) =>
        calendarEntryTitle(l10n, _decision(accepted: accepted), noteText: (body) => body);
    expect(title(accepted: true), allOf(contains('Validated'), contains('Expense')));
    expect(title(accepted: false), allOf(contains('Refused'), contains('Expense')));
  });

  for (final wanted in const [true, false]) {
    testWidgets('decisions are ${wanted ? '' : 'not '}among the kinds of a business that '
        '${wanted ? 'wants' : 'does not want'} them in its calendar', (tester) async {
      await pumpBusinessCalendar(tester, flags: {'calendarValidations': wanted}, size: const Size(390, 844));
      await pressBoardTool(tester, 'filters');
      expect(find.byKey(const ValueKey('calendar-kind-validation')), wanted ? findsOneWidget : findsNothing);
    });
  }
}
