// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the VAT return says what stands in no box: the work on buildings abroad, once, and only where there is some.
import 'package:deskilo/features/money/application/vat_declaration_rows.dart';
import 'package:deskilo/features/money/presentation/widgets/vat_declaration_card.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A prepared September return, with [abroad] cents of work on buildings abroad beside a sale at home.
VatDeclaration _prepared(int abroad) => VatDeclaration(
  id: 'sep',
  workspaceId: 'ws',
  periodStart: DateTime(2026, 9),
  periodEnd: DateTime(2026, 9, 30),
  status: 'prepared',
  lines: [
    const VatDeclarationLine(percent: 20, category: 'S', grossCents: 12000, netCents: 10000, vatCents: 2000, invoiceCount: 1),
    if (abroad != 0) VatDeclarationLine(percent: 0, category: vatAbroadCategory, grossCents: abroad, netCents: abroad, vatCents: 0, invoiceCount: 1),
  ],
  totalNetCents: 10000,
  totalVatCents: 2000,
  currency: 'EUR',
  invoiceCount: 1,
  createdAt: DateTime.utc(2026, 10),
);

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('the return says the work abroad on one line at ${width.toInt()}', (tester) async {
      tester.view
        ..physicalSize = Size(width, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Future<void> show(int abroad) => tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: VatDeclarationCard(
              row: VatDeclarationRow(_prepared(abroad)),
              statusLabel: 'Prepared',
              lineNote: (_) => '',
              actions: const SizedBox.shrink(),
            ),
          ),
        ),
      ));

      await show(4700);
      expect(find.textContaining('Work on buildings abroad: €47.00 before VAT.'), findsOneWidget);
      expect(find.textContaining('47.00'), findsOneWidget, reason: 'the amount stands on that line alone');
      expect(find.textContaining('is in no box of this return'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await show(0);
      expect(find.byKey(const ValueKey('vat-decl-abroad-sep')), findsNothing);
    });
  }
}
