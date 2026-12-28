// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The credit note of a final invoice whose deposit kept its VAT rate: the two lines that restate the part paid in advance and
// the line that takes the deposit off are one statement. The page credits them together, in the same quantity, and says so.
import 'package:deskilo/features/money/application/issue_credit_note.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_credit_note_sheet.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/deskilo_invoice_model/test/support/deposit_documents.dart';
import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Keeps the lines the check was asked for, and answers figures of no matter.
class _Commands extends Fake implements StandaloneInvoiceCommands {
  final List<String> asked = [];

  @override
  Future<CreditNotePreview> previewCreditNote({
    required String workspaceId,
    required String invoiceId,
    required List<({String lineId, String quantity})> lines,
    CreditNoteGoods? goods,
  }) async {
    asked.add(lines.map((l) => '${l.lineId}:${l.quantity}').join(','));
    return const CreditNotePreview(
      netCents: 0, vatCents: 0, totalCents: 0, currency: 'EUR', stillDueCents: 0, refundDueCents: 0, hasGoods: false, goodsPlaces: []);
  }
}

/// The quantity field of the line [id].
Finder _qty(String id) => find.byKey(ValueKey('invoice-credit-qty-$id'));

/// What stands in the quantity field of each of [ids].
List<String> _typed(WidgetTester tester, List<String> ids) => [
  for (final id in ids) tester.widget<EditableText>(find.descendant(of: _qty(id), matching: find.byType(EditableText))).controller.text,
];

/// Opens the credit note of [invoice].
Future<_Commands> _open(WidgetTester tester, Invoice invoice, {Size size = const Size(1440, 1400), Locale locale = const Locale('en')}) async {
  final commands = _Commands();
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => FilledButton(
          key: const ValueKey('open'),
          onPressed: () => InvoiceCreditNoteSheet(context, invoice, const []).show(),
          child: const Text('open'),
        ),
      ),
    ),
    size: size,
    locale: locale,
    overrides: [
      ...standardTestOverrides(),
      creditNoteIssuanceProvider.overrideWithValue(CreditNoteIssuance(commands, DemoMoney().invoiceQueries)),
    ],
  );
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
  return commands;
}

/// Presses the control under [key], brought into sight first.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)).last);
  await tester.tap(find.byKey(ValueKey(key)).last);
  await tester.pumpAndSettle();
}

void main() {
  const together = ['off-0', 'paid-0', 'deducted-0'];

  testWidgets('one line of the deposit takes the other two with it', (tester) async {
    final commands = await _open(tester, finalInvoiceAfterRateChange());
    expect(find.textContaining('credited together'), findsNWidgets(3));
    for (final id in together) {
      await tester.enterText(_qty(id), '1');
      await tester.pump();
      expect(_typed(tester, together), ['1', '1', '1'], reason: id);
      expect(_typed(tester, ['goods-0']), [''], reason: 'what was sold is chosen for itself');
      await tester.enterText(_qty(id), '');
      await tester.pump();
      expect(_typed(tester, together), ['', '', ''], reason: id);
    }
    await tester.enterText(_qty('goods-0'), '1');
    await tester.enterText(_qty('deducted-0'), '0.5');
    await tester.pump();
    await _tap(tester, 'invoice-credit-reason');
    await _tap(tester, 'invoice-credit-reason-wrong_item');
    await _tap(tester, 'invoice-credit-check');
    expect(commands.asked.single, 'goods-0:1,off-0:0.5,paid-0:0.5,deducted-0:0.5');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a deposit whose rate did not change is chosen line by line, as before', (tester) async {
    await _open(tester, finalInvoice(twoRateGoods, twoRateDeposit));
    expect(find.textContaining('credited together'), findsNothing);
    await tester.enterText(_qty('deducted-0'), '1');
    await tester.pump();
    expect(_typed(tester, ['deducted-0', 'deducted-1', 'goods-0']), ['1', '', '']);
  });

  for (final (name, size) in [('phone', const Size(390, 1400)), ('tablet', const Size(768, 1200))]) {
    testWidgets('the note fits on a $name in German', (tester) async {
      await _open(tester, finalInvoiceAfterRateChange(), size: size, locale: const Locale('de'));
      expect(find.textContaining('zusammen gutgeschrieben'), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });
  }
}
