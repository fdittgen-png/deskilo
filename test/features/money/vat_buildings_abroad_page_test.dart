// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the VAT return says what stands in no box: the work on buildings abroad, once, and only where there is some.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/vat_declaration_rows.dart';
import 'package:deskilo/features/money/domain/vat_declaration_report.dart';
import 'package:deskilo/features/money/presentation/vat_tax_point_labels.dart';
import 'package:deskilo/features/money/presentation/widgets/vat_declaration_card.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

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
  test('the print says it in the note every template prints, and in no row', () {
    const format = AppFormat(locale: 'en', currencyCode: 'EUR');
    Map<String, Object?> printed(int abroad) => vatDeclarationReportData(
      declaration: _prepared(abroad),
      workspaceName: 'Demo',
      vatId: '',
      countryCode: 'DE',
      disclaimer: vatPrintNote(AppLocalizationsEn(), format, _prepared(abroad), 'Preparation only'),
      statusLabel: 'Prepared',
      money: format.moneyIn('EUR').formatMinor,
      date: (date) => '',
      rate: (rate) => '$rate %',
      reference: ActiveTaxReference.current,
    );
    final data = printed(4700);
    expect(data['declaration_note'], startsWith('Work on buildings abroad: €47.00 before VAT.'));
    expect(data['declaration_note'], endsWith('Preparation only'));
    expect('${{...data}..remove('declaration_note')}', isNot(contains('47.00')));
    expect(printed(0)['declaration_note'], 'Preparation only');
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('the page with the boxes says it above them at ${width.toInt()}', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final workspace = FakeWorkspaceRepository.withWorkspace();
      workspace.workspaces[0] = workspace.workspaces[0].copyWith(vatRegime: 'vat_registered');
      await tester.pumpWidget(ProviderScope(
        overrides: standardTestOverrides(money: DemoMoney()..vatDeclarations.add(_prepared(4700)), workspace: workspace),
        child: const DeskiloApp(),
      ));
      await tester.pumpAndSettle();
      unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/vat-declarations/sep'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('vat-return-abroad')), findsOneWidget);
      expect(find.textContaining('47.00'), findsOneWidget, reason: 'and in no box');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a line names the kinds only a return knows in words', (tester) async {
    final prepared = VatDeclaration(
      id: 'sep',
      workspaceId: 'ws',
      periodStart: DateTime(2026, 9),
      periodEnd: DateTime(2026, 9, 30),
      status: 'prepared',
      lines: const [
        VatDeclarationLine(percent: 0, category: vatDomesticReverseCategory, grossCents: 5000, netCents: 5000, vatCents: 0, invoiceCount: 1),
        VatDeclarationLine(percent: 0, category: vatDomesticZeroCategory, grossCents: 700, netCents: 700, vatCents: 0, invoiceCount: 1),
      ],
      totalNetCents: 5700,
      totalVatCents: 0,
      currency: 'EUR',
      invoiceCount: 2,
      createdAt: DateTime.utc(2026, 10),
    );
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: SingleChildScrollView(
          child: VatDeclarationCard(
            row: VatDeclarationRow(prepared),
            statusLabel: 'Prepared',
            lineNote: (_) => '',
            actions: const SizedBox.shrink(),
          ),
        ),
      ),
    ));
    expect(find.textContaining('reverse charge at home'), findsOneWidget);
    expect(find.textContaining('taxed at 0 %'), findsOneWidget);
    expect(find.textContaining('domestic_'), findsNothing);
  });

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
