// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The log of the files handed to the accountant, at the desk: each row's menu
// says which file its actions are about, also when one period was exported twice.
import 'package:deskilo/features/money/presentation/screens/accounting_exports_screen.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
