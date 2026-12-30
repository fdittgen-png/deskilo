// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A service taken after its month was billed: its line in the list says the day it was taken on and the bill that takes it.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  String line(Map<String, Object?> more) => eventLine(
        AppLocalizationsEn(),
        WorkspaceEvent(
          id: 'e',
          workspaceId: 'w',
          type: EventType.serviceCharge,
          action: EventAction.created,
          actorMemberId: 'clara',
          subjectMemberId: 'clara',
          payload: {'name': 'Coffee', 'quantity': 1, 'amount_cents': 250, ...more},
          status: EventStatus.applied,
          createdAt: DateTime.utc(2027, 1, 20),
        ),
        const {'clara': 'Clara'},
        const {},
        MoneyFormat('EUR', locale: 'en'),
        format: const AppFormat(locale: 'en', currencyCode: 'EUR'),
      );

  test('the day it was taken and the month of the bill are said', () {
    final said = line({'period': '2027-02', 'day': '2027-01-20', 'wanted_period': '2027-01'});
    expect(said, contains('on the bill for February 2027'));
    expect(said, contains('taken on '));
  });

  test('a service on the bill of its own month says nothing of a bill', () {
    expect(line({'period': '2027-01', 'day': '2027-01-20'}), isNot(contains('on the bill for')));
  });
}
