// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The forms that issue, with a linked customer in them: a customer further down a long list than the window shows is
// delivered as well, links still being read are waited for, and a tick taken away before a lost answer stays away.
import 'dart:async';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/features/money/application/issue_credit_note.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/domain/invoicing_wizard.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_credit_note_sheet.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/invoicing_wizard_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' show ClientException;

import '../../helpers/at_once_desk.dart';
import '../../helpers/demo_money.dart';
import '../../helpers/linked_invoices.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/invoices.dart' show seededMoney;
import '../../helpers/test_session.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// The ticked line of [customer].
Checkbox _line(WidgetTester tester, String customer) =>
    tester.widget(find.descendant(of: _key('linked-delivery-$customer'), matching: find.byType(Checkbox)));

/// A few frames, for a page whose marks keep turning.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Presses the control under [key], brought into sight first.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await _frames(tester);
}

/// The commands of credit notes; the answer to an issue is lost while [lost].
class _CreditNotes extends Fake implements StandaloneInvoiceCommands {
  bool lost = true;

  @override
  Future<CreditNotePreview> previewCreditNote({
    required String workspaceId,
    required String invoiceId,
    required List<({String lineId, String quantity})> lines,
    CreditNoteGoods? goods,
  }) async => const CreditNotePreview(
    netCents: 1000,
    vatCents: 200,
    totalCents: 1200,
    currency: 'EUR',
    stillDueCents: 0,
    refundDueCents: 0,
    hasGoods: false,
    goodsPlaces: [],
  );

  @override
  Future<StandaloneIssued> issueCreditNote({
    required String workspaceId,
    required String invoiceId,
    required String requestId,
    required List<({String lineId, String quantity})> lines,
    String? reason,
    CreditNoteGoods? goods,
  }) async => lost ? throw ClientException('lost') : const StandaloneIssued(invoiceId: 'cn-1', number: 'AV-1', replayed: false);
}

void main() {
  late LinkedServer server;
  setUp(() => server = LinkedServer());

  /// The server's deliveries, and [links] as the links of the customers.
  List<Override> linked(FutureOr<List<BillingPartyLink>> Function() links) => [
    linkedInvoiceRepositoryProvider.overrideWithValue(server),
    billingPartyLinksProvider.overrideWith((ref, _) async => links()),
  ];

  /// The issue step of the month with forty customers; the last one stands far below the window.
  Future<DemoMoney> openWizard(WidgetTester tester, FutureOr<List<BillingPartyLink>> Function() links) async {
    final money = await seededMoney(matched: false);
    final ids = [for (var i = 10; i < 50; i++) 'member-$i'];
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..memberNames = {'member-1': 'Flo', for (final id in ids) id: 'Customer $id'}
      ..otherMembers.addAll([
        for (final id in ids)
          Member(
            id: id,
            workspaceId: 'ws-1',
            userId: 'user-$id',
            isAdmin: false,
            isOwner: false,
            status: MemberStatus.active,
          ),
      ]);
    await pumpApp(
      tester,
      const InvoicingWizardScreen(initialRun: WizardRun.startOfMonth),
      size: const Size(800, 700),
      overrides: [...standardTestOverrides(workspace: workspace, money: money), ...linked(links)],
    );
    await _frames(tester);
    await _press(tester, 'wizard-step-issue');
    return money;
  }

  /// Issues all from the step, whose button stands below the forty rows, without a look at any of them.
  Future<void> issueAll(WidgetTester tester) async {
    final list = tester.widget<ListView>(find.byType(ListView).last);
    final children = (list.childrenDelegate as SliverChildListDelegate).children;
    (children.last as FilledButton).onPressed!();
    await _frames(tester);
  }

  /// The invoice of the last of the forty customers.
  String lastInvoice(DemoMoney money) => money.invoices.lastWhere((i) => i.memberId == 'member-49').id;

  testWidgets('a linked customer below the window is delivered though the row was never drawn', (tester) async {
    final money = await openWizard(tester, () => [linkTo('member-49', 'Agence Numa')]);
    expect(_key('linked-delivery-member-49'), findsNothing, reason: 'below the window');
    await issueAll(tester);
    expect(server.asked.map((a) => a.$1), [lastInvoice(money)]);
    expect(find.text('Delivered to Agence Numa'), findsOneWidget);
  });

  testWidgets('links still being read when Issue is pressed are waited for', (tester) async {
    final reading = Completer<List<BillingPartyLink>>();
    final money = await openWizard(tester, () => reading.future);
    await issueAll(tester);
    expect(server.asked, isEmpty);
    reading.complete([linkTo('member-49', 'Agence Numa')]);
    await _frames(tester);
    expect(server.asked.map((a) => a.$1), [lastInvoice(money)]);
  });

  testWidgets('links that cannot be read leave the invoices issued as ever', (tester) async {
    final money = await openWizard(tester, () => throw StateError('denied'));
    await issueAll(tester);
    expect(lastInvoice(money), isNotEmpty);
    expect(server.asked, isEmpty);
    expect(tester.takeException(), isNull);
  });

  /// A confirmed order of the linked customer c-1, on its own page.
  Future<AtOnceDesk> openOrder(WidgetTester tester) async {
    final desk = AtOnceDesk();
    desk.orders.seedConfirmed(
      'ws-1',
      subjectId: 'c-1',
      lines: AtOnceDesk.lines(),
      orderedOn: AtOnceDesk.day,
    );
    await pumpApp(
      tester,
      null,
      size: const Size(1000, 1800),
      router: GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const CustomerOrderScreen(orderId: 'order-1')),
          GoRoute(path: '/invoices/:id', builder: (_, _) => const SizedBox()),
        ],
      ),
      overrides: [
        ...standardTestOverrides(),
        customerOrderRepositoryProvider.overrideWithValue(desk.orders),
        billingCustomerRepositoryProvider.overrideWithValue(
          FakeBillingCustomerRepository()..seed(
            'ws-1',
            const BillingParty(
              subjectId: 'c-1',
              revision: 1,
              capacity: 'business',
              draft: BillingPartyDraft(company: 'Agence Numa', city: 'Lyon', countryCode: 'FR'),
            ),
          ),
        ),
        billingCustomersReadableProvider.overrideWithValue(true),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
        ...linked(() => [linkTo('c-1', 'Agence Numa')]),
      ],
    );
    await _frames(tester);
    return desk;
  }

  testWidgets('the invoice of an order goes straight to its linked customer', (tester) async {
    await openOrder(tester);
    await _press(tester, 'order-invoice');
    await _press(tester, 'order-invoice-check');
    expect(find.text('Goes straight to Agence Numa'), findsOneWidget);
    await _press(tester, 'order-invoice-issue');
    expect(server.asked.map((a) => a.$1), ['demo-order-invoice-order-1']);
    expect(find.text('Delivered to Agence Numa'), findsOneWidget);
  });

  testWidgets('unticked, answer lost, closed and opened again: the order is invoiced and not delivered', (tester) async {
    final desk = await openOrder(tester);
    await _press(tester, 'order-invoice');
    await _press(tester, 'order-invoice-check');
    await tester.tap(find.text('Goes straight to Agence Numa'));
    await tester.pump();
    desk.orders.failNext = ClientException('lost');
    await _press(tester, 'order-invoice-issue');
    Navigator.of(tester.element(_key('order-invoice-check'))).pop();
    await _frames(tester);
    await _press(tester, 'order-invoice');
    await _press(tester, 'order-invoice-check');
    expect(_line(tester, 'c-1').value, isFalse, reason: 'the tick was taken away before');
    await _press(tester, 'order-invoice-issue');
    expect(_key('order-invoice-done'), findsOneWidget);
    expect(server.asked, isEmpty);
  });

  /// The page behind the credit note of an invoice of the linked customer c-1; its button opens the note.
  Future<_CreditNotes> openInvoice(WidgetTester tester, {List<BillingPartyLink>? links}) async {
    final notes = _CreditNotes();
    final session = TestSession();
    final sale = soldTo('c-1');
    await pumpApp(
      tester,
      Scaffold(
        body: Consumer(
          builder: (context, _, _) => TextButton(
            key: const ValueKey('open-credit-note'),
            onPressed: () => InvoiceCreditNoteSheet(context, sale, [sale]).show(),
            child: const Text('Credit note'),
          ),
        ),
      ),
      size: const Size(390, 1200),
      overrides: [
        ...standardTestOverrides(),
        session.override,
        creditNoteIssuanceProvider.overrideWithValue(CreditNoteIssuance(notes, DemoMoney().invoiceQueries)),
        ...linked(() => links ?? [linkTo('c-1', 'Agence Numa')]),
      ],
    );
    session.follow(ProviderScope.containerOf(tester.element(_key('open-credit-note'))));
    await _frames(tester);
    return notes;
  }

  /// Opens the credit note, credits everything and goes on to the check.
  Future<void> check(WidgetTester tester) async {
    await _press(tester, 'open-credit-note');
    await _press(tester, 'invoice-credit-all');
    await _press(tester, 'invoice-credit-reason');
    await tester.tap(_key('invoice-credit-reason-service_not_as_agreed').last);
    await _frames(tester);
    await _press(tester, 'invoice-credit-check');
  }

  testWidgets('a credit note goes to the business that has its invoice, and nothing is asked', (tester) async {
    server.delivered['inv-1'] = deliveredTo('Bureau Sud');
    final notes = await openInvoice(tester, links: [linkTo('c-1', 'Bureau Nord'), linkTo('c-1', 'Bureau Sud')]);
    notes.lost = false;
    await check(tester);
    expect(find.text('Goes straight to Bureau Sud'), findsOneWidget);
    expect(find.text('Which business does it go to?'), findsNothing);
    await _press(tester, 'invoice-credit-submit');
    expect(server.sentTo.single, (to: 'w-Bureau Sud', ofSeveral: true));
  });

  testWidgets('a credit note whose link has ended says so, and goes to no other business', (tester) async {
    server.delivered['inv-1'] = deliveredTo('Bureau Sud');
    final notes = await openInvoice(tester, links: [linkTo('c-1', 'Bureau Nord')]);
    notes.lost = false;
    await check(tester);
    expect(find.text('Does not go to Bureau Sud: the link has ended. Send it another way, for example as a PDF.'), findsOneWidget);
    expect(find.textContaining('Bureau Nord'), findsNothing);
    await _press(tester, 'invoice-credit-submit');
    expect(find.text('Credit note AV-1 issued.'), findsOneWidget);
    expect(server.asked, isEmpty);
  });

  testWidgets('a credit note unticked before a lost answer is still unticked, and is not delivered', (tester) async {
    final notes = await openInvoice(tester);
    await check(tester);
    await tester.tap(find.text('Goes straight to Agence Numa'));
    await tester.pump();
    await _press(tester, 'invoice-credit-submit');
    await _press(tester, 'invoice-action-unknown-close');
    await _press(tester, 'form-sheet-cancel');
    await _press(tester, 'unsaved-changes-discard');
    expect(_key('invoice-credit-submit'), findsNothing, reason: 'the sheet is closed');
    await _press(tester, 'open-credit-note');
    expect(_key('invoice-credit-submit'), findsOneWidget, reason: 'the check is opened again');
    expect(_line(tester, 'c-1').value, isFalse, reason: 'the tick was taken away before');
    notes.lost = false;
    await _press(tester, 'invoice-credit-submit');
    expect(find.text('Credit note AV-1 issued.'), findsOneWidget);
    expect(server.asked, isEmpty);
  });
}
