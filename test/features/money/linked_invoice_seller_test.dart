// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the seller sees of an invoice that goes straight to a linked business: the ticked line, the delivery after the
// issue, and its result in words.
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_month_flow.dart';
import 'package:deskilo/features/money/presentation/widgets/linked_delivery.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/linked_invoices.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Lets the page come to rest.
Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle();

void main() {
  late LinkedServer server;
  setUp(() => server = LinkedServer());

  /// A check step with a line for each customer, whose buttons "issue" their invoices.
  Future<void> open(WidgetTester tester, double width, {StateError? linksError}) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(width, 900);
    addTearDown(tester.view.reset);
    final choice = LinkedDeliveryChoice();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          linkedInvoiceRepositoryProvider.overrideWithValue(server),
          billingPartyLinksProvider.overrideWith(
            (ref, _) async => linksError != null
                ? throw linksError
                : [
                    linkTo('numa', 'Agence Numa'),
                    linkTo('lumen', 'Yoga Lumen'),
                    linkTo('asked', 'Coworkonti', state: BillingPartyLinkState.requested),
                    linkTo('twice', 'Bureau Nord'),
                    linkTo('twice', 'Bureau Sud'),
                  ],
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => Column(
                children: [
                  for (final id in ['numa', 'lumen', 'asked', 'twice', 'nobody'])
                    LinkedDeliveryLine(workspaceId: 'w', memberId: id, choice: choice),
                  for (final ids in [
                    ['numa'],
                    ['numa', 'lumen', 'asked', 'twice'],
                  ])
                    TextButton(
                      onPressed: () => LinkedDeliveryRun(ref, context, choice, 'w').deliver({for (final id in ids) id: 'inv-$id'}),
                      child: Text('issue ${ids.length}'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(tester);
  }

  for (final width in [390.0, 1440.0]) {
    group('at $width', () {
      testWidgets('only a customer with one confirmed link has the line, ticked', (tester) async {
        await open(tester, width);
        expect(find.text('Goes straight to Agence Numa'), findsOneWidget);
        expect(find.byType(Checkbox), findsNWidgets(2));
        expect(tester.widgetList<Checkbox>(find.byType(Checkbox)).every((c) => c.value!), isTrue);
      });

      testWidgets('ticked it is delivered and said', (tester) async {
        await open(tester, width);
        await tester.tap(find.text('issue 1'));
        await _settle(tester);
        expect(server.asked.map((a) => a.$1), ['inv-numa']);
        expect(find.text('Delivered to Agence Numa'), findsOneWidget);
      });

      testWidgets('unticked it is not delivered', (tester) async {
        await open(tester, width);
        await tester.tap(find.text('Goes straight to Agence Numa'));
        await tester.pump();
        await tester.tap(find.text('issue 1'));
        await _settle(tester);
        expect(server.asked, isEmpty);
      });

      for (final (state, words) in [
        (LinkedDeliveryState.noPurchases, 'Agence Numa does not take invoices here'),
        (LinkedDeliveryState.noLink, 'Not delivered: the two businesses are not linked both ways'),
        (LinkedDeliveryState.copy, 'Not delivered: a copy of a business delivers nothing'),
      ]) {
        testWidgets('${state.name} is said, with nothing to send again', (tester) async {
          server.answers['inv-numa'] = [state];
          await open(tester, width);
          await tester.tap(find.text('issue 1'));
          await _settle(tester);
          expect(find.text(words), findsOneWidget);
          expect(find.text('Send again'), findsNothing);
        });
      }

      testWidgets('a lost answer is sent again under the same request', (tester) async {
        server.answers['inv-numa'] = [StateError('lost')];
        await open(tester, width);
        await tester.tap(find.text('issue 1'));
        await _settle(tester);
        expect(find.text('Not delivered'), findsOneWidget);
        await tester.tap(find.text('Send again'));
        await _settle(tester);
        expect(server.asked, hasLength(2));
        expect(server.asked.toSet(), hasLength(1));
        expect(find.text('Delivered to Agence Numa'), findsOneWidget);
      });

      testWidgets('of several, one that fails stops none and is named', (tester) async {
        server.answers['inv-numa'] = [StateError('lost')];
        await open(tester, width);
        await tester.tap(find.text('issue 4'));
        await _settle(tester);
        expect(server.asked.map((a) => a.$1), ['inv-numa', 'inv-lumen']);
        expect(find.textContaining('1 invoice delivered'), findsOneWidget);
        expect(find.textContaining('Agence Numa: Not delivered'), findsOneWidget);
      });

      testWidgets('whoever may not read the links has no line, and nothing is delivered', (tester) async {
        await open(tester, width, linksError: StateError('denied'));
        expect(find.byType(Checkbox), findsNothing);
        await tester.tap(find.text('issue 1'));
        await _settle(tester);
        expect(server.asked, isEmpty);
      });

      testWidgets('an older server offers nothing', (tester) async {
        server.older = true;
        await open(tester, width);
        expect(find.byType(Checkbox), findsNothing);
      });
    });
  }

  /// The month to invoice, with [now] as what it comes to when Issue is pressed.
  Future<DemoMoney> openMonth(WidgetTester tester, double width, {required int now}) async {
    final money = DemoMoney();
    List<ToInvoiceEntry> entries(int numa) => [
      (memberId: 'numa', name: 'Numa', totalCents: numa, kind: InvoiceKind.full),
      (memberId: 'ben', name: 'Ben Birk', totalCents: 4550, kind: InvoiceKind.full),
    ];
    for (final id in ['numa', 'ben']) {
      money.ledger.add(
        LedgerEntry(
          id: 'l-$id',
          memberId: id,
          kind: LedgerKind.charge,
          category: LedgerCategory.service,
          amountCents: 450,
          description: 'Coffee',
          period: '2026-10',
          createdAt: DateTime(2026, 10),
        ),
      );
    }
    await pumpApp(
      tester,
      InvoiceMonthFlow(
        period: '2026-10',
        entries: entries(12000),
        currency: 'EUR',
        workspaceId: 'ws-1',
        onFixCustomer: (_) async {},
        onFixBusiness: () async {},
      ),
      size: Size(width, 900),
      overrides: [
        ...standardTestOverrides(money: money, workspace: FakeWorkspaceRepository.withWorkspace()),
        invoicingOverviewProvider.overrideWith(
          (ref) async => (period: '2026-10', toInvoice: entries(now), open: const <OpenInvoiceEntry>[], unchecked: const <String>{}),
        ),
        linkedInvoiceRepositoryProvider.overrideWithValue(server),
        billingPartyLinksProvider.overrideWith(
          (ref, _) async => [linkTo('numa', 'Agence Numa')],
        ),
      ],
    );
    await _settle(tester);
    expect(find.text('Goes straight to Agence Numa'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('invoice-month-issue')));
    await _settle(tester);
    return money;
  }

  for (final width in [390.0, 1440.0]) {
    testWidgets('a month issued at $width delivers the linked customer only, after its invoice', (tester) async {
      final money = await openMonth(tester, width, now: 12000);
      expect(money.invoices, hasLength(2));
      expect(server.asked.map((a) => a.$1), [money.invoices.singleWhere((i) => i.memberId == 'numa').id]);
      expect(find.text('Delivered to Agence Numa'), findsOneWidget);
    });

    testWidgets('a month that is not issued at $width delivers nothing', (tester) async {
      final money = await openMonth(tester, width, now: 13000);
      expect(money.invoices, isEmpty);
      expect(server.asked, isEmpty);
    });
  }

  test('the Demo delivers to no customer with two confirmed links', () async {
    final demo = FakeLinkedInvoices(
      workspaceId: () => 'w',
      invoicesOf: (_) async => [soldTo('twice')],
      linksOf: (_) async => [linkTo('twice', 'Bureau Nord'), linkTo('twice', 'Bureau Sud')],
      now: () => DateTime.utc(2026, 12, 25),
    );
    expect(await demo.deliver('inv-1', 'r'), LinkedDeliveryState.noLink);
    expect(await demo.deliveriesOf('w'), isEmpty);
  });

  test('the Demo delivers nothing it does not know', () async {
    final demo = FakeLinkedInvoices(
      workspaceId: () => 'w',
      invoicesOf: (_) async => const [],
      linksOf: (_) async => const [],
      now: () => DateTime.utc(2026, 12, 25),
    );
    await expectLater(demo.deliver('inv', 'r'), throwsStateError);
    expect(await demo.deliveriesOf('w'), isEmpty);
  });
}
