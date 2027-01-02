// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sale from the Clients page itself (`showSellPassSheet`), before any booking: Camille is found, chooses the ten-class pass with its price
// and what it gives, and holds it, awaiting payment, on a phone, a tablet and the desk. A business that writes no
// invoices to customers is told so, and whoever may change its features is shown the page; an answer that was lost is
// asked for again under the same request, so the pass is sold once. The Demo keeps the same rules.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/settings/setting_defaults.g.dart';
import 'package:deskilo/core/trace/trace_logger.dart' show isTransientNetworkFailure;
import 'package:deskilo/features/sessions/providers/session_product_vat_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/in_memory_desk_tasks.dart';
import '../../helpers/mock_providers.dart';

const _camille = SessionClient(memberId: 'm-camille', name: 'Camille Roux');
const _pass = SessionProduct(
  id: 'p-ten',
  kind: SessionProductKind.sessionPass,
  name: 'Pass 10',
  priceMinor: 12000,
  currency: 'EUR',
  sessions: 10,
  validityDays: 180,
);
const _trial = SessionProduct(
  id: 'p-trial',
  kind: SessionProductKind.trial,
  name: 'Trial class',
  priceMinor: 1500,
  currency: 'EUR',
  sessions: 1,
  validityDays: 30,
);

/// The server's sale: a request answered once is not done twice, and while [losesAnswers] the sale is done and its
/// answer never arrives.
class _Server extends InMemoryDeskTasks {
  bool losesAnswers = false;
  int asked = 0;

  @override
  Future<void> sell(
    String workspaceId, {
    required String requestId,
    required String holderId,
    required String productId,
    String? creditReason,
    DateTime? start,
  }) async {
    asked++;
    if (sent.every((s) => s.requestId != requestId)) {
      await super.sell(
        workspaceId,
        requestId: requestId,
        holderId: holderId,
        productId: productId,
        creditReason: creditReason,
        start: start,
      );
    }
    if (losesAnswers) throw const _Lost();
  }

  /// What [memberId] holds after the sales kept here.
  List<DeskHolding> soldTo(String memberId) => [
    for (final s in sent)
      if (s.args['holder'] == memberId) const DeskHolding(name: 'Pass 10', pending: true, sessionsLeft: 10),
  ];
}

/// An answer that did not arrive.
class _Lost implements Exception {
  const _Lost();

  @override
  String toString() => 'SocketException: connection reset';
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// The text field inside the control with the key [k].
Finder _field(String k) => find.descendant(of: _key(k), matching: find.byType(EditableText));

/// The Clients page of a studio at [size], its server [server], read by someone with [held] (null: the owner).
Future<void> _pump(WidgetTester tester, _Server server, Size size, {Set<WorkspacePermission>? held}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionProducts: InMemorySessionProducts(products: {'ws-1': [_pass, _trial]})),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        if (held != null) myPermissionsProvider.overrideWithValue(held),
        deskTasksPortProvider.overrideWithValue(server),
        deskCustomersPortProvider.overrideWithValue(
          InMemoryDeskCustomers(
            const DeskCustomers(
              scope: DeskCustomerScope.all,
              customers: [DeskCustomer(memberId: 'm-camille', name: 'Camille Roux', holdings: [])],
            ),
            sold: server.soldTo,
          ),
        ),
        sessionClientsPortProvider.overrideWith(
          (ref) => InMemorySessionClients(ref.watch(appointmentPortProvider), returning: const [_camille]),
        ),
        sessionProductVatProvider.overrideWithValue(
          const SessionProductVat(charged: true, rates: [VatRate(id: 'v-20', label: 'Normal', percent: 20, isDefault: true)]),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionCustomers));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key).last);
  await tester.pumpAndSettle();
  await tester.tap(_key(key).last);
  await tester.pumpAndSettle();
}

/// Turns the switch of the line with [key], brought to where a person would scroll it.
Future<void> _switch(WidgetTester tester, String key) async {
  final itself = find.descendant(of: _key(key), matching: find.byType(Switch));
  // a field being written in pulls the form back to itself
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await Scrollable.ensureVisible(tester.element(itself), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(itself);
  await tester.pumpAndSettle();
}

/// Opens the sale from the page's own button and fills it: Camille, then the pass of ten.
Future<void> _fill(WidgetTester tester) async {
  await _tap(tester, 'customers-sell');
  await tester.enterText(find.widgetWithText(TextField, "Client's name"), 'cam');
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
  await _tap(tester, 'client-m-camille');
  await _tap(tester, 'desk-task-sell-choice');
  expect(find.textContaining('€120.00 incl. VAT 20% · 10 sessions, valid 180 days'), findsWidgets);
  await _tap(tester, 'desk-task-choice-p-ten');
}

void main() {
  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets('at ${width.toInt()}: Camille buys a pass of ten from the page before any booking', (tester) async {
      final server = _Server();
      await _pump(tester, server, Size(width, 900));
      expect(find.textContaining('Pass 10'), findsNothing);
      await _fill(tester);
      await _tap(tester, 'desk-task-sell-submit');
      expect(server.sent.single.args, {'holder': 'm-camille', 'product': 'p-ten'});
      expect(_key('desk-task-sell-submit'), findsNothing, reason: 'the sheet closed');
      expect(find.textContaining('Pass 10'), findsWidgets, reason: 'the list says what she holds at once');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the client and the product are asked for before anything is sent', (tester) async {
    final server = _Server();
    await _pump(tester, server, const Size(1440, 900));
    await _tap(tester, 'customers-sell');
    await _tap(tester, 'desk-task-sell-submit');
    expect(find.text('Please choose the client.'), findsOneWidget);
    expect(_key('client-new'), findsNothing, reason: 'a sale makes no client');
    expect(server.asked, 0);
  });

  testWidgets('without invoices to customers the sale says so and opens the page of the features', (tester) async {
    final server = _Server()
      ..refuse = const PostgrestException(message: 'refused', code: DkCode.dki01, details: 'invoice_feature_disabled');
    await _pump(tester, server, const Size(1440, 900));
    await _fill(tester);
    expect(_key('sell-pass-open-features'), findsNothing);
    await _tap(tester, 'desk-task-sell-submit');
    expect(find.text('A sale writes an invoice, and invoices to customers are switched off.'), findsOneWidget);
    await _tap(tester, 'sell-pass-open-features');
    expect(GoRouter.of(tester.element(find.byType(Scaffold).first)).state.uri.path, Routes.features);
  });

  testWidgets('who may not change the features reads the sentence alone', (tester) async {
    final server = _Server()
      ..refuse = const PostgrestException(message: 'refused', code: DkCode.dki01, details: 'invoice_feature_disabled');
    await _pump(
      tester,
      server,
      const Size(390, 844),
      held: {WorkspacePermission.issueInvoices, WorkspacePermission.manageReservations},
    );
    await _fill(tester);
    expect(_key('sell-pass-new-product'), findsNothing, reason: 'they make no product either');
    await _tap(tester, 'desk-task-sell-submit');
    expect(find.text('A sale writes an invoice, and invoices to customers are switched off.'), findsOneWidget);
    expect(_key('sell-pass-open-features'), findsNothing);
  });

  testWidgets('a sale refused for what the invoice lacks names it and opens the page of the legal identity', (tester) async {
    final server = _Server()
      ..refuse = const PostgrestException(message: 'refused', code: DkCode.dki01, details: 'seller_region');
    await _pump(tester, server, const Size(1440, 900));
    await _fill(tester);
    expect(_key('invoice-missing-essentials'), findsNothing);
    await _tap(tester, 'desk-task-sell-submit');
    expect(find.text('The invoice was not issued: required details are missing.'), findsOneWidget);
    expect(find.textContaining("The region of the business's address"), findsOneWidget);
    await _tap(tester, 'inline-banner-action');
    expect(GoRouter.of(tester.element(find.byType(Scaffold).first)).state.uri.path, Routes.legalIdentity);
  });

  testWidgets('a seller who may not change the business reads what is missing, without the way; then the sale goes through',
      (tester) async {
    final server = _Server()
      ..refuse = const PostgrestException(message: 'refused', code: DkCode.dki01, details: 'seller_address');
    await _pump(
      tester,
      server,
      const Size(390, 844),
      held: {WorkspacePermission.issueInvoices, WorkspacePermission.manageReservations},
    );
    await _fill(tester);
    await _tap(tester, 'desk-task-sell-submit');
    expect(find.textContaining("The business's postal address"), findsOneWidget);
    expect(_key('inline-banner-action'), findsNothing);

    server.refuse = null;
    await _tap(tester, 'desk-task-sell-submit');
    expect(_key('invoice-missing-essentials'), findsNothing);
    expect(server.sent, hasLength(1));
  });

  testWidgets('a lost answer sent again sells once', (tester) async {
    expect(isTransientNetworkFailure(const _Lost()), isTrue);
    final server = _Server()..losesAnswers = true;
    await _pump(tester, server, const Size(768, 1024));
    await _fill(tester);
    await _tap(tester, 'desk-task-sell-submit');
    expect(_key('desk-task-sell-submit'), findsOneWidget, reason: 'the sale stays open, filled in');
    server.losesAnswers = false;
    await _tap(tester, 'desk-task-sell-submit');
    expect(server.asked, 2);
    expect(server.sent, hasLength(1), reason: 'the same request, answered once');
    expect(_key('desk-task-sell-submit'), findsNothing);
  });

  testWidgets('a product made from the sale is the one chosen', (tester) async {
    final server = _Server();
    await _pump(tester, server, const Size(1440, 900));
    await _tap(tester, 'customers-sell');
    await _tap(tester, 'sell-pass-new-product');
    await tester.enterText(_field('session-product-name'), 'Pass 5');
    await tester.enterText(_field('session-product-price'), '65');
    await _tap(tester, 'session-product-save');
    expect(_key('session-product-save'), findsNothing);
    expect(find.textContaining('€65.00 incl. VAT 20% · 10 sessions, valid 180 days'), findsWidgets);
    await tester.enterText(find.widgetWithText(TextField, "Client's name"), 'cam');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await _tap(tester, 'client-m-camille');
    await _tap(tester, 'desk-task-sell-submit');
    expect(server.sent.single.args['product'], startsWith('session-product-'));
  });

  for (final width in const [360.0, 1440.0]) {
    testWidgets('at ${width.toInt()}, text twice as large: a pass valid at once, paid later, is sold with its reason', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final server = _Server();
      await _pump(tester, server, Size(width, 900), held: {...WorkspacePermission.values});
      await _fill(tester);
      expect(find.text('Valid at once, paid later'), findsOneWidget);
      expect(_key('sell-pass-credit-reason'), findsNothing, reason: 'off at first');
      expect(find.textContaining('becomes active once the invoice is paid'), findsOneWidget);
      await _switch(tester, 'sell-pass-paid-later');
      expect(find.textContaining('valid at once, and its invoice is paid later'), findsOneWidget, reason: 'said before the sale');
      await _tap(tester, 'desk-task-sell-submit');
      expect(find.text('Please give a reason.'), findsWidgets);
      expect(server.asked, 0);
      await tester.enterText(_field('sell-pass-credit-reason'), 'Pays at the end of the month');
      // off and on again: what was typed is still there
      await _switch(tester, 'sell-pass-paid-later');
      expect(_key('sell-pass-credit-reason'), findsNothing);
      await _switch(tester, 'sell-pass-paid-later');
      expect(find.text('Pays at the end of the month'), findsOneWidget);
      await _tap(tester, 'desk-task-sell-submit');
      expect(server.sent.single.args, {'holder': 'm-camille', 'product': 'p-ten', 'credit': 'Pays at the end of the month'});
    });
  }

  testWidgets('switched off again, the sale waits for its payment and sends no reason', (tester) async {
    final server = _Server();
    await _pump(tester, server, const Size(390, 900), held: {...WorkspacePermission.values});
    await _fill(tester);
    await _switch(tester, 'sell-pass-paid-later');
    await tester.enterText(_field('sell-pass-credit-reason'), 'Pays later');
    await _switch(tester, 'sell-pass-paid-later');
    await _tap(tester, 'desk-task-sell-submit');
    expect(server.sent.single.args, {'holder': 'm-camille', 'product': 'p-ten'});
  });

  testWidgets('who may not manage the billing is not offered a pass paid later', (tester) async {
    await _pump(tester, _Server(), const Size(390, 900), held: {...WorkspacePermission.values}..remove(WorkspacePermission.manageBilling));
    await _fill(tester);
    expect(_key('desk-task-sell-submit'), findsOneWidget);
    expect(_key('sell-pass-paid-later'), findsNothing);
  });

  for (final (details, words) in const [
    ('{"reason": "reason_too_long"}', 'The reason may have at most 200 characters.'),
    ('{"reason": "credit_reason"}', 'Say why: a sale on credit or a grant needs a reason.'),
  ]) {
    testWidgets('a sale paid later that is refused says why and can be sent again: $details', (tester) async {
      final server = _Server()..refuse = PostgrestException(message: 'refused', code: DkCode.dko07, details: details);
      await _pump(tester, server, const Size(390, 900), held: {...WorkspacePermission.values});
      await _fill(tester);
      await _switch(tester, 'sell-pass-paid-later');
      await tester.enterText(_field('sell-pass-credit-reason'), 'Pays later');
      await _tap(tester, 'desk-task-sell-submit');
      expect(find.text(words), findsOneWidget);
      expect(find.text('Pays later'), findsOneWidget, reason: 'the form keeps what was typed');
      server.refuse = null;
      await _tap(tester, 'desk-task-sell-submit');
      expect(server.sent.single.args['credit'], 'Pays later');
    });
  }

  test('the Demo sells as the server does: refused without invoices, held until paid, once per request', () async {
    var features = WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.standaloneInvoicing);
    final container = ProviderContainer(
      overrides: [
        ...demoOverrides(DemoFixture.build()),
        enabledFeaturesSyncProvider.overrideWith((ref) => features),
      ],
    );
    addTearDown(container.dispose);
    const ws = 'ws-1', camille = 'demo-roster-member-camille';
    Future<List<DeskHolding>> held() async => (await container.read(deskCustomersPortProvider).read(ws)).customers
        .firstWhere((c) => c.memberId == camille)
        .holdings!;
    Future<void> sell(DeskTasksPort port) =>
        port.sell(ws, requestId: 'r-1', holderId: camille, productId: 'demo-product-ten');
    final port = container.read(deskTasksPortProvider);
    await expectLater(
      sell(port),
      throwsA(isA<PostgrestException>().having((e) => e.details, 'details', 'invoice_feature_disabled')),
    );
    final before = await held();
    features = WorkspaceFeature.values.toSet();
    container.invalidate(enabledFeaturesSyncProvider);
    final now = container.read(deskTasksPortProvider);
    await sell(now);
    await sell(now);
    final after = await held();
    expect(after, hasLength(before.length + 1));
    expect((after.last.pending, after.last.sessionsLeft), (true, 10));
    final holdings = await container.read(sessionHoldingsPortProvider).holdingsOf(ws, camille);
    expect(holdings.entitlements.last.state, HeldState.pending);
  });

  test('the Demo: a pass paid later counts at once, is due as the business says, and ends with its cancelled invoice', () async {
    final fixture = DemoFixture.build();
    var held = {...WorkspacePermission.values}..remove(WorkspacePermission.manageBilling);
    final container = ProviderContainer(
      overrides: [
        ...demoOverrides(fixture),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        myPermissionsProvider.overrideWith((ref) => held),
      ],
    );
    addTearDown(container.dispose);
    const ws = 'ws-1', camille = 'demo-roster-member-camille';
    Future<void> sell(String request, {String? reason}) => container
        .read(deskTasksPortProvider)
        .sell(ws, requestId: request, holderId: camille, productId: 'demo-product-ten', creditReason: reason);
    Future<HeldEntitlement> pass(String request) async =>
        (await container.read(sessionHoldingsPortProvider).holdingsOf(ws, camille)).entitlements
            .firstWhere((e) => e.id == 'demo-given-$request');
    Matcher refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));
    await expectLater(sell('r-1', reason: 'Pays later'), refused(DkCode.dkn01));
    held = {...WorkspacePermission.values};
    container.invalidate(myPermissionsProvider);
    await expectLater(sell('r-1', reason: '  '), refused(DkCode.dko07));
    await expectLater(sell('r-1', reason: 'x' * 201), refused(DkCode.dko07));

    final before = {for (final i in fixture.money.invoices) i.id};
    await sell('r-1', reason: 'Pays later');
    await sell('r-1', reason: 'Pays later');
    expect((await pass('r-1')).state, HeldState.active, reason: 'valid before it is paid');
    final invoice = fixture.money.invoices.where((i) => !before.contains(i.id)).single;
    final issued = invoice.issuedAt.toLocal();
    expect(invoice.dueOn, DateTime(issued.year, issued.month, issued.day + SettingDefaults.dunningFirstAfterDays));

    await fixture.money.invoiceCommands.voidInvoice(invoice.id);
    expect((await pass('r-1')).state, HeldState.revoked, reason: 'its invoice was cancelled');
  });
}
