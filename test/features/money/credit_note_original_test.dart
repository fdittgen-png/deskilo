// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 -- a credit note of an issued invoice (its lines carry their exact
// commercial facts) opens as a PDF. Its structured e-invoice cannot be
// stated yet (a commercial credit-note line, #4162), so the document is
// drawn without the embedded XML: never an error instead of the PDF, and
// never an XML that does not cite the credited invoice.
import 'package:deskilo/core/demo/data/money/demo_invoice_original_repository.dart';
import 'package:deskilo/features/money/application/invoice_originals.dart';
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

import '../../helpers/fake_money_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/real_async.dart';
import '../../helpers/test_workspace_context.dart';

Map<String, Object?> _line(
  String lineId,
  String quantity,
  int gross, {
  String credits = '',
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
    'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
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
      'net_minor': '${(gross.abs() / 1.2).round()}',
      'tax_minor': '${gross.abs() - (gross.abs() / 1.2).round()}',
      'gross_minor': '${gross.abs()}',
      'rule': 'half_up_per_line',
    },
  },
};

/// The sale of three mugs and the credit note of one, both issued after
/// originals are kept.
Future<(FakeMoneyRepository, Invoice)> _credited() async {
  final money = FakeMoneyRepository();
  await money.createInvoice(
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
    lines: [invoiceLineFromSnapshot(_line('c-1', '1', -1200, credits: 'l-1'))],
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
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('go')));
      await untilReal(
        () => document != null || failed != null,
        what: 'the credit note document',
      );
    });
    expect(failed, isNull, reason: 'the credit note opens, never an error');
    expect(String.fromCharCodes(document!.bytes.take(5)), '%PDF-');
  });
}
