// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the seller sees of an invoice that goes straight to a linked business: the ticked line, the delivery after the
// issue, and its result in words.
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_freelancer_seed.dart' show demoBillingPartyLinks;
import 'package:deskilo/core/demo/seed/demo_linked_invoice_seed.dart' show demoLinkedInvoices;
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_month_flow.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_detail_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/linked_delivery.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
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

/// Lets the futures and frames of one step finish.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A page whose button opens the sheet of [invoice].
class _SheetOpener extends ConsumerWidget {
  const _SheetOpener(this.invoice);

  final Invoice invoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: TextButton(
      key: const ValueKey('open-sheet'),
      onPressed: () => showInvoiceDetailSheet(
        context,
        ref: ref,
        view: InvoiceDetailView(invoice: invoice, match: null, canIssue: true, isEu: false),
      ),
      child: const Text('Open'),
    ),
  );
}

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
        expect(find.byType(Checkbox), findsNWidgets(2), reason: 'a customer with two links is asked instead');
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
        (LinkedDeliveryState.copy, 'Not delivered: a real business and a test business exchange no invoices'),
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
      (memberId: 'numa', name: 'Numa', totalCents: numa, kind: InvoiceKind.full, wasMember: null),
      (memberId: 'ben', name: 'Ben Birk', totalCents: 4550, kind: InvoiceKind.full, wasMember: null),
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

  /// The page of the invoice [sale] of the linked customer, or of [customer], in the hands of a person with [rights].
  Future<void> openInvoice(
    WidgetTester tester,
    double width, {
    Invoice? sale,
    List<BillingPartyLink>? links,
    Set<WorkspacePermission> rights = const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances},
    Widget Function(Invoice)? page,
  }) async {
    final invoice = sale ?? soldTo('numa');
    await pumpApp(
      tester,
      page?.call(invoice) ?? InvoicePage(invoiceId: invoice.id),
      size: Size(width, 1400),
      overrides: [
        ...standardTestOverrides(money: DemoMoney()..invoices.add(invoice)),
        myPermissionsProvider.overrideWithValue(rights),
        linkedInvoiceRepositoryProvider.overrideWithValue(server),
        billingPartyLinksProvider.overrideWith((ref, _) async => links ?? [linkTo('numa', 'Agence Numa')]),
      ],
    );
    await _frames(tester);
  }

  /// Presses the control under [key], brought into sight first.
  Future<void> press(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await _frames(tester);
  }

  /// That the opened invoice says nothing of a delivery and offers none.
  Future<void> expectNothing(WidgetTester tester) async {
    expect(find.textContaining('elivered'), findsNothing);
    expect(find.text('Send again'), findsNothing);
    if (find.byKey(const ValueKey('invoice-page-more')).evaluate().isEmpty) return;
    await press(tester, 'invoice-page-more');
    expect(find.byKey(const ValueKey('invoice-more-linked-send')), findsNothing);
  }

  final before = DateTime.utc(2026, 12, 5, 12);

  for (final width in [390.0, 1440.0]) {
    group('the opened invoice at $width', () {
      testWidgets('says to whom it was delivered and since when, and nothing of what became of it there', (tester) async {
        server.delivered['inv-1'] = deliveredTo('Agence Numa');
        await openInvoice(tester, width);
        final said = tester.widget<Text>(find.byKey(const ValueKey('linked-invoice-delivered'))).data!;
        expect(said, startsWith('Delivered to Agence Numa · '));
        expect(said, contains('20'));
        expect(find.text('Send again'), findsNothing);
      });

      for (final (became, word) in const [
        (LinkedBecame.handedOver, 'Handed over'),
        (LinkedBecame.unopened, 'Opened by nobody yet'),
        (LinkedBecame.refused, 'Refused · '),
      ]) {
        testWidgets('says "$word" where the server tells it, and never that it is paid', (tester) async {
          final refused = became == LinkedBecame.refused;
          server.delivered['inv-1'] = LinkedInvoiceDelivery(
            deliveredTo('Agence Numa').at,
            businessId: deliveredTo('Agence Numa').businessId,
            business: 'Agence Numa',
            became: became,
            refusedOn: refused ? DateTime(2026, 12, 22) : null,
            refusedReason: refused ? 'Wrong price' : '',
          );
          await openInvoice(tester, width);
          final note = find.byKey(const ValueKey('linked-invoice-became'));
          final said = [
            for (final t in tester.widgetList<Text>(find.descendant(of: note, matching: find.byType(Text)))) t.data ?? '',
          ];
          expect(said.first, startsWith(word));
          expect(said.join(' ').toLowerCase(), isNot(contains('paid')));
          expect(find.text('Wrong price'), refused ? findsOneWidget : findsNothing);
        });
      }

      testWidgets('not delivered since the link, it is sent again and then says so', (tester) async {
        server.answers['inv-1'] = [StateError('lost')];
        await openInvoice(tester, width);
        expect(find.text('Not delivered'), findsOneWidget);
        await press(tester, 'linked-invoice-again');
        await press(tester, 'linked-invoice-again');
        expect(server.asked, hasLength(2));
        expect(server.asked.toSet(), hasLength(1), reason: 'the same request, for the first answer was lost');
        expect(find.byKey(const ValueKey('linked-invoice-delivered')), findsOneWidget);
        expect(find.byKey(const ValueKey('linked-invoice-again')), findsNothing);
      });

      testWidgets('issued before the link it is sent from More, and is not called undelivered', (tester) async {
        await openInvoice(tester, width, sale: soldTo('numa', issuedAt: before));
        expect(find.text('Not delivered'), findsNothing);
        await press(tester, 'invoice-page-more');
        expect(find.text('Send to Agence Numa'), findsOneWidget);
        await press(tester, 'invoice-more-linked-send');
        expect(server.asked.map((a) => a.$1), ['inv-1']);
        expect(find.byKey(const ValueKey('linked-invoice-delivered')), findsOneWidget);
      });

      testWidgets('cancelled, it has neither', (tester) async {
        await openInvoice(tester, width, sale: soldTo('numa', voidedAt: DateTime.utc(2026, 12, 16)));
        await expectNothing(tester);
      });

      testWidgets('of a customer without a link it has neither', (tester) async {
        await openInvoice(tester, width, links: const []);
        await expectNothing(tester);
      });

      testWidgets('without the right to issue invoices it has neither', (tester) async {
        await openInvoice(tester, width, rights: const {WorkspacePermission.viewFinances});
        await expectNothing(tester);
      });

      testWidgets('on an older server it has neither', (tester) async {
        server.older = true;
        await openInvoice(tester, width);
        await expectNothing(tester);
      });

      testWidgets('its sheet closes and sends, for either kind', (tester) async {
        for (final (key, sale) in [
          ('linked-invoice-again', soldTo('numa')),
          ('linked-invoice-send', soldTo('numa', issuedAt: before)),
        ]) {
          server
            ..asked.clear()
            ..delivered.clear();
          await openInvoice(tester, width, sale: sale, page: _SheetOpener.new);
          await press(tester, 'open-sheet');
          await press(tester, key);
          expect(find.byKey(const ValueKey('invoice-detail-number')), findsNothing, reason: 'the sheet is closed');
          expect(server.asked.map((a) => a.$1), ['inv-1']);
          expect(find.text('Delivered to Agence Numa'), findsOneWidget);
          await tester.pumpWidget(const SizedBox());
        }
      });
    });
  }

  test('a draft has no standing with a linked business', () {
    final draft = soldTo('numa', number: '');
    expect(
      linkedStandingOf(
        draft,
        links: {
          'numa': [linkTo('numa', 'Agence Numa')],
        },
        deliveries: const {},
        dayOf: (t) => DateTime(t.year, t.month, t.day),
      ),
      isNull,
    );
  });

  test("the Demo has Kessler Conseil's invoice delivered to the practice, a customer linked to it", () async {
    final fixture = DemoFixture.build()..becomePersona(DemoPersona.member);
    final deliveries = await demoLinkedInvoices(
      fixture,
      workspaceId: () => demoFreelancerSpaceId,
      now: () => fixture.seededAt,
    ).deliveriesOf(demoFreelancerSpaceId);
    final money = fixture.space(DemoSpaceKey.freelancer).money;
    final invoice = (await money.invoiceQueries.fetchInvoices(demoFreelancerSpaceId)).singleWhere(
      (i) => i.number == 'KC-2026-0003',
    );
    final links = confirmedLinks(await demoBillingPartyLinks(fixture).linksOf(demoFreelancerSpaceId));
    expect(links[invoice.memberId]?.single.targetWorkspaceId, demoPracticeSpaceId);
    expect(links[invoice.memberId]!.single.decidedAt!.isBefore(invoice.issuedAt), isTrue);
    expect(
      linkedStandingOf(invoice, links: links, deliveries: deliveries!, dayOf: (t) => DateTime(t.year, t.month, t.day)),
      LinkedStanding.delivered,
    );
  });

  test('the Demo delivers to a customer with two confirmed links once one is chosen', () async {
    final demo = FakeLinkedInvoices(
      workspaceId: () => 'w',
      invoicesOf: (_) async => [soldTo('twice')],
      linksOf: (_) async => [linkTo('twice', 'Bureau Nord'), linkTo('twice', 'Bureau Sud')],
      now: () => DateTime.utc(2026, 12, 25),
    );
    expect((await demo.deliver('inv-1', 'r')).state, LinkedDeliveryState.choose);
    expect(await demo.deliveriesOf('w'), isEmpty);
    expect((await demo.deliver('inv-1', 'r', businessId: 'w-Bureau Sud')).state, LinkedDeliveryState.delivered);
    expect((await demo.deliveriesOf('w'))!['inv-1']!.business, 'Bureau Sud');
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
