// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A row of the account's history says where an invoice stands now and its day once, written as a date.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/account_activity.dart';
import 'package:deskilo/features/money/presentation/widgets/host_activity.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The answer of a server for one invoice of 120.00; [more] is what it says beyond the older servers.
AccountActivity _row({String description = 'October', int amount = 12000, String status = 'issued', Map<String, Object?> more = const {}}) =>
    AccountActivity.fromJson({
      'id': 'i',
      'workspace_id': 'w',
      'workspace_name': 'W',
      'occurred_at': '2026-11-05T10:00:00Z',
      'reference': 'INV-7',
      'description': description,
      'currency': 'EUR',
      'status': status,
      'amount_cents': amount,
      ...more,
    });

void main() {
  setUpAll(() => initializeDateFormatting('en'));
  const format = AppFormat(locale: 'en', currencyCode: 'EUR');
  final en = AppLocalizationsEn();
  String state(AccountActivity row) => activityStateText(en, row, format);

  test('the state is the present one: paid, a part left, nothing left, still whole', () {
    expect(state(_row(more: {'still_due_cents': 0, 'paid_in_full': true})), 'Invoice paid');
    expect(state(_row(more: {'still_due_cents': 7000, 'paid_in_full': false})), 'Invoice issued, €70.00 left to pay');
    expect(state(_row(more: {'still_due_cents': 0, 'paid_in_full': false})), 'Nothing left to pay');
    expect(state(_row(more: {'still_due_cents': 12000, 'paid_in_full': false})), 'Invoice issued');
  });

  test('a server that does not say it, a voided invoice and a credit note keep their words', () {
    expect(state(_row()), 'Invoice issued');
    expect(state(_row(status: 'voided')), en.accountInvoiceVoided);
    expect(state(_row(amount: -2000, more: {'credits_invoice': true})), en.accountCreditNoteIssued);
  });

  test('the row keeps the state when it learns its installation', () {
    final row = _row(more: {'still_due_cents': 0, 'paid_in_full': true}).onInstallation('here');
    expect(state(row), 'Invoice paid');
  });

  test('a raw month is written as a month, a raw day is left out', () {
    expect(activityDescription(en, _row(description: '2026-10'), format), 'October 2026');
    expect(activityDescription(en, _row(description: '2026-11-05'), format), '');
    expect(activityDescription(en, _row(description: 'Desk, October'), format), 'Desk, October');
  });

  test('a payment at the till is said in the language of the screen', () {
    final row = _row(description: 'Till payment R-12 of invoice INV-7', status: 'confirmed');
    expect(paymentDescription(AppLocalizationsFr(), row), 'Paiement R-12 en caisse pour la facture INV-7');
  });

  testWidgets('the line says the day once', (tester) async {
    late String line;
    await pumpApp(
      tester,
      Builder(
        builder: (context) {
          line = activityLine(context, en, _row(description: '2026-11-05', more: {'still_due_cents': 0, 'paid_in_full': true}));
          return const SizedBox();
        },
      ),
      overrides: standardTestOverrides(),
    );
    expect(line, isNot(contains('2026-11-05')));
    expect('2026'.allMatches(line), hasLength(1));
    expect(line, contains('Invoice paid'));
  });
}
