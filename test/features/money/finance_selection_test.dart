// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3556 (1b) — a selection is of one business in one currency, only of
// invoices a payment may name now, and splits by month, oldest first, each
// month with what its invoices still owe. #5212 — a declaration sends the day
// the person paid, once per declaration, as the server's date reads it.
import 'dart:convert';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/finance_selection_commands.dart';
import 'package:deskilo/features/money/data/supabase_member_account_commands.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/domain/finance_selection.dart';
import 'package:deskilo/features/money/domain/payment_claims.dart';
import 'package:deskilo/features/money/domain/payment_provider.dart';
import 'package:deskilo/features/money/domain/payment_request_ids.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

FinanceInvoice _invoice(
  String id, {
  String ws = 'ws-a',
  String? installation = 'inst-a',
  String currency = 'CHF',
  String? period = '2026-10',
  bool payable = true,
  int due = 1000,
  DateTime? issued,
  String? subject,
}) => FinanceInvoice(
  id: id,
  installationId: installation,
  workspaceId: ws,
  workspaceName: ws,
  number: 'N-$id',
  issuedAt: issued ?? DateTime.utc(2026, 11),
  totalCents: due,
  paidCents: 0,
  currency: currency,
  state: FinanceState.open,
  stillDueCents: due,
  period: period,
  payable: payable,
  financialSubjectId: subject,
);

void main() {
  test('only an invoice a payment may name now, with its month known', () {
    expect(FinanceSelection.selectable(_invoice('a')), isTrue);
    expect(FinanceSelection.selectable(_invoice('a', payable: false)), isFalse);
    expect(FinanceSelection.selectable(_invoice('a', period: null)), isFalse);
  });

  test('one business and one currency: the first invoice decides', () {
    var s = FinanceSelection.none.toggled(_invoice('a'));
    expect(s.accepts(_invoice('b')), isTrue);
    expect(
      s.accepts(_invoice('c', ws: 'ws-b')),
      isFalse,
      reason: 'another business',
    );
    expect(
      s.accepts(_invoice('d', currency: 'EUR')),
      isFalse,
      reason: 'another currency',
    );
    s = s.toggled(_invoice('c', ws: 'ws-b'));
    expect(s.count, 1, reason: 'an invoice it does not accept changes nothing');
    s = s.toggled(_invoice('a'));
    expect(s.isEmpty, isTrue, reason: 'choosing it again removes it');
  });

  test('equal local ids on different installations cannot share a selection', () {
    final a = _invoice('same');
    final b = _invoice('same', installation: 'inst-b');
    final selection = FinanceSelection([a]);
    expect(selection.holds(b), isFalse);
    expect(selection.accepts(b), isFalse);
    expect(selection.toggled(b).invoices, [a]);
    expect(selection.without([b]).invoices, [a]);
    expect(FinanceSelection.selectable(_invoice('unknown', installation: null)), isFalse);
  });

  test('commands keep the captured host across months and refuse lost access', () async {
    final own = DemoMoney();
    final other = DemoMoney();
    var selected = own;
    var live = true;
    var released = 0;
    final commands = FinanceSelectionCommands(enter: (target) async {
      final store = target.installationId == 'inst-a' ? own : other;
      return FinanceCommandTarget(
        target: target, memberId: 'm', currency: 'CHF',
        commands: store.accountCommands, gateway: store.paymentGateway,
        isCurrent: () => live, release: () => released++, open: () async => true,
      );
    });
    final selection = FinanceSelection([_invoice('a'), _invoice('b', period: '2026-11')]);
    expect(await commands.declare(selection, onRecorded: (_) => selected = other), isTrue);
    expect(selected, same(other));
    expect(own.recordedPayments.map((p) => p.period), ['2026-10', '2026-11']);
    expect(other.recordedPayments, isEmpty);
    expect(released, 1);
    live = false;
    expect(await commands.declare(selection), isFalse);
    expect(own.recordedPayments, hasLength(2));
    expect(released, 2);
  });

  test('withdrawing a claim targets only the displayed installation', () async {
    final a = DemoMoney()..claims['same-payment'] = ['same-invoice'];
    final b = DemoMoney()..claims['same-payment'] = ['same-invoice'];
    final commands = FinanceSelectionCommands(enter: (target) async {
      final store = target.installationId == 'B' ? b : a;
      return FinanceCommandTarget(target: target, memberId: 'm', currency: 'EUR',
        commands: store.accountCommands, gateway: store.paymentGateway,
        isCurrent: () => true, release: () {}, open: () async => true);
    });
    final invoice = FinanceInvoice(id: 'same-invoice', workspaceId: 'same-workspace',
      workspaceName: 'B', number: 'B-1', issuedAt: DateTime.utc(2026),
      totalCents: 1000, paidCents: 0, currency: 'EUR', state: FinanceState.open,
      installationId: 'B', claimPaymentId: 'same-payment');
    expect(await commands.withdraw(invoice), isTrue);
    expect(a.claims['same-payment'], ['same-invoice']);
    expect(a.withdrawnClaims, isEmpty);
    expect(b.claims, isEmpty);
    expect(b.withdrawnClaims, ['same-payment']);
  });

  test('months, oldest first, each with what its invoices still owe', () {
    final s = FinanceSelection([
      _invoice(
        'n2',
        period: '2026-11',
        due: 2900,
        issued: DateTime.utc(2026, 12, 2),
      ),
      _invoice('o1', due: 12000),
      _invoice(
        'n1',
        period: '2026-11',
        due: 3000,
        issued: DateTime.utc(2026, 12),
      ),
    ]);
    expect(s.cents, 17900);
    expect(
      [
        for (final m in s.months)
          '${m.period} ${m.cents} ${m.invoices.map((i) => i.id).join(',')}',
      ],
      ['2026-10 12000 o1', '2026-11 5900 n1,n2'],
    );
  });

  test('withdrawing one host claim preserves the other host retry id', () {
    var n = 0;
    final requests = PaymentRequestIds(() => 'request-${++n}');
    String id(String network) => requests.idFor(network, 'member', PaymentProvider.stripe,
      PaymentRequestIds.forClaim('2026-10', ['same']), 1000);
    final first = id('A:workspace');
    final other = id('B:workspace');
    expect(first, isNot(other));
    requests.forgetClaim(['same'], networkId: 'A:workspace');
    expect(id('A:workspace'), isNot(first));
    expect(id('B:workspace'), other);
  });

  test('a payment\'s request id belongs to its claim: another selection of the '
      'same amount is another payment', () {
    var n = 0;
    final ids = PaymentRequestIds(() => 'id-${++n}');
    String idOf(List<String> invoices) => ids.idFor(
      'ws',
      'm',
      PaymentProvider.stripe,
      PaymentRequestIds.forClaim('2026-10', invoices),
      1000,
    );
    final first = idOf(['b', 'a']);
    expect(
      idOf(['a', 'b']),
      first,
      reason: 'the same invoices in another order: the same payment',
    );
    expect(idOf(['c']), isNot(first));
  });

  test('the overview\'s answers about a payment are read', () {
    final i = FinanceInvoice.fromJson({
      'id': 'i',
      'workspace_id': 'w',
      'number': 'N-1',
      'issued_at': '2026-11-02T00:00:00Z',
      'currency': 'EUR',
      'state': 'open',
      'period': '2026-10',
      'in_payment': true,
      'claim_payment_id': 'p-1',
      'payment_received': false,
      'payable': false,
    });
    expect(
      (i.period, i.inPayment, i.claimPaymentId, i.paymentReceived, i.payable),
      ('2026-10', true, 'p-1', false, false),
    );
    final older = FinanceInvoice.fromJson({
      'id': 'i',
      'workspace_id': 'w',
      'issued_at': '2026-11-02T00:00:00Z',
      'currency': 'EUR',
    });
    expect(
      (older.period, older.inPayment, older.payable),
      (null, false, false),
      reason: 'a host that does not answer them offers nothing to select',
    );
  });

  group('#5212 the day paid', () {
    test('a declaration of 40.00 + 60.00 on 3 December sends that day, once, '
        'for both invoices', () async {
      final bodies = <Map<String, Object?>>[];
      final client = SupabaseClient(
        'http://localhost:54321',
        'anon-key',
        httpClient: MockClient((request) async {
          bodies.add(jsonDecode(request.body) as Map<String, Object?>);
          return http.Response(jsonEncode('evt-1'), 200,
              headers: {'content-type': 'application/json'}, request: request);
        }),
      );
      final gateway = DemoMoney().paymentGateway;
      final commands = FinanceSelectionCommands(enter: (target) async => FinanceCommandTarget(
        target: target, memberId: 'm', currency: 'CHF',
        commands: SupabaseMemberAccountCommands(client), gateway: gateway,
        isCurrent: () => true, release: () {}, open: () async => true,
      ));
      final selection = FinanceSelection([
        _invoice('a', period: null, due: 4000, subject: 'm'),
        _invoice('b', period: null, due: 6000, subject: 'm'),
      ]);
      expect(selection.isStandalone, isTrue);
      expect(await commands.declare(selection, paidOn: DateTime(2026, 12, 3)), isTrue);
      expect(bodies, hasLength(1), reason: 'one declaration names both invoices');
      expect(bodies.single['p_paid_on'], '2026-12-03');
      expect(bodies.single['p_amount_cents'], 10000);
      expect(bodies.single['p_invoice_ids'], unorderedEquals(['a', 'b']));
    });

    test('without a day nothing is sent for it: the server takes its today', () async {
      final bodies = <Map<String, Object?>>[];
      final client = SupabaseClient(
        'http://localhost:54321',
        'anon-key',
        httpClient: MockClient((request) async {
          bodies.add(jsonDecode(request.body) as Map<String, Object?>);
          return http.Response(jsonEncode('evt-1'), 200,
              headers: {'content-type': 'application/json'}, request: request);
        }),
      );
      await SupabaseMemberAccountCommands(client).declareInvoicesPaid(
        workspaceId: 'ws', memberId: 'm',
        claim: const InvoiceClaim(period: '2026-10', amountCents: 1000, invoiceIds: ['a']),
      );
      expect(bodies.single['p_paid_on'], isNull);
    });

    test('a day still to come is never a day paid; today and before are', () {
      final today = DateTime(2026, 12, 18);
      expect(declaredPaidOnAllowed(today, today), isTrue);
      expect(declaredPaidOnAllowed(DateTime(2026, 12, 3), today), isTrue);
      expect(declaredPaidOnAllowed(DateTime(2026, 12, 19), today), isFalse);
    });
  });
}
