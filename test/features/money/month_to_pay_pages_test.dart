// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person has to pay for a month is one amount on the member's page, on the phone, at the desk and on paper: what
// the month's documents still ask, and what of the month no document holds.
import 'package:deskilo/features/members/presentation/widgets/member_money_card.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/money/domain/invoice_queries.dart';
import 'package:deskilo/features/money/domain/month_parts.dart';
import 'package:deskilo/features/money/domain/month_unbilled.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/bill_report.dart';
import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/money_faces.dart';

/// The month's subscription invoice of 120.00.
final _subscription = Invoice(
  id: 's',
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'U-s',
  issuedAt: kTestNow,
  title: kTestPeriod,
  period: kTestPeriod,
  kind: InvoiceKind.subscription,
  lines: const [InvoiceLine(kind: 'subscription', label: '100', amountCents: 12000)],
  totalCents: 12000,
  currency: 'EUR',
  memberName: 'Chiara Rossi',
  memberAddress: '',
  workspaceName: 'Test Space',
  workspaceAddress: '',
  issuerName: 'Owner',
  signature: 'sig',
);

/// A payment of [paid] matched to [_subscription].
InvoiceMatch _match(int paid, String resolution) =>
    InvoiceMatch(invoiceId: 's', paidCents: paid, resolution: resolution, matchedAt: kTestNow);

/// The books of a month with a fee of 120.00 and, where [used] is not 0, something used after the invoice.
DemoMoney _books({int used = 0, DemoMoney? into}) {
  final money = into ?? DemoMoney();
  money.statements[kTestPeriod] = Statement(
    period: kTestPeriod,
    subscriptionPct: 100,
    feeCents: 12000,
    includedHalfDays: 18,
    openDays: 21,
    usedHalfDays: 9,
    extraHalfDays: 0,
    overageCents: 0,
    creditsCents: -used,
    balanceCents: -12000 - used,
  );
  if (used != 0) {
    money.ledger.add(LedgerEntry(
      id: 'coffee',
      memberId: 'member-1',
      kind: LedgerKind.charge,
      category: LedgerCategory.service,
      amountCents: used,
      description: 'Coffee',
      period: kTestPeriod,
      createdAt: kTestNow.add(const Duration(hours: 1)),
    ));
  }
  return money;
}

/// The member's page over [money].
Future<void> _pumpMember(WidgetTester tester, DemoMoney money) async {
  await pumpApp(
    tester,
    const Scaffold(body: SingleChildScrollView(child: MemberMoneyCard(memberId: 'member-1', isSelf: false))),
    overrides: standardTestOverrides(money: money),
  );
  await tester.pumpAndSettle();
}

/// The first amount among the texts under [key], in cents; 0 where the text says that nothing is to be paid.
int? _amountAt(WidgetTester tester, Key key) {
  final texts = find.descendant(of: find.byKey(key), matching: find.byType(Text), matchRoot: true);
  for (final text in tester.widgetList<Text>(texts)) {
    if (text.data == 'Nothing to pay so far.' || (text.data ?? '').startsWith('Nothing to pay')) return 0;
    final amount = RegExp(r'([\d,]+)\.(\d\d)').firstMatch(text.data ?? '');
    if (amount != null) return int.parse('${amount[1]!.replaceAll(',', '')}${amount[2]}');
  }
  return null;
}

/// How the invoice of the month can stand: its books, and what is still to pay where nothing was used since.
final _table = <String, (void Function(DemoMoney), int)>{
  'paid': ((m) => m.invoiceMatchesStore['s'] = _match(12000, 'exact'), 0),
  'part paid': ((m) => m.invoiceMatchesStore['s'] = _match(5000, 'under_accepted'), 7000),
  'open': ((m) {}, 12000),
  'voided': ((m) => m.invoices[0] = _subscription.copyWith(voidedAt: kTestNow), 12000),
  'with a credit note': (
    (m) => m.invoices.add(
      _subscription.copyWith(
        id: 'c', number: 'U-c', period: null, totalCents: -3000, creditOfInvoiceId: 's',
        lines: const [InvoiceLine(kind: 'service', label: '', amountCents: -3000)],
      ),
    ),
    9000,
  ),
};

/// Reads the lines of a month like the Demo, or fails while [failing].
class _LinesUnread extends DemoInvoiceQueries {
  _LinesUnread(super._m);

  bool failing = true;

  @override
  Future<InvoicePreview> previewInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
  }) => failing
      ? Future.error(StateError('no answer'))
      : super.previewInvoice(workspaceId: workspaceId, memberId: memberId, period: period);
}

/// Books whose lines of a month cannot be read at first.
class _UnreadBooks extends DemoMoney {
  late final _LinesUnread lines = _LinesUnread(this);

  @override
  DemoInvoiceQueries get invoiceQueries => lines;
}

InvoiceLine _line(String kind, int cents, {int quantity = 1, int tax = 0}) =>
    InvoiceLine(kind: kind, label: '', amountCents: cents, quantity: quantity, taxCents: tax);

void main() {
  for (final MapEntry(key: state, value: (stand, rest)) in _table.entries) {
    for (final used in [0, 200]) {
      group('an invoice of 120.00, $state, ${used == 0 ? 'nothing' : '2.00'} used since', () {
        DemoMoney books() {
          final money = _books(used: used)..invoices.add(_subscription);
          stand(money);
          return money;
        }

        testWidgets("the member's page", (tester) async {
          await _pumpMember(tester, books());
          expect(_amountAt(tester, const ValueKey('member-month-balance')), rest + used);
        });

        testWidgets('the bill on the phone', (tester) async {
          await pumpFaces(tester, money: books());
          expect(_amountAt(tester, const ValueKey('money-month-balance')), rest + used);
          // Both parts are named where both are there; a voided invoice holds nothing, so the month is one part.
          final both = rest > 0 && used > 0 && state != 'voided';
          expect(find.byKey(const ValueKey('month-part-documents')), both ? findsOneWidget : findsNothing);
          expect(find.byKey(const ValueKey('month-part-notInvoiced')), both ? findsOneWidget : findsNothing);
        });

        testWidgets('the statement at the desk', (tester) async {
          await pumpFaces(tester, money: books(), size: const Size(1440, 900));
          expect(_amountAt(tester, const ValueKey('statement-desk-balance')), rest + used);
        });

        testWidgets('the printed bill and the printed statement', (tester) async {
          final money = books();
          await _pumpMember(tester, money);
          final container = ProviderScope.containerOf(tester.element(find.byType(MemberMoneyCard)));
          final settlement = await container.read(monthSettlementProvider('member-1', kTestPeriod).future);
          final data = billDataOf(money.statements[kTestPeriod]!, settlement: settlement);
          final amount = '€${(rest + used) ~/ 100}.00';
          expect(data['balance_amount'], rest + used == 0 ? amount : '-$amount');
          expect(data['total'], amount);
        });
      });
    }
  }

  group('a payment is counted once', () {
    testWidgets('one that waits to be matched is taken off, and named', (tester) async {
      final money = _books(used: 200)..invoices.add(_subscription);
      money.ledger.add(LedgerEntry(
        id: 'paid', memberId: 'member-1', kind: LedgerKind.credit, category: LedgerCategory.payment,
        amountCents: 12000, description: 'Transfer', period: kTestPeriod, createdAt: kTestNow,
      ));
      await _pumpMember(tester, money);
      expect(_amountAt(tester, const ValueKey('member-month-balance')), 200);
      expect(_amountAt(tester, const ValueKey('month-part-documents')), 12000);
      expect(_amountAt(tester, const ValueKey('month-part-notAssigned')), 12000);
    });

    testWidgets('one that waits for its approval stays in the amount, and is named', (tester) async {
      final money = _books()
        ..invoices.add(_subscription)
        ..invoiceMatchesStore['s'] = _match(12000, 'exact').copyWith(status: 'pending');
      await _pumpMember(tester, money);
      expect(_amountAt(tester, const ValueKey('member-month-balance')), 12000);
      expect(_amountAt(tester, const ValueKey('month-part-waiting')), 12000);
    });
  });

  group('what no invoice holds could not be read', () {
    testWidgets("the member's page says so without an amount, and reads it again", (tester) async {
      final unread = _UnreadBooks();
      await _pumpMember(tester, _books(used: 200, into: unread)..invoices.add(_subscription));
      expect(find.byKey(const ValueKey('month-part-unread')), findsOneWidget);
      expect(find.byKey(const ValueKey('member-month-balance')), findsNothing);
      unread.lines.failing = false;
      await tester.tap(find.byKey(const ValueKey('month-part-retry')));
      await tester.pumpAndSettle();
      expect(_amountAt(tester, const ValueKey('member-month-balance')), 12200);
    });

    for (final (name, size, key) in const [
      ('phone', Size(800, 1400), ValueKey('money-month-balance')),
      ('desk', Size(1440, 900), ValueKey('statement-desk-balance')),
    ]) {
      testWidgets('the $name shows no amount either', (tester) async {
        await pumpFaces(tester, money: _books(used: 200, into: _UnreadBooks())..invoices.add(_subscription), size: size);
        expect(find.byKey(const ValueKey('month-part-unread')), findsOneWidget);
        expect(_amountAt(tester, key), isNull);
      });
    }

    testWidgets('the bill is not printed, and is once the month is read', (tester) async {
      final unread = _UnreadBooks();
      await pumpFaces(tester, money: _books(used: 200, into: unread)..invoices.add(_subscription));
      final sheet = find.byWidgetPredicate((w) => '${w.key}'.contains('bill-export'));
      await tester.tap(find.byKey(const ValueKey('money-bill-pdf-export')));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      unread.lines.failing = false;
      await tester.tap(find.byKey(const ValueKey('print-read-retry')));
      await tester.pumpAndSettle();
      expect(sheet, findsWidgets);
    });

    test('nothing is stated on paper', () {
      final settlement = settlementOfPeriod(kTestPeriod, 'member-1', [_subscription], const {}, monthLines: null);
      expect(monthBalanceCents(-12200, settlement), isNull);
      expect(monthPartsOf(settlement).single.kind, MonthPartKind.unread);
      expect(billDataOf(_books().statements[kTestPeriod]!, settlement: settlement)['balance_amount'], '—');
    });
  });

  group('what the documents of a month hold', () {
    int? open(List<InvoiceLine> now, InvoiceKind kind, List<InvoiceLine> held) => switch (unbilledOf(
      now, [_subscription.copyWith(kind: kind, lines: held)])) {
      final part? => part.chargesCents - part.paymentsCents - part.creditsCents,
      null => null,
    };
    final fee = _line('subscription', 12000), coffee = _line('service', 200);

    test('a full invoice holds its own lines, one each', () {
      expect(open([fee, coffee], InvoiceKind.full, [fee, coffee]), 0);
      expect(open([fee, coffee, coffee], InvoiceKind.full, [fee, coffee]), 200);
    });

    test('a usage invoice leaves the fee, a subscription invoice the use', () {
      expect(open([fee, coffee], InvoiceKind.usage, [coffee]), 12000);
      expect(open([fee, coffee], InvoiceKind.subscription, [fee]), 200);
    });

    test('half-days beyond those invoiced cost their rate; fewer cost nothing', () {
      expect(open([_line('overage', 3000, quantity: 3)], InvoiceKind.usage, [_line('overage', 1600, quantity: 2)]), 1000);
      expect(open([_line('overage', 800)], InvoiceKind.usage, [_line('overage', 1600, quantity: 2)]), 0);
      expect(open([_line('desk', 1500)], InvoiceKind.usage, [_line('desk', 1000)]), 500);
    });

    test('a payment an invoice took off is not taken off again, a new one is', () {
      final paid = _line('payment', -5000);
      expect(open([fee, paid], InvoiceKind.full, [fee, paid]), 0);
      expect(open([fee, _line('payment', -2000)], InvoiceKind.full, [fee, paid]), 0, reason: 'what is left of it');
      expect(open([fee, paid, paid], InvoiceKind.full, [fee, paid]), -5000);
    });

    test('the tax an invoice added to a line is no use of its own', () {
      expect(open([coffee], InvoiceKind.usage, [_line('service', 220, tax: 20)]), 0);
    });

    test('a document of an unknown kind leaves it unknown', () {
      expect(open([coffee], InvoiceKind.unknown, const []), isNull);
    });
  });
}
