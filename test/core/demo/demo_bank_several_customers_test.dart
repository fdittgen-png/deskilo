// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's bank gives one movement to invoices of several customers by the rules of the server (pgTAP
// 1376_bank_line_several_customers.sql): 245.00 of a card terminal are 160.00, 75.00 and 10.00 of three customers, each
// with a credit of exactly their parts; what the parts leave over is nobody's and stays free on the movement; undoing one
// part leaves the others. A movement recorded whole for one customer refuses another until that payment is taken back.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/decision_effects.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/kpi_repositories.dart';
import 'package:deskilo/core/demo/data/money/demo_credit_moves.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/money/domain/bank/bank_recorded_for_from_json.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// The amount of each open invoice; the first letter of its number is its customer.
const _due = {
  'A1': 16000, 'A2': 7000, 'A3': 3000, 'B1': 7500, 'B2': 9000, 'C1': 1000, 'C2': 500, 'D1': 1000, //
};

/// The names of the customers, as their invoices say them.
const _people = {'A': 'Ada', 'B': 'Ben', 'C': 'Cem', 'D': 'Dea'};

/// The open invoice [number].
Invoice _invoice(String number) => Invoice(
  id: number,
  workspaceId: 'ws-1',
  memberId: number[0],
  number: number,
  issuedAt: DateTime.utc(2026, 10, 2),
  title: number,
  lines: const [],
  totalCents: _due[number]!,
  currency: 'EUR',
  memberName: _people[number[0]]!,
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Space',
  signature: '',
);

void main() {
  late FakeEventRepository events;
  late DemoMoney money;
  late FakeBankStatementRepository bank;
  late List<String> ids;
  var request = 0;

  // Two movements in, of 245.00 and of 100.00, and the open invoices of four customers.
  setUp(() async {
    events = FakeEventRepository();
    money = DemoMoney(events: events, clock: () => DateTime.utc(2026, 10, 26))..invoices.addAll(_due.keys.map(_invoice));
    bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 10, 26));
    wireDecisionEffects(
      events,
      reservations: FakeReservationRepository(),
      workspaces: FakeWorkspaceRepository.withWorkspace(),
      money: money,
      now: money.clock,
    );
    final result = await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          for (final (i, cents) in const [24500, 10000].indexed)
            BankLine(
              position: i + 1,
              bookingDate: DateTime.utc(2026, 10, 20),
              valueDate: DateTime.utc(2026, 10, 21),
              amountCents: cents,
              currency: 'EUR',
              transactionId: 'T$i',
              reference: 'CARDS $i',
            ),
        ],
      ),
      sourceSha256: 'e' * 64,
      fileName: 'cards.xml',
    );
    ids = [for (final l in await bank.fetchLines(result.statementId)) l.id];
  });

  /// Movement [i] as its reader reads it now.
  Future<StoredBankLine> line(int i) async => [
    for (final s in await bank.fetchStatements('ws-1')) ...await bank.fetchLines(s.id),
  ].singleWhere((l) => l.id == ids[i]);

  /// The payments that carry the money of movement [i], "customer amount" each, a star on the first.
  String receipts(int i) => [
    for (final (n, id) in bank.receiptsOf(bank.lineOf(ids[i])).indexed)
      if (money.ledger.singleWhere((e) => e.id == id) case final e) '${e.memberId} ${e.amountCents}${n == 0 ? '*' : ''}',
  ].join(', ');

  /// What of movement [i] is free for anybody, what is a customer's credit, and where the movement stands.
  Future<String> free(int i) async {
    final l = await line(i);
    return '${l.leftOnLineCents} ${l.creditLeftCents} ${l.status.wire}';
  }

  /// Gives movement [i] to [parts], "invoice:amount" each, with the amount due that is true now unless [seen] says one.
  Future<BankLineStatus?> split(int i, String parts, {String? id, int? seen}) => bank.allocateLine(
    ids[i],
    parts: [
      for (final part in parts.split(' '))
        if (part.split(':') case [final number, final cents])
          (
            invoiceId: number,
            amountCents: int.parse(cents),
            dueCents: seen ?? _due[number]! - (money.invoiceMatchesStore[number]?.paidCents ?? 0),
          ),
    ],
    note: '',
    requestId: id ?? 'r${request++}',
  );

  /// Undoes what movement [i] paid on [invoice].
  Future<BankLineStatus?> undo(int i, String invoice, {String? id, String reason = 'not theirs'}) =>
      bank.unallocateLine(ids[i], invoiceId: invoice, reason: reason, requestId: id ?? 'r${request++}');

  /// Undoes movement [i] as an app that reads one invoice does.
  Future<BankLineStatus?> undoLine(int i, {String? id, String reason = 'wrong'}) =>
      bank.unmatchIn(ids[i], reason: reason, requestId: id ?? 'r${request++}');

  /// Decides the request that waits for the part on [invoice].
  Future<void> decide(String invoice, {required bool accept}) =>
      events.respond(money.invoiceMatchesStore[invoice]!.eventId!, accept: accept);

  /// The refusal of [act], once it is sure that nothing was written.
  Future<PostgrestException> refusal(Future<Object?> Function() act) async {
    Future<String> state() async => [
      for (final e in money.ledger) '${e.id} ${e.memberId} ${e.amountCents}',
      for (final e in money.invoiceMatchesStore.entries) '${e.key} ${e.value.paidCents}',
      for (final i in [0, 1]) '${receipts(i)} ${await free(i)} ${(await line(i)).invoiceNumber}',
      '${money.usedPaymentCents} ${bank.unmatches.length} ${bank.takenBack.length} ${events.events.length}',
    ].join('; ');
    final before = await state();
    PostgrestException? error;
    try {
      await act();
    } on PostgrestException catch (e) {
      error = e;
    }
    expect(await state(), before, reason: 'a refusal writes nothing');
    return error!;
  }

  /// The code [act] is refused with.
  Future<String?> code(Future<Object?> Function() act) async => (await refusal(act)).code;

  /// How many movements the statement says are to do.
  Future<int> toDo() async => (await bank.fetchStatements('ws-1')).single.openCount;

  group('245.00 over three customers', () {
    test('one request writes one credit per customer, of exactly their parts', () async {
      expect((await line(0)).leftOnLineCents, 24500, reason: 'an open movement is free for anybody');
      expect(await split(0, 'A1:16000 B1:7500 C1:1000', id: 's'), BankLineStatus.matched);
      expect(receipts(0), 'A 16000*, B 7500, C 1000');
      expect(await free(0), '0 0 matched');
      final read = await line(0);
      expect(
        read.allocations.map((a) => (a.number, a.memberId, a.customer, a.amountCents, a.stillDueCents)),
        [('A1', 'A', 'Ada', 16000, 0), ('B1', 'B', 'Ben', 7500, 0), ('C1', 'C', 'Cem', 1000, 0)],
      );
      expect(read.allocations.map((a) => a.receiptId), bank.receiptsOf(read), reason: 'each part names its payment');
      expect(read.invoiceNumber, 'A1', reason: 'an app that reads one invoice reads one the first payment pays');
      expect(money.ledger.map((e) => e.allocationMode).toSet(), {'explicit'}, reason: 'no monthly invoice deducts them');
      expect(await toDo(), 1);
    });

    test('the same request sent again answers the same and writes nothing', () async {
      final parts = [
        for (final n in ['A1', 'B1', 'C1']) (invoiceId: n, amountCents: _due[n]!, dueCents: _due[n]!),
      ];
      for (var i = 0; i < 2; i++) {
        expect(await bank.allocateLine(ids[0], parts: parts, note: '', requestId: 's'), BankLineStatus.matched);
        expect(receipts(0), 'A 16000*, B 7500, C 1000');
      }
    });

    test('the 10.00 undone leave the other two and go to a fourth customer', () async {
      await split(0, 'A1:16000 B1:7500 C1:1000');
      for (var i = 0; i < 2; i++) {
        expect(await undo(0, 'C1', id: 'u'), BankLineStatus.recorded);
        expect(receipts(0), 'A 16000*, B 7500');
        expect(await free(0), '1000 0 recorded');
      }
      expect(money.ledger.where((e) => e.memberId == 'C'), isEmpty, reason: 'the account of the third is even');
      expect(bank.takenBack.values.single.reason, 'not theirs');
      expect(await toDo(), 2, reason: 'the movement is to do again');
      expect(await code(() => split(0, 'C2:500 D1:501')), DkCode.dkb02, reason: 'more than the 10.00 left');
      expect(await split(0, 'D1:1000'), BankLineStatus.matched);
      expect(receipts(0), 'A 16000*, B 7500, D 1000');
      expect(await toDo(), 1);
    });

    test('the next payment takes the first place, and the last one undone opens the movement', () async {
      await split(0, 'A1:16000 C1:1000 B1:7500');
      expect(await undoLine(0), BankLineStatus.recorded);
      expect(receipts(0), 'B 7500*, C 1000', reason: 'the largest of one request comes first');
      expect((await line(0)).invoiceNumber, 'B1');
      expect(await undo(0, 'B1'), BankLineStatus.recorded);
      expect(receipts(0), 'C 1000*');
      expect(await undo(0, 'C1'), BankLineStatus.open);
      expect(receipts(0), '');
      expect(await free(0), '24500 0 open');
      expect((await line(0)).invoiceNumber, isNull);
      expect(money.ledger, isEmpty);
    });
  });

  group('what is left', () {
    test('235.00 of 245.00 leave 10.00 to do, which a customer on it takes as a further payment', () async {
      expect(await split(0, 'A1:16000 B1:7500'), BankLineStatus.recorded);
      expect(await free(0), '1000 0 recorded');
      expect(await toDo(), 2);
      expect(await split(0, 'A2:1000'), BankLineStatus.matched);
      expect(receipts(0), 'A 16000*, B 7500, A 1000', reason: 'the first payment is not changed');
      expect(await undo(0, 'A2'), BankLineStatus.recorded);
      expect(await free(0), '1000 0 recorded', reason: 'it is undone alone');
    });

    test('two invoices of one customer share a payment, and a further part is paid from it first', () async {
      expect(await split(1, 'A2:3000 A3:2000 B1:4000'), BankLineStatus.recorded);
      expect(receipts(1), 'A 5000*, B 4000');
      await undo(1, 'A3');
      expect(await free(1), '1000 2000 recorded', reason: 'the payment still pays the other invoice');
      await split(1, 'A3:1000');
      expect(receipts(1), 'A 5000*, B 4000', reason: 'no further payment is made');
      expect(await free(1), '1000 1000 recorded');
    });

    test('the bank figures count what is free as not recorded', () async {
      await split(0, 'A1:16000 B1:7500');
      final kpi = DemoBankKpiRepository(bank: bank, now: DateTime.utc(2026, 10, 26));
      final read = await kpi.movements('ws-1', fromMonth: '2026-10', toMonth: '2026-10');
      expect(read.accounts.single.recordedInMinor, 23500);
      expect(read.accounts.single.unexplainedInMinor, 11000, reason: '10.00 of the one and the other whole');
    });
  });

  group('refused', () {
    test('more than the movement, an amount due that moved, a missing right, an unknown movement', () async {
      expect(await code(() => split(0, 'A1:16000 B2:9000')), DkCode.dkb02);
      final moved = await refusal(() => split(0, 'A1:16000', seen: 15000));
      expect(moved.code, DkCode.dk409);
      expect(jsonDecode('${moved.details}'), {'invoice_id': 'A1', 'seen_cents': 15000, 'due_cents': 16000});
      expect(
        await code(() => bank.unallocateLine('nowhere', invoiceId: 'A1', reason: 'x', requestId: 'n1')),
        PgCode.insufficientPrivilege,
      );
      expect(await code(() => bank.unmatchIn('nowhere', reason: 'x', requestId: 'n2')), PgCode.insufficientPrivilege);
      bank.mayUnmatch = () => false;
      expect(await code(() => split(0, 'A1:16000 B1:7500')), PgCode.insufficientPrivilege);
      expect(await code(() => undo(0, 'A1')), PgCode.insufficientPrivilege);
    });

    test('a movement recorded whole for one customer, until that payment is taken back', () async {
      await expectLater(
        bank.matchLine(ids[1], invoiceId: 'A2', resolution: MatchResolution.exact, note: ''),
        throwsA(anything),
        reason: '100.00 are not exactly 70.00',
      );
      expect(receipts(1), '', reason: 'a match that was refused leaves no payment behind');
      expect(await split(1, 'A2:7000'), BankLineStatus.recorded);
      expect(receipts(1), 'A 10000*', reason: 'one customer: the whole movement is theirs');
      expect(await free(1), '0 3000 recorded');

      final other = await refusal(() => split(1, 'B1:3000'));
      expect(other.code, DkCode.dkb04);
      expect(jsonDecode('${other.details}'), {'reason': 'recorded_for', 'member_id': 'A', 'customer': 'Ada'});
      expect(bankRecordedForFromJson('${other.details}'), (memberId: 'A', customer: 'Ada'));

      expect(await undo(1, 'A2'), BankLineStatus.recorded);
      expect(receipts(1), 'A 10000*', reason: 'the payment stays that customer\'s credit');
      expect(await code(() => split(1, 'B1:3000')), DkCode.dkb04);
      for (var i = 0; i < 2; i++) {
        expect(await undoLine(1, id: 'back'), BankLineStatus.open);
        expect(await free(1), '10000 0 open');
      }
      expect(await code(() => undoLine(0, id: 'back')), DkCode.dkg30);
      expect(await split(1, 'A2:6000 B1:4000'), BankLineStatus.matched);
    });

    test('the older undoing: a used request id, no reason, nothing to undo', () async {
      await split(0, 'A1:16000 B1:7500');
      await undoLine(0, id: 'u');
      expect(await code(() => undoLine(1, id: 'u')), DkCode.dkg30);
      expect(await code(() => undoLine(0, reason: ' ')), DkCode.dkb02);
      expect(await code(() => undoLine(1)), DkCode.dkb01);
    });

    test('a payment in a closed period of the books is not taken back', () async {
      await split(0, 'A1:16000 B1:7500');
      bank.booksClosedThrough = DateTime.utc(2026, 10, 21);
      expect(await code(() => undo(0, 'B1')), DkCode.dkb06);
      expect(await code(() => undoLine(0)), DkCode.dkb06);
    });
  });

  group('with a rule for payments', () {
    setUp(() => money.matchPolicyConfigured = true);

    test('a refused part leaves its amount on the movement, an approved one stands', () async {
      expect(await split(0, 'A1:16000 B1:7500'), BankLineStatus.pending);
      expect(await code(() => split(0, 'C1:1000')), DkCode.dkb01, reason: 'it takes no further part while one waits');
      await decide('A1', accept: true);
      expect((await line(0)).allocations.map((a) => (a.number, a.pending)), [('A1', false), ('B1', true)]);
      await decide('B1', accept: false);
      expect(receipts(0), 'A 16000*');
      expect(await free(0), '8500 0 recorded');
      expect(await split(0, 'C1:1000'), BankLineStatus.pending, reason: 'and the movement goes on');
    });

    test('refused in a closed period it stays that customer\'s credit, also when another part goes', () async {
      await split(0, 'A1:16000 B1:7500 C1:1000');
      await decide('A1', accept: true);
      await decide('B1', accept: true);
      bank.booksClosedThrough = DateTime.utc(2026, 10, 21);
      await decide('C1', accept: false);
      expect(receipts(0), 'A 16000*, B 7500, C 1000');
      expect(await free(0), '0 1000 recorded');
      bank.booksClosedThrough = null;
      await undo(0, 'B1');
      expect(receipts(0), 'A 16000*, C 1000');
      expect(await free(0), '7500 1000 recorded');

      // Moved to another customer, the credit stays the movement's.
      final credit = bank.receiptsOf(bank.lineOf(ids[0])).last;
      await DemoCreditMoves(money).moveCredit(creditId: credit, toMemberId: 'D', reason: 'theirs', requestId: 'm');
      expect(receipts(0), 'A 16000*, D 1000');
      await undoLine(0);
      expect(receipts(0), 'D 1000*');
      expect(await free(0), '23500 1000 recorded');
    });
  });
}
