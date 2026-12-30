// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages of an invoice and of its credit note: what settled it, the link
// from one to the other, the reason, and what was or is to be paid back.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/application/unassigned_money.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/reminder_evidence_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/pump_app.dart';

Invoice _doc(
  String id,
  int total, {
  required DateTime on,
  String? creditOf,
  String reason = '',
}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'exemple',
  number: 'INV-$id',
  issuedAt: on,
  title: '',
  lines: [InvoiceLine(label: 'Chair', amountCents: total)],
  totalCents: total,
  currency: 'EUR',
  memberName: 'SASU Exemple',
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Owner',
  signature: 'sig',
  dueOn: DateTime(2026, 12, 30),
  creditOfInvoiceId: creditOf,
  correctionReason: reason,
);

InvoiceMatch _match(String id, int cents, String resolution, DateTime on, {String status = 'confirmed'}) =>
    InvoiceMatch(invoiceId: id, paidCents: cents, resolution: resolution, matchedAt: on, status: status);

final _sold = _doc('1', 373680, on: DateTime(2026, 12, 3));
final _taken = _doc('2', -17760, on: DateTime(2026, 12, 10), creditOf: '1', reason: 'Scratched on arrival');
final _paidSold = _doc('3', 10000, on: DateTime(2026, 12, 4));
final _owed = _doc('4', -9759, on: DateTime(2026, 12, 11), creditOf: '3');

Finder _k(String key) => find.byKey(ValueKey(key));

Finder _in(String key, String text) =>
    find.descendant(of: _k(key), matching: find.textContaining(text));

/// Opens the page of document [id] at its address; every other document opens at its own, as in the app.
Future<void> _pump(
  WidgetTester tester,
  String id, {
  double width = 390,
  Map<String, InvoiceMatch> refund = const {},
  Invoice? taken,
  List<CreditNoteRefund> parts = const [],
  bool partsFail = false,
}) async {
  final router = GoRouter(
    initialLocation: Routes.invoice(id),
    routes: [
      GoRoute(
        path: Routes.invoice(':id'),
        builder: (_, state) => InvoicePage(invoiceId: state.pathParameters['id']!),
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    overrides: [
      clockProvider.overrideWithValue(FixedClock(DateTime(2026, 12, 22, 12))), realClockProvider.overrideWithValue(FixedClock(DateTime(2026, 12, 22, 12))),
      invoicesProvider.overrideWith((ref) async => [_sold, taken ?? _taken, _paidSold, _owed]),
      invoiceMatchesProvider.overrideWith(
        (ref) async => {
          '1': _match('1', 355920, 'under_accepted', DateTime(2026, 12, 15)),
          '3': _match('3', 10000, 'exact', DateTime(2026, 12, 15)),
          ...refund,
        },
      ),
      creditNoteRefundsProvider.overrideWith(
        (ref) async => partsFail ? throw StateError('parts') : creditNoteRefundsByNote(parts),
      ),
      invoiceRemindersProvider.overrideWith((ref) async => const {}),
      dunningRulesProvider.overrideWith((ref) async => const DunningRules()),
      unassignedMoneyProvider.overrideWith(
        (ref) async => const UnassignedMoney(currency: 'EUR', paymentsOf: {}),
      ),
      dunningHoldsProvider.overrideWith((ref) async => const {}),
      invoiceTransmissionsProvider.overrideWith((ref) async => const {}),
      eventsProvider.overrideWith((ref) async => const []),
      reminderEvidenceProvider.overrideWith((ref, invoiceId) async => const []),
    ],
    size: Size(width, width < 600 ? 5000 : 2400),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets('at ${width.toInt()} px the invoice is settled by payment and '
        'credit, and its story opens the credit note', (tester) async {
      await _pump(tester, '1', width: width);
      expect(
        _in('invoice-page-summary', 'Settled: €3,559.20 paid, €177.60 credited'),
        findsOneWidget,
      );
      expect(_in('invoice-page-summary', 'Paid in full'), findsNothing);
      expect(_in('invoice-page-story', 'Credit note INV-2: -€177.60'), findsOneWidget);
      expect(_in('invoice-page-story', 'Reason: Scratched on arrival'), findsOneWidget);
      expect(_in('invoice-page-story', 'pay back'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(_k('invoice-story-credit-2'));
      await tester.pumpAndSettle();
      expect(_k('invoice-page-2'), findsOneWidget);
      // The credit note's page names its invoice, and no refund.
      expect(_in('invoice-page-2', 'For invoice INV-1'), findsOneWidget);
      expect(_in('invoice-page-2', 'Taken off the invoice'), findsOneWidget);
      expect(_in('invoice-page-2', 'Reason: Scratched on arrival'), findsOneWidget);
      expect(_in('invoice-page-2', '-€177.60'), findsWidgets);
    });
  }

  testWidgets('a reason from the list is told in words on both pages', (tester) async {
    for (final id in ['1', '2']) {
      await _pump(tester, id, taken: _taken.copyWith(correctionReason: 'price_agreed_later'));
      expect(find.textContaining('Reason: Price agreed later'), findsWidgets);
      expect(find.textContaining('price_agreed_later'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a refund that is due, one that waits and one paid back are told '
      'on both pages', (tester) async {
    await _pump(tester, '4');
    expect(_in('invoice-page-summary', '-€97.59'), findsOneWidget);
    expect(_in('invoice-page-story', '€97.59 to pay back'), findsOneWidget);
    expect(_in('invoice-page-story', 'Reason'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    await _pump(tester, '3');
    expect(_in('invoice-page-story', '€97.59 to pay back'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await _pump(tester, '3', refund: {
      '4': _match('4', -9759, 'refunded', DateTime(2026, 12, 18), status: 'pending'),
    });
    expect(
      _in('invoice-page-story', '€97.59 to pay back, waiting for a second approval'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());

    await _pump(tester, '4', refund: {
      '4': _match('4', -9759, 'refunded', DateTime(2026, 12, 18)),
    });
    expect(_in('invoice-page-story', '€97.59 paid back · Dec 18'), findsOneWidget);
  });

  testWidgets('every part is told with its amount, its day and its way, on both pages', (tester) async {
    CreditNoteRefund part(int cents, int day, {RefundWay? way, bool pending = false}) => CreditNoteRefund(
      invoiceId: '4',
      amountCents: cents,
      paidAt: DateTime(2026, 12, day, 12),
      way: way,
      pending: pending,
    );
    for (final id in ['4', '3']) {
      await _pump(
        tester,
        id,
        refund: {'4': _match('4', 6000, 'refunded', DateTime(2026, 12, 20))},
        parts: [
          part(1000, 17), // recorded without a way
          part(2000, 18, way: RefundWay.cash),
          part(3000, 19, way: RefundWay.credit),
          part(1000, 20, way: RefundWay.transfer, pending: true),
        ],
      );
      for (final words in [
        '€10.00 paid back · Dec 17',
        '€20.00 paid back · Dec 18 · Cash',
        '€30.00 kept as credit · Dec 19',
        '€10.00 to pay back, waiting for a second approval · Dec 20 · Bank transfer',
        '€37.59 to pay back',
      ]) {
        expect(find.descendant(of: _k('invoice-page-story'), matching: find.text(words)), findsOneWidget, reason: '$id: $words');
      }
      expect(_k('invoice-page-refund'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('parts that could not be read are said beside what is known', (tester) async {
    await _pump(tester, '4', partsFail: true);
    expect(_in('invoice-page-story', '€97.59 to pay back'), findsOneWidget);
    expect(_in('invoice-page-story', 'could not be read'), findsOneWidget);
    expect(_k('invoice-story-refunds-retry-4'), findsOneWidget);
    expect(_k('invoice-page-refund'), findsNothing);
  });
}
