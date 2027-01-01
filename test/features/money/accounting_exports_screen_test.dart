// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The log of the files handed to the accountant: a file is named by the words the person chose its format by, in the
// five languages, on a phone and at the desk, never by the format's identifier; at the desk each row's menu says which
// file its actions are about, also when one period was exported twice.
import 'package:deskilo/core/ui/inline_banner.dart';
import 'package:deskilo/features/money/domain/accounting_export_formats.dart';
import 'package:deskilo/features/money/presentation/screens/accounting_exports_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/accounting_export_sheet.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/book_profile_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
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

Future<void> _open(WidgetTester tester, List<BookExport> files, {required Size size, Locale? locale}) async {
  await pumpApp(
    tester,
    const AccountingExportsScreen(),
    size: size,
    locale: locale,
    overrides: [
      invoicingBusinessProvider.overrideWithValue((id: 'ws-1', currency: 'EUR', country: 'DE', dayOf: (d) => d)),
      invoicesProvider.overrideWith((ref) async => const []),
      memberLabelsProvider.overrideWithValue(const {}),
      bookPeriodsProvider('ws-1').overrideWith((ref) async => BookPeriodsOverview(exports: files)),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(390, 844), Size(1280, 900)]) {
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('a file is named as it was chosen at ${size.width.toInt()} px in $locale', (tester) async {
        final l10n = lookupAppLocalizations(locale);
        await _open(
          tester,
          [_file('accountant_csv', DateTime(2026, 12, 3, 12)), _file('withdrawn_format', DateTime(2026, 12, 4, 12))],
          size: size,
          locale: locale,
        );
        expect(find.text(l10n.invoiceExportAccountantCsv), findsOneWidget);
        expect(find.textContaining(RegExp('accountant_csv', caseSensitive: false)), findsNothing);
        expect(find.textContaining(RegExp('withdrawn_format', caseSensitive: false)), findsNothing);
        expect(find.text(l10n.accountingExportsFormatOther), findsOneWidget, reason: 'a format nobody offers any more is said in words');
      });
    }
  }

  test('every format an export can be made in has its name in the log', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(exportFormats, isNotEmpty);
    for (final f in exportFormats) {
      expect(accountingFormatNameOf(l10n, f.id), accountingFormatName(l10n, f), reason: f.id);
      expect(accountingFormatNameOf(l10n, f.id), isNot(f.id));
    }
  });

  testWidgets('the menu of a row names the period, the format and the day of its file', (tester) async {
    await _open(tester, [
      _file('datev', DateTime(2026, 12, 3, 12)),
      _file('datev', DateTime(2026, 12, 17, 12)),
      _file('gobd', DateTime(2026, 12, 3, 12)),
    ], size: const Size(1440, 900));
    Finder menu(String format, int day) =>
        find.byTooltip(RegExp('^More actions for .*2026 – .*2026, ${RegExp.escape(format)}, .*\\b0?$day\\b.*2026\$'));
    expect(menu('DATEV (Buchungsstapel)', 3), findsOneWidget);
    expect(menu('DATEV (Buchungsstapel)', 17), findsOneWidget);
    expect(menu('GoBD data access (Z3)', 3), findsOneWidget);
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
