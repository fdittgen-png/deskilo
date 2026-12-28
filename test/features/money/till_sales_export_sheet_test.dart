// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet of the accounting export says which sales at the till are in none of its files: those of the year for every
// file, those of its own month beside the French sales report, and those of the book's year and issuer where they differ.
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accounting_format.dart';
import 'package:deskilo/features/money/presentation/accounting_export_till_sales.dart';
import 'package:deskilo/features/money/presentation/widgets/accounting_export_sheet.dart';
import 'package:deskilo/features/money/providers/fr_report_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A till that sold 40 times in the year, 3 of them in May.
class _Till implements TillSalesLeftOutReader {
  final asked = <TillSalesPeriod>{};

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async {
    asked.add(period);
    final sales = period.from == DateTime(2026, 5) ? 3 : 40;
    return [(currency: 'EUR', sales: sales, salesMinor: sales * 100, corrections: 0, correctionsMinor: 0)];
  }
}

/// An invoice issued on [day].
Invoice _invoice(DateTime day) => Invoice(
  id: 'i-${day.month}',
  workspaceId: 'w',
  memberId: 'm-1',
  number: 'F-${day.month}',
  issuedAt: day,
  period: '2026-05',
  title: 'May',
  lines: const [],
  totalCents: 1000,
  currency: 'EUR',
  memberName: 'Payer One',
  memberAddress: '',
  workspaceName: 'Test Space',
  workspaceAddress: '',
  issuerName: 'M',
  signature: 's',
);

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('the year above the files, the month beside the French sales report, at ${width.toInt()}', (tester) async {
      tester.view
        ..physicalSize = Size(width, 1400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final till = _Till();
      final chosen = <DateTime>[];
      final invoices = [_invoice(DateTime.utc(2026, 2, 3)), _invoice(DateTime.utc(2026, 5, 20))];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            frReportMonthsProvider.overrideWith((ref, _) async => (months: [DateTime(2026, 5), DateTime(2026, 2)])),
            tillSalesLeftOutReaderProvider.overrideWithValue(till),
            enabledFeatureKeysProvider.overrideWithValue(const {}),
            myPermissionsProvider.overrideWithValue(const {}),
            sitesProvider.overrideWith((ref) async => const []),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAccountingExportSheet(
                  context,
                  formats: formatsFor('FR', reference: ActiveTaxReference.current),
                  tillSales: (
                    files: ExportTillSales(workspaceId: 'w', year: 2026, invoices: invoices),
                    salesReport: SalesReportMonth(workspaceId: 'w', invoices: invoices, onMonth: chosen.add),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('40 sales at the till'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(AccountingFormatTile), matching: find.textContaining('3 sales at the till')),
        findsOneWidget,
      );
      expect(till.asked, {
        (workspaceId: 'w', from: DateTime(2026), to: DateTime(2026, 12, 31), issuerSiteId: null),
        (workspaceId: 'w', from: DateTime(2026, 5), to: DateTime(2026, 5, 31), issuerSiteId: null),
      });

      // the line follows the month that is chosen
      await tester.tap(find.byKey(const ValueKey('sales-report-month')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sales-report-month-2026-02')).last);
      await tester.pumpAndSettle();
      expect(chosen, [DateTime(2026, 2)]);
      expect(till.asked, contains((workspaceId: 'w', from: DateTime(2026, 2), to: DateTime(2026, 2, 28), issuerSiteId: null)));
      expect(
        find.descendant(of: find.byType(AccountingFormatTile), matching: find.textContaining('40 sales at the till')),
        findsOneWidget,
      );
    });
  }
}
