// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bank pays a bill in full although the supplier's credit note had lowered it: over the Demo's own purchases, what the
// movement is offered, what it pays and what the supplier owes afterwards, and the review that says so at phone and desk
// width. The bill of 120.00, its note of 36.00 and the payments are those of pgTAP 1590.
import 'package:deskilo/core/demo/data/bank_line_ends.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/data/supabase_bank_statement_repository.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, PostgrestException, SupabaseClient;

import '../support/supplier_refund_bank.dart';

const _ws = 'ws-1';

/// The bill [id] of 120.00, or with [bill] a credit note of [gross] on it.
PurchaseDetail _doc(String id, int gross, {String? bill}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: id,
    kind: bill == null ? PurchaseKind.bill : PurchaseKind.creditNote,
    state: PurchaseState.draft,
    category: '',
    reference: 'R-$id',
    currency: 'EUR',
    grossCents: gross,
    originalDate: DateTime(2026, 10, 12),
    supplierId: 'sup-1',
  ),
  revision: 1,
  lines: [PurchaseLine(lineNo: 1, description: 'Beans', grossCents: gross, netCents: gross ~/ 6 * 5, taxCents: gross ~/ 6)],
  sources: const [],
  supplierName: 'Torre',
  originalDocumentId: bill,
);

/// Purchases whose payments are refused while [refuses] is set: another person has to record them.
class _Purchases extends FakePurchaseRepository {
  bool refuses = false;

  @override
  Future<PurchaseObligation> recordReimbursement(String workspaceId, ReimbursementCommand command) =>
      refuses ? Future.error(StateError('another person')) : super.recordReimbursement(workspaceId, command);
}

void main() {
  late _Purchases purchases;
  late FakeBankStatementRepository bank;

  /// The bill of 120.00 with a note of [note], and the movements out [cents], each with what it says of its payee.
  Future<void> lived(List<(int cents, String payee)> out, {int note = 3600}) async {
    purchases = _Purchases()
      ..addApprovedBill(_doc('b1', 12000), 'sup-1')
      ..add(_doc('n1', note, bill: 'b1'));
    await purchases.applyCreditNote(_ws, 'n1', 1, 'apply');
    bank = FakeBankStatementRepository(money: DemoMoney(), today: DateTime.utc(2026, 11, 5))
      ..bills = DemoPurchaseBankBills(purchases, _ws);
    await bank.importStatement(
      _ws,
      statement: BankStatement(
        format: BankFileFormat.camt053,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          for (final (i, (cents, payee)) in out.indexed)
            BankLine(
              position: i + 1,
              bookingDate: DateTime.utc(2026, 11, 3),
              valueDate: DateTime.utc(2026, 11, 3),
              amountCents: -cents,
              currency: 'EUR',
              transactionId: 'T$i',
              counterpartyName: payee,
              remittance: 'Transfer $i',
            ),
        ],
      ),
      sourceSha256: 'e' * 64,
      fileName: 'out.xml',
    );
  }

  /// What the movement at place [n] is offered of bills a note lowered: amount, remaining, taken off.
  Future<List<(int, int, int)>> offered(int n) async => [
    for (final b in (await refundLine(bank, n)).supplierMoney.crossedBills) (b.amountCents, b.remainingCents, b.creditedCents),
  ];

  Future<int> remains() async => (await purchases.fetchPayables(_ws)).single.obligation.remainingCents;

  /// What the supplier owes of the note, and what the note still settles.
  Future<(int owed, int settles)> note() async {
    final credit = (await purchases.fetchDetail(_ws, 'n1')).credit!;
    return (credit.leftCents, credit.appliedCents);
  }

  test('a movement of the whole bill, or one that names the supplier, is offered it with what the note took off', () async {
    await lived([(12000, 'x'), (10000, 'TORRE'), (10000, 'x'), (8400, 'Torre')]);
    expect(await offered(1), [(12000, 8400, 3600)]);
    expect(await offered(2), [(12000, 8400, 3600)]);
    expect(await offered(3), isEmpty, reason: 'another amount, and nobody is named');
    expect(await offered(4), isEmpty, reason: 'the bill takes it as it stands');
  });

  test('paid in full, the supplier owes the note; the same press twice counts once', () async {
    await lived([(12000, 'Torre')]);
    final line = await refundLine(bank, 1);
    final bill = line.supplierMoney.crossedBills.single;
    expect(await bank.payBill(line.id, bill: bill, requestId: 'p1'), BankLineStatus.reconciled);
    expect(await bank.payBill(line.id, bill: bill, requestId: 'p1'), BankLineStatus.reconciled);
    expect(await remains(), 0);
    expect(await note(), (3600, 0));
    expect((await refundLine(bank, 1)).supplierMoney.crossedBills, isEmpty);
  });

  test('a part of the note given back: the rest still settles the bill, and the note can be taken back', () async {
    await lived([(10000, 'Torre')]);
    final line = await refundLine(bank, 1);
    await bank.payBill(line.id, bill: line.supplierMoney.crossedBills.single, requestId: 'p1');
    expect(await remains(), 0);
    expect(await note(), (1600, 2000));
    final now = await purchases.fetchDetail(_ws, 'n1');
    await purchases.takeBackCreditNote(_ws, 'n1', now.revision, reason: 'a mistake', requestId: 'back');
    expect(await remains(), 2000);
  });

  test('a bill a note settled whole is paid, and one that changed meanwhile is not', () async {
    await lived([(12000, 'x')], note: 12000);
    expect(await remains(), 0);
    final line = await refundLine(bank, 1);
    final bill = line.supplierMoney.crossedBills.single;
    final old = BillCandidate(
      obligationId: bill.obligationId,
      revision: bill.revision - 1,
      supplier: bill.supplier,
      amountCents: bill.amountCents,
      remainingCents: bill.remainingCents,
      creditedCents: bill.creditedCents,
    );
    await expectLater(bank.payBill(line.id, bill: old, requestId: 'p0'), throwsA(isA<PostgrestException>()));
    expect(await note(), (0, 12000), reason: 'nothing was given back');
    await bank.payBill(line.id, bill: bill, requestId: 'p1');
    expect(await note(), (12000, 0));
  });

  test('a payment that is refused leaves the note where it was', () async {
    await lived([(12000, 'x')]);
    final line = await refundLine(bank, 1);
    purchases.refuses = true;
    await expectLater(bank.payBill(line.id, bill: line.supplierMoney.crossedBills.single, requestId: 'p1'), throwsStateError);
    expect((await remains(), await note()), (8400, (0, 3600)));
    purchases.refuses = false;
    final again = (await refundLine(bank, 1)).supplierMoney.crossedBills.single;
    expect(await bank.payBill(line.id, bill: again, requestId: 'p2'), BankLineStatus.reconciled);
    expect((await remains(), await note()), (0, (3600, 0)));
  });

  test('a server that tells nothing of such bills offers none', () {
    final read = BankSupplierMoney.fromJson(JsonReader.of(const <String, Object?>{}, context: 'bank'));
    expect(read.crossedBills, isEmpty);
    final told = BankSupplierMoney.fromJson(
      JsonReader.of(const {
        'crossed_bills': [
          {'id': 'o1', 'revision': 3, 'supplier': 'Torre', 'reference': 'R', 'due_on': null, 'amount_cents': 12000, 'remaining_cents': 8400, 'credited_cents': 3600},
        ],
      }, context: 'bank'),
    ).crossedBills.single;
    expect((told.obligationId, told.revision, told.payableCents), ('o1', 3, 12000));
  });

  test('only a bill offered with a note asks the command that gives the note back', () async {
    final asked = <String>[];
    final client = SupabaseClient(
      'https://crossed.example',
      'sb_publishable_crossed',
      httpClient: MockClient((request) async {
        asked.add(request.url.pathSegments.last);
        return http.Response('{"status":"reconciled"}', 200, request: request, headers: {'content-type': 'application/json'});
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    for (final credited in const [0, 3600]) {
      await SupabaseBankStatementRepository(client).payBill(
        'line-1',
        bill: BillCandidate(obligationId: 'o1', revision: 2, supplier: 'Torre', amountCents: 12000, remainingCents: 8400, creditedCents: credited),
        requestId: 'r$credited',
      );
    }
    expect(asked, ['pay_bill_from_bank_line_v1', 'pay_credited_bill_from_bank_line_v1']);
  });

  for (final width in const [390.0, 1440.0]) {
    testWidgets('the review offers the bill, says what the supplier owes then, and pays it, at ${width.toInt()}', (tester) async {
      await lived([(12000, 'Torre')]);
      await pumpRefundPage(tester, bank, width: width);
      final line = await refundLine(bank, 1);
      Future<void> tap(String key) async {
        final what = find.byKey(ValueKey(key));
        await tester.ensureVisible(what);
        await tester.tap(what);
        await tester.pumpAndSettle();
      }

      await tap('bank-line-tile-${line.id}');
      expect(find.text('Bills a credit note lowered'), findsOneWidget);
      expect(find.text('R-b1 · credit note of €36.00, €84.00 left'), findsOneWidget);
      await tap('bank-out-crossed-${line.supplierMoney.crossedBills.single.obligationId}');
      expect(find.text('Pays €120.00, with what the credit note took off. The supplier then owes you €36.00.'), findsOneWidget);
      expect(find.text('Confirm €120.00 for bill R-b1'), findsOneWidget);
      await tap('bank-out-confirm');
      expect((await refundLine(bank, 1)).status, BankLineStatus.reconciled);
      expect(await note(), (3600, 0));
      expect(tester.takeException(), isNull);
    });
  }
}
