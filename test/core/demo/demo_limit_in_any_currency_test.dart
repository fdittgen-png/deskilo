// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two limits of a purchase in the Demo, as the server decides them: an amount in another currency counts at the rate
// another person recorded, in the list, on the page and in the decision; otherwise another person decides or pays.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/purchase_approval_reads.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _rights = {'approveExpenses', 'recordOutgoingPayments', 'issueInvoices', 'managePurchases'};

/// The rate [value] as the form of a purchase sends it.
ExchangeRateEntry _rate(String value) =>
    ExchangeRateEntry(rate: ExactDecimal.parse(value), rateDate: DateTime(2026, 6), source: 'manual');

/// Olga and Marc in one business: both limits are 100 of its currency.
class _Business {
  _Business({String currency = 'EUR'}) {
    purchases = FakePurchaseRepository(workspaceId: 'ws', actor: () => who, functionalCurrency: currency)
      ..decisionFacts = (_) async => (
        people: [(id: 'olga', name: 'Olga', rights: _rights), (id: 'marc', name: 'Marc', rights: _rights)],
        limitUnits: 100,
        checkerUnits: 100,
        settingsOn: true,
        testSide: false,
        practises: false,
        now: DateTime(2026, 6, 2),
      );
  }

  /// Who acts.
  String who = 'olga';
  late final FakePurchaseRepository purchases;

  /// A bill Olga captured, over [cents] of [currency]; [approved] when it is already owed.
  void bill(String id, int cents, String currency, {bool approved = false}) {
    final detail = PurchaseDetail(
      summary: PurchaseSummary(
        id: id,
        kind: PurchaseKind.bill,
        state: approved ? PurchaseState.approved : PurchaseState.pending,
        category: '',
        reference: 'F-$id',
        currency: currency,
        grossCents: cents,
        supplierId: 's-1',
      ),
      revision: 1,
      lines: [PurchaseLine(lineNo: 1, description: 'Goods', grossCents: cents)],
      sources: const [],
    );
    approved ? purchases.addApprovedBill(detail, 's-1') : purchases.addPendingBill(detail);
    purchases.billMaker[id] = 'olga';
  }

  /// [person] states the rate of the bill [id] with the command of its page.
  Future<void> states(String person, String id, String rate) => _as(person, () => purchases.recordExchangeRate('ws', id, _rate(rate)));

  /// [person] saves the bill [id] with [rate].
  Future<void> saves(String person, String id, String rate) =>
      _as(person, () async => purchases.rememberRate((await purchases.fetchDetail('ws', id)).summary, _rate(rate)));

  Future<T> _as<T>(String person, Future<T> Function() act) async {
    final before = who;
    who = person;
    try {
      return await act();
    } finally {
      who = before;
    }
  }

  /// What the list and the page say of the bill [id] to who acts, and what its approval answers.
  Future<String> approval(String id) async {
    final reads = FakePurchaseApprovalReads(purchases, allowedWorkspaceId: 'ws', thresholdUnits: (_) async => 100);
    final listed = (await reads.page('ws')).rows.any((d) => d.id == id);
    final state = await purchases.decision('ws', id);
    final done = await _answer(() => purchases.decideBill('ws', id, 1, approve: true, reason: '', requestId: 'r-$id'));
    return '$done ${listed ? 'listed' : 'not listed'} ${state.canApprove ? 'offered' : 'not offered'}';
  }

  /// What the page says of the note [id] to who acts, and what applying it answers.
  Future<String> application(String id) async {
    final offered = (await purchases.decision('ws', id)).canApprove;
    return '${await _answer(() => purchases.applyCreditNote('ws', id, 1, 'a-$id'))} ${offered ? 'offered' : 'not offered'}';
  }

  /// A note of [cents] on the bill [billId] at [rate], as its form saves it.
  Future<String> note(String billId, String currency, int cents, String rate) => purchases.saveDraft(
    'ws',
    'n-$billId-$rate',
    SupplierCreditNoteDraft(
      billId: billId,
      supplierId: 's-1',
      currency: currency,
      exchangeRate: _rate(rate),
      reference: 'N-$billId-$rate',
      originalDate: DateTime(2026, 6, 2),
      lines: [PurchaseLineDraft(grossCents: cents, description: 'Returned')],
    ),
  );

  /// done, or the code of the refusal.
  Future<String> _answer(Future<Object?> Function() act) async {
    try {
      await act();
      return 'done';
    } on PostgrestException catch (e) {
      return e.code ?? '';
    }
  }
}

const _waits = '${DkCode.dkx11} not listed not offered';

void main() {
  for (final (currency, cents, rate, answer) in [
    ('USD', 10000, '0.95', 'done listed offered'), // 95.00 EUR
    ('USD', 9600, '1.05', _waits), // 100.80 EUR
    ('JPY', 16000, '0.0061', 'done listed offered'), // 97.60 EUR
    ('KWD', 50000, '3', _waits), // 150.00 EUR
    ('KWD', 33000, '3', 'done listed offered'), // 99.00 EUR
  ]) {
    test('$cents of $currency at the $rate Marc recorded: $answer', () async {
      final space = _Business()..bill('b', cents, currency);
      await space.states('marc', 'b', rate);
      expect(await space.approval('b'), answer);
    });
  }

  test('a limit of a business in yen is in yen', () async {
    final space = _Business(currency: 'JPY')..bill('own', 99, 'JPY')..bill('more', 100, 'JPY')..bill('euro', 60, 'EUR');
    await space.states('marc', 'euro', '160');
    expect((await space.approval('own'), await space.approval('more')), ('done listed offered', _waits));
    expect(await space.approval('euro'), 'done listed offered'); // 96 yen
  });

  test('without a rate, or at one Olga or nobody known recorded, another person decides', () async {
    final space = _Business()..bill('none', 100, 'USD')..bill('own', 100, 'USD')..bill('nobody', 100, 'USD');
    await space.states('olga', 'own', '0.95');
    space.purchases.exchangeRates['nobody'] = DocumentExchangeRate(
      documentId: 'nobody', currency: 'USD', functionalCurrency: 'EUR', entry: _rate('0.95'), revision: 1);
    for (final id in ['none', 'own', 'nobody']) {
      expect(await space.approval(id), _waits, reason: id);
      expect((await space.purchases.decision('ws', id)).maySetLimit, isFalse, reason: 'a higher limit would not help $id');
    }
    space.who = 'marc';
    expect(await space.approval('own'), 'done listed offered');
  });

  test('the recorder goes with the value: saved again it stays, changed or stated it moves', () async {
    final space = _Business()..bill('again', 100, 'USD')..bill('changed', 100, 'USD')..bill('stated', 100, 'USD');
    for (final id in ['again', 'changed', 'stated']) {
      await space.saves('olga', id, '0.95');
    }
    await space.saves('marc', 'again', '0.95');
    await space.saves('marc', 'changed', '0.96');
    await space.saves('olga', 'changed', '0.96');
    await space.states('marc', 'stated', '0.95');
    expect(space.purchases.exchangeRates['stated']!.revision, 1);
    expect(await space.approval('again'), _waits);
    expect(await space.approval('changed'), 'done listed offered');
    expect(await space.approval('stated'), 'done listed offered');
  });

  test('who enters a credit note is the recorder of its rate, until somebody else states it for the note', () async {
    final space = _Business()..bill('b', 50000, 'USD');
    await space.states('marc', 'b', '1.05');
    await space._as('marc', () => space.purchases.decideBill('ws', 'b', 1, approve: true, reason: '', requestId: 'd-b'));
    expect((await space.purchases.fetchDetail('ws', 'b')).creditNoteRule!.belowCents, 0);
    final note = await space.note('b', 'USD', 9000, '1.05');
    expect(await space.application(note), '${DkCode.dkx11} not offered');
    await space.states('marc', note, '1.05');
    expect(await space.application(note), 'done offered'); // 94.50 EUR
  });

  test('who approved a payable pays it below the limit, at a rate somebody else recorded', () async {
    final space = _Business()..bill('small', 10000, 'USD')..bill('large', 9600, 'USD')..bill('own', 10000, 'USD');
    await space.states('olga', 'small', '0.95');
    await space.states('olga', 'large', '1.05');
    await space.states('marc', 'own', '0.95');
    space.who = 'marc';
    for (final (id, answer) in [('small', 'done'), ('large', DkCode.dkx11), ('own', DkCode.dkx11)]) {
      await space.purchases.decideBill('ws', id, 1, approve: true, reason: '', requestId: 'd-$id');
      final payable = (await space.purchases.fetchDetail('ws', id)).obligations.single;
      expect(payable.own?.rule == null && payable.own != null, answer != 'done', reason: 'the page of $id');
      final paid = await space._answer(() => space.purchases.recordReimbursement('ws', ReimbursementCommand(
        obligationId: payable.id, amountCents: 100, revision: payable.revision, requestId: 'p-$id',
        paidOn: DateTime(2026, 6, 3), creditorKind: CreditorKind.supplier)));
      expect(paid, answer, reason: id);
    }
  });
}
