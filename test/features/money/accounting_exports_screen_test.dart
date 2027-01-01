// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The log of the files handed to the accountant, at the desk: each row's menu
// says which file its actions are about, also when one period was exported twice.
import 'package:deskilo/core/ui/inline_banner.dart';
import 'package:deskilo/features/money/presentation/screens/accounting_exports_screen.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/book_profile_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/made_up_documents.dart';
import '../../helpers/pump_app.dart';

/// A file of the year 2026 in the format [formatId], made on [day].
BookExport _file(String formatId, DateTime day) => BookExport(
  id: '$formatId-${day.day}',
  formatId: formatId,
  from: DateTime(2026),
  to: DateTime(2026, 12, 31),
  sha256: 'abcdef0123456789',
  byteCount: 10,
  rowCount: 3,
  documentCount: 2,
  closedPeriod: false,
  exportedAt: day,
);

/// An invoice over 576.00 that takes off [deposit], paid before.
Invoice _invoice(int deposit) {
  const home = MadeUpHome.germany;
  return MadeUpDocument(
    home: home,
    sale: MadeUpSale.zeroRated,
    lines: [
      Sold('1', '480.00', percent: home.rates.first),
      if (deposit > 0) TakenOff(1, deposit, percent: home.rates.first),
    ],
  ).invoice;
}

void main() {
  testWidgets('the menu of a row names the period, the format and the day of its file', (tester) async {
    await pumpApp(
      tester,
      const AccountingExportsScreen(),
      size: const Size(1440, 900),
      overrides: [
        invoicingBusinessProvider.overrideWithValue((id: 'ws-1', currency: 'EUR', country: 'DE', dayOf: (d) => d)),
        invoicesProvider.overrideWith((ref) async => const []),
        memberLabelsProvider.overrideWithValue(const {}),
        bookPeriodsProvider('ws-1').overrideWith(
          (ref) async => BookPeriodsOverview(
            exports: [
              _file('datev', DateTime(2026, 12, 3, 12)),
              _file('datev', DateTime(2026, 12, 17, 12)),
              _file('gobd', DateTime(2026, 12, 3, 12)),
            ],
          ),
        ),
      ],
    );
    await tester.pumpAndSettle();
    Finder menu(String format, int day) =>
        find.byTooltip(RegExp('^More actions for .*2026 – .*2026, $format, .*\\b0?$day\\b.*2026\$'));
    expect(menu('DATEV', 3), findsOneWidget);
    expect(menu('DATEV', 17), findsOneWidget);
    expect(menu('GOBD', 3), findsOneWidget);
  });

  for (final deposit in [0, 23040]) {
    testWidgets('a file of before the repair is named when an invoice in it takes off $deposit of a deposit', (tester) async {
      await pumpApp(
        tester,
        const AccountingExportsScreen(),
        size: const Size(1440, 900),
        overrides: [
          invoicingBusinessProvider.overrideWithValue((id: 'ws-1', currency: 'EUR', country: 'DE', dayOf: (d) => d)),
          invoicesProvider.overrideWith((ref) async => [_invoice(deposit)]),
          bookProfilesProvider.overrideWith((ref) async => const []),
          memberLabelsProvider.overrideWithValue(const {}),
          bookPeriodsProvider('ws-1').overrideWith(
            (ref) async => BookPeriodsOverview(
              exports: [
                _file('datev', DateTime(2026, 12, 3, 12)),
                _file('fec', DateTime(2027, 2, 3, 12)),
              ],
            ),
          ),
        ],
      );
      await tester.pumpAndSettle();
      final notice = find.byKey(const ValueKey('accounting-exports-wrong'));
      if (deposit == 0) return expect(notice, findsNothing);
      final text = tester.widget<InlineBanner>(notice).text;
      expect(text, allOf(contains('DATEV'), isNot(contains('FEC'))));
    });
  }
}
