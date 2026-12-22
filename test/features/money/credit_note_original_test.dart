// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 -- a credit note of an issued invoice (its lines carry their exact
// commercial facts) opens as a PDF, the original it is kept as, with the CII
// that states its lines (#4162). Its UBL download and its Peppol and
// FatturaPA sends state them too; a line no format can state (a unit without
// its UN/ECE code) is refused in words, never with the generic error.
import 'package:deskilo/core/demo/data/money/demo_invoice_original_repository.dart';
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/trace/guarded.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/application/invoice_originals.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo/features/money/presentation/document_policies.dart';
import 'package:deskilo/features/money/presentation/invoice_original_document.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/real_async.dart';
import '../../helpers/test_workspace_context.dart';

Map<String, Object?> _line(
  String lineId,
  String quantity,
  int gross, {
  String credits = '',
  String unitCode = 'C62',
}) => {
  'kind': 'goods',
  'label': 'Mugs',
  'amount_cents': gross,
  'vat_percent': 20,
  'vat_category': 'S',
  'commercial': {
    'version': 1,
    'line_id': lineId,
    if (credits.isNotEmpty) 'credits_line_id': credits,
    'quantity': quantity,
    'unit': {'code': 'piece', 'un_ece_code': unitCode, 'label': 'pc'},
    'unit_price': {
      'amount': '10',
      'currency': 'EUR',
      'basis': 'net',
      'base_quantity': '1',
    },
    'supply': 'goods',
    'tax_facts': <String, Object?>{},
    'amounts': {
      'currency': 'EUR',
      // a credit note's line negates its amounts (1043)
      'net_minor': '${gross.sign * (gross.abs() / 1.2).round()}',
      'tax_minor': '${gross.sign * (gross.abs() - (gross.abs() / 1.2).round())}',
      'gross_minor': '$gross',
      'rule': 'half_up_per_line',
    },
  },
};

/// The sale of three mugs and the credit note of one, both issued after
/// originals are kept.
Future<(DemoMoney, Invoice)> _credited({
  String unitCode = 'C62',
}) async {
  final money = DemoMoney();
  await money.invoiceCommands.createInvoice(
    workspaceId: 'ws-1',
    memberId: 'member-1',
    period: '2026-11',
  );
  final base = money.invoices.single;
  final sale = base.copyWith(
    id: 'inv-sale',
    number: 'F-2026-0042',
    source: 'standalone',
    lines: [invoiceLineFromSnapshot(_line('l-1', '3', 3600))],
    totalCents: 3600,
    keepsOriginal: true,
  );
  final credit = base.copyWith(
    id: 'inv-credit',
    number: 'AV-2026-0001',
    source: 'standalone',
    creditOfInvoiceId: sale.id,
    lines: [
      invoiceLineFromSnapshot(
        _line('c-1', '1', -1200, credits: 'l-1', unitCode: unitCode),
      ),
    ],
    totalCents: -1200,
    keepsOriginal: true,
  );
  money.invoices
    ..clear()
    ..addAll([sale, credit]);
  return (money, credit);
}

void main() {
  testWidgets('a credit note of an issued invoice opens as a PDF', (
    tester,
  ) async {
    final (money, credit) = await _credited();
    final workspace = FakeWorkspaceRepository.withWorkspace();
    InvoiceDocument? document;
    Object? failed;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(
            money: money,
            workspace: workspace,
            invoiceOriginals: DemoInvoiceOriginalRepository(
              storedBy: () => 'user-1',
              now: () => DateTime.utc(2026, 12),
            ),
          ),
          testReadyWorkspaceContext(),
          currentWorkspaceProvider.overrideWith(
            (ref) async => workspace.workspaces.single,
          ),
          myPermissionsProvider.overrideWithValue({
            WorkspacePermission.issueInvoices,
          }),
        ],
        child: MaterialApp(
          builder: sessionListened,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                key: const ValueKey('go'),
                onPressed: () async {
                  try {
                    await readDocumentPolicies(ref);
                    await ref.read(invoicesProvider.future);
                    if (!context.mounted) return;
                    document = await InvoiceDocumentFlow(
                      context,
                      ref,
                    ).documentOf(credit);
                  } on Object catch (e) {
                    failed = e;
                  }
                },
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() => tester.tap(find.byKey(const ValueKey('go'))));
    await untilRealAndPumped(
      tester,
      () => document != null || failed != null,
      what: 'the credit note document',
    );
    expect(failed, isNull, reason: 'the credit note opens, never an error');
    expect(String.fromCharCodes(document!.bytes.take(5)), '%PDF-');
  });

  group('its e-invoices state its lines, or say why not', () {
    const seller = InvoiceParty(
      name: 'pezenas1',
      street: '2 Place du Marché',
      city: 'Pézenas',
      postalCode: '34120',
      country: 'FR',
      vatId: 'FR12812345678',
      legalId: '812345678',
      vatRegime: 'vat_registered',
      endpointScheme: '0009',
      endpointId: '81234567800012',
    );
    const buyer = InvoiceParty(
      name: 'Ana Martin',
      street: '1 Rue Test',
      city: 'Pézenas',
      postalCode: '34120',
      country: 'FR',
      endpointScheme: '0009',
      endpointId: '81234567800029',
    );
    const said =
        "This document's lines cannot be stated in this e-invoice format yet, so no e-invoice was made. Its PDF is still available.";

    /// Runs [build] as the app runs a download or a send: [said] is the
    /// refusal it shows, or null when it builds the e-invoice instead.
    Future<String?> run(
      WidgetTester tester,
      String Function(EInvoiceInput input) build, {
      String? said,
      String unitCode = 'C62',
    }) async {
      final (money, credit) = await _credited(unitCode: unitCode);
      final input = EInvoiceInput(
        paymentReferenceRules: installedPaymentReferenceRules,
        nationalRules: installedNationalInvoiceRules,
        invoice: credit,
        seller: seller,
        buyer: buyer,
        lineText: (line) => invoiceLineText(const ReportStrings(), line),
        reference: ActiveTaxReference.current,
        preceding: PrecedingInvoice.of(money.invoices.first),
        creditedLineNote: const ReportStrings().creditedLine,
      );
      String? built;
      await pumpApp(
        tester,
        Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              key: const ValueKey('go'),
              onPressed: () => runGuarded(
                context,
                domain: 'money',
                message: 'e-invoice export failed',
                errorText: 'generic',
                action: () async => built = build(input),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('go')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      if (said == null) {
        expect(find.byType(SnackBar), findsNothing);
      } else {
        final snack = tester.widget<SnackBar>(find.byType(SnackBar));
        expect((snack.content as Text).data, said);
      }
      return built;
    }

    testWidgets('the UBL download of a credit note states its line (#4162)', (
      tester,
    ) async {
      final xml = await run(tester, buildInvoiceUbl);
      expect(xml, contains('Credits line 1 of invoice F-2026-0042'));
    });

    testWidgets('its Peppol and FatturaPA sends state it (#4162)', (
      tester,
    ) async {
      final peppol = await run(
        tester,
        (input) => buildChannelEInvoiceXml(EInvoiceFormat.peppolBis, input),
      );
      expect(peppol, contains('<cac:CreditNoteLine>'));
      final sdi = await run(
        tester,
        (input) => buildChannelEInvoiceXml(EInvoiceFormat.fatturaPa, input),
      );
      expect(sdi, contains('<Quantita>1.00</Quantita>'));
    });

    testWidgets('a line no format can state is refused in words', (
      tester,
    ) async {
      for (final build in <String Function(EInvoiceInput)>[
        buildInvoiceUbl,
        (input) => buildChannelEInvoiceXml(EInvoiceFormat.fatturaPa, input),
      ]) {
        expect(await run(tester, build, said: said, unitCode: ''), isNull);
      }
    });
  });
}
