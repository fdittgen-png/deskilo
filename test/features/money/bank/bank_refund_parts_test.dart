// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo pays back a credit note in parts as the server does, with the
// amounts of the database test 977: 100.00, of which 40.00 and then 60.00 are
// paid back, and two equal parts of 25.00.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/bank_import_commands.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// A credit note of 100.00.
Invoice _note(String number) => Invoice(
  id: 'id-$number', workspaceId: 'ws-1', memberId: 'm1', number: number, title: number, lines: const [],
  totalCents: -10000, currency: 'EUR', memberName: 'Ada', memberAddress: '', workspaceName: 'House', workspaceAddress: '', issuerName: 'Owner',
  issuedAt: DateTime.utc(2026, 10), signature: 'sig',
);

/// A movement of the statement.
BankLine _line(int n, int cents) => BankLine(
  position: n,
  bookingDate: DateTime.utc(2026, 10, 20 + n), valueDate: DateTime.utc(2026, 10, 20 + n),
  amountCents: cents, currency: 'EUR', transactionId: 'T$n',
);

/// A refusal with the server's code [code].
Matcher _refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

void main() {
  late DemoMoney money;
  late FakeBankStatementRepository bank;
  late BankImportCommands commands;
  late String statementId;

  /// Records a confirmed part [id] of [cents] paid back on [note], as the Demo keeps it.
  void part(String id, String note, int cents, int day, {RefundWay way = RefundWay.transfer}) {
    final on = DateTime.utc(2026, 10, day);
    money.creditNoteRefundsStore.putIfAbsent('id-$note', () => []).add(
      CreditNoteRefund(id: id, invoiceId: 'id-$note', amountCents: cents, paidAt: on, way: way),
    );
    final before = money.invoiceMatchesStore['id-$note']?.paidCents ?? 0;
    money.invoiceMatchesStore['id-$note'] =
        InvoiceMatch(invoiceId: 'id-$note', paidCents: before + cents, resolution: 'refunded', matchedAt: on);
  }

  Future<StoredBankLine> line(int n) async => (await bank.fetchLines(statementId))[n - 1];
  Future<List<(String?, int, int?)>> offers(int n) async => [
    for (final r in (await line(n)).refundCandidates) (r.refundId, r.amountCents, r.leftCents),
  ];

  setUp(() async {
    money = DemoMoney();
    money.invoices.addAll([_note('CN-1'), _note('CN-2'), _note('CN-3')]);
    bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 10, 30));
    commands = BankImportCommands(bank);
    statementId = (await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt053, account: 'FR7630006000011234567890189', currency: 'EUR',
        lines: [
          for (final (i, c) in const [-4000, -6000, -2500, -2500, -10000, -4000].indexed) _line(i + 1, c),
        ],
      ),
      sourceSha256: 'e' * 64,
      fileName: 'parts.xml',
    )).statementId;
    part('p40', 'CN-1', 4000, 10);
  });

  test('a part of 40.00 is offered, named and left with 60.00 to pay back; then the second part', () async {
    expect(await offers(1), [('p40', 4000, 6000)]);
    expect(await offers(2), isEmpty);
    final first = await line(1);
    expect(await commands.reconcileRefund(first, refund: first.refundCandidates.single, requestId: 'r1'),
        BankLineStatus.reconciled);
    expect((await line(1)).refund?.refundId, 'p40');
    expect((await line(1)).refund?.leftCents, 6000);
    expect(await offers(6), isEmpty, reason: 'the part is held');
    await expectLater(bank.reconcileRefund((await line(6)).id, invoiceId: 'id-CN-1', refundId: 'p40', requestId: 'r2'),
        _refused(DkCode.dkb01));
    part('p60', 'CN-1', 6000, 12);
    expect(await offers(2), [('p60', 6000, 0)]);
    expect(await offers(5), isEmpty, reason: 'two parts are not one refund of 100.00');
    expect(await bank.reconcileRefund((await line(2)).id, invoiceId: 'id-CN-1', requestId: 'r3'),
        BankLineStatus.reconciled, reason: 'the one free part of the amount');
    expect((await line(2)).refund?.refundId, 'p60');
    expect((await line(1)).refund?.leftCents, 0);
    expect(await commands.unreconcileRefund(await line(1), reason: 'another transfer', requestId: 'u1'),
        BankLineStatus.open);
    expect((await line(1)).refund, isNull);
    expect(await offers(1), [('p40', 4000, 0)]);
    expect((await line(2)).refund?.refundId, 'p60', reason: 'the other movement keeps its part');
  });

  test('two equal parts are two offers, and an app that names none is refused', () async {
    part('a25', 'CN-2', 2500, 11);
    part('b25', 'CN-2', 2500, 13);
    part('kept', 'CN-2', 2500, 14, way: RefundWay.credit);
    expect(await offers(3), [('a25', 2500, 2500), ('b25', 2500, 2500)]);
    final id = (await line(3)).id;
    await expectLater(bank.reconcileRefund(id, invoiceId: 'id-CN-2', requestId: 'r1'), _refused(DkCode.dkb02));
    await bank.reconcileRefund(id, invoiceId: 'id-CN-2', refundId: 'b25', requestId: 'r2');
    expect(await bank.reconcileRefund(id, invoiceId: 'id-CN-2', refundId: 'b25', requestId: 'r2'),
        BankLineStatus.reconciled, reason: 'the same request again');
    await expectLater(bank.reconcileRefund(id, invoiceId: 'id-CN-2', refundId: 'a25', requestId: 'r2'),
        _refused(DkCode.dkg30));
    expect(await offers(4), [('a25', 2500, 2500)]);
  });

  test('a credit note paid back without a part is offered whole', () async {
    money.invoiceMatchesStore['id-CN-3'] = InvoiceMatch(
      invoiceId: 'id-CN-3', paidCents: 10000, resolution: 'refunded', matchedAt: DateTime.utc(2026, 10, 15),
    );
    expect(await offers(5), [(null, 10000, null)]);
  });

  test('the server names the part of a line and of an offer', () {
    final held = StoredBankLine.fromJson({
      'id': 'l1', 'position': 1, 'booking_date': '2026-10-20', 'value_date': '2026-10-21', 'amount_cents': -4000,
      'currency': 'EUR', 'status': 'reconciled', 'invoice_id': 'cn1', 'invoice_number': 'CN-1',
      'refund': {'refund_id': 'p40', 'amount_cents': 4000, 'refunded_on': '2026-10-10', 'left_cents': 6000},
      'refund_candidates': [
        {'id': 'cn2', 'number': 'CN-2', 'amount_cents': 4000, 'refund_id': 'q', 'left_cents': 100},
      ],
    })!;
    expect(held.refund?.refundId, 'p40');
    expect(held.refund?.refundedOn, DateTime.utc(2026, 10, 10));
    expect(held.refund?.leftCents, 6000);
    expect(held.refundCandidates.single.refundId, 'q');
  });
}
