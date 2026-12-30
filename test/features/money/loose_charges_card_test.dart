// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The charges that stand on no bill although their month is billed: what the card says of each, the way onto the next
// bill for one and for all sure ones, a refusal, a read that failed; and the Demo by the rules of the server.
import 'package:deskilo/app/realtime_invalidations.dart' show invalidationFor;
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/money/demo_charge_bills.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart' show invalidationLookupProvider;
import 'package:deskilo/features/money/presentation/invoicing/loose_charges_card.dart';
import 'package:deskilo/features/money/providers/charge_bill_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/linked_invoices.dart' show soldTo;

LooseCharge _charge(String id, LooseChargeState state) => LooseCharge(
      id: id,
      memberId: 'm-1',
      member: 'Clara Dubois',
      day: DateTime(2027, 1, 20),
      what: 'Drink $id',
      amountCents: 250,
      period: '2027-01',
      toPeriod: '2027-02',
      state: state,
    );

/// A port that keeps what was asked of it and lets a moved charge leave the list.
class _Port implements ChargeBillPort {
  _Port(this.charges);

  List<LooseCharge> charges;
  bool readFails = false;
  bool moveFails = false;
  final requests = <String>[];

  @override
  Future<ChargeMonth> monthOf(String workspaceId, {required String memberId, required String period}) async =>
      ChargeMonth(period: period, billPeriod: period);

  @override
  Future<List<LooseCharge>> withoutBill(String workspaceId) async =>
      readFails ? throw StateError('unreadable') : [...charges];

  @override
  Future<int> toNextBill(String workspaceId, {required String requestId, required List<String> chargeIds}) async {
    requests.add(requestId);
    if (moveFails) throw StateError('no answer');
    final before = charges.length;
    charges = [for (final c in charges) if (!chargeIds.contains(c.id)) c];
    return before - charges.length;
  }
}

Future<void> _pump(WidgetTester tester, _Port port) async {
  await tester.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [chargeBillPortProvider.overrideWithValue(port), invalidationLookupProvider.overrideWithValue(invalidationFor)],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: LooseChargesCard(workspaceId: 'ws-1', currency: 'EUR'))),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder _move(String id) => find.byKey(ValueKey('loose-charge-move-$id'));

void main() {
  testWidgets('each charge says its day and its reason, and only what can go has a button', (tester) async {
    await _pump(tester, _Port([
      _charge('a', LooseChargeState.ready),
      _charge('b', LooseChargeState.check),
      _charge('c', LooseChargeState.left),
      _charge('d', LooseChargeState.closed),
      _charge('e', LooseChargeState.unknown),
    ]));
    expect(find.textContaining('Clara Dubois: Drink a, '), findsOneWidget);
    expect(find.textContaining('20'), findsWidgets);
    expect(find.text('Put on the bill for February 2027'), findsNWidgets(2));
    expect(find.textContaining('To be checked'), findsNWidgets(2));
    expect(find.textContaining('No later bill comes'), findsOneWidget);
    expect(find.textContaining('are closed'), findsOneWidget);
    expect([for (final id in ['a', 'b', 'c', 'd', 'e']) _move(id).evaluate().length], [1, 1, 0, 0, 0]);
    expect(find.byKey(const ValueKey('loose-charges-all')), findsNothing, reason: 'one sure charge needs no action for all');
  });

  testWidgets('one charge goes onto the next bill, and the last one takes the card with it', (tester) async {
    final port = _Port([_charge('a', LooseChargeState.ready)]);
    await _pump(tester, port);
    await tester.tap(_move('a'));
    await tester.pumpAndSettle();
    expect(find.text('1 goes onto the next bill.'), findsOneWidget);
    expect(find.byKey(const ValueKey('loose-charges')), findsNothing);
  });

  testWidgets('the action for all takes the sure ones and leaves the ones to be checked', (tester) async {
    final port = _Port([
      _charge('a', LooseChargeState.ready),
      _charge('b', LooseChargeState.ready),
      _charge('c', LooseChargeState.check),
    ]);
    await _pump(tester, port);
    await tester.tap(find.byKey(const ValueKey('loose-charges-all')));
    await tester.pumpAndSettle();
    expect([for (final c in port.charges) c.id], ['c']);
  });

  testWidgets('a move without an answer says so, and the second try is the same request', (tester) async {
    final port = _Port([_charge('a', LooseChargeState.ready)])..moveFails = true;
    await _pump(tester, port);
    await tester.tap(_move('a'));
    await tester.pumpAndSettle();
    expect(port.charges, hasLength(1));
    expect(find.textContaining('could not be put onto the next bill'), findsOneWidget);
    port.moveFails = false;
    await tester.tap(_move('a'));
    await tester.pumpAndSettle();
    expect(port.charges, isEmpty);
    expect(port.requests.toSet(), hasLength(1));
  });

  testWidgets('a list that cannot be read is no empty list, and is asked again', (tester) async {
    final port = _Port([_charge('a', LooseChargeState.ready)])..readFails = true;
    await _pump(tester, port);
    expect(find.byKey(const ValueKey('loose-charges-failed')), findsOneWidget);
    port.readFails = false;
    await tester.tap(find.byKey(const ValueKey('loose-charges-retry')));
    await tester.pumpAndSettle();
    expect(_move('a'), findsOneWidget);
  });

  group('the Demo', () {
    DemoMoney billed(InvoiceKind kind) {
      final money = DemoMoney(events: FakeEventRepository());
      money.ledger.clear();
      money.invoices
        ..clear()
        ..add(soldTo('m-9', issuedAt: DateTime(2027, 1, 15)).copyWith(period: '2027-01', kind: kind));
      return money;
    }

    LedgerEntry drink(DateTime at) => LedgerEntry(
          id: 'late',
          memberId: 'm-9',
          kind: LedgerKind.charge,
          category: LedgerCategory.service,
          amountCents: 250,
          description: 'Drink x1',
          period: '2027-01',
          createdAt: at,
        );

    test('a month with its use billed sends a charge on, one with only its fee billed takes it', () {
      expect(demoOpenChargePeriod(billed(InvoiceKind.usage), 'm-9', '2027-01'), '2027-02');
      expect(demoOpenChargePeriod(billed(InvoiceKind.full), 'm-9', '2027-01'), '2027-02');
      expect(demoOpenChargePeriod(billed(InvoiceKind.subscription), 'm-9', '2027-01'), '2027-01');
    });

    test('a charge after the bill is found and moved once, with its day', () async {
      final money = billed(InvoiceKind.usage)..ledger.add(drink(DateTime(2027, 1, 20)));
      final port = DemoChargeBills(money);
      final loose = (await port.withoutBill('ws-1')).single;
      expect(loose.state, LooseChargeState.ready);
      expect(await port.toNextBill('ws-1', requestId: 'r-1', chargeIds: [loose.id]), 1);
      expect(await port.toNextBill('ws-1', requestId: 'r-2', chargeIds: [loose.id]), 0);
      expect(money.ledger.single.period, loose.toPeriod);
      expect(money.ledger.single.occurredOn, DateTime(2027, 1, 20));
      expect(await port.withoutBill('ws-1'), isEmpty);
    });

    test('a charge before the bill that the bill has no line for is to be checked', () async {
      final money = billed(InvoiceKind.usage)..ledger.add(drink(DateTime(2027, 1, 10)));
      expect((await DemoChargeBills(money).withoutBill('ws-1')).single.state, LooseChargeState.check);
    });
  });
}
