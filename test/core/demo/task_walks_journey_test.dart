// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4051 -- the task walks (docs/testing/task-walks.md), each one driven through the real routed app from its own Demo
// link, to the state its participant must read back. A walk whose link, state or read-back drifts fails here before a
// person is asked to walk it. What no test shows -- whether someone who has never seen the app finds the way -- stays
// with the walks themselves.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/seed/demo_newcomers_seed.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_balance_provider.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

/// Opens the walk's link at a desk window: the Demo, its space, its persona and its screen.
Future<(DemoJourney, ProviderContainer)> _open(
  WidgetTester tester, {
  required DemoPersona persona,
  required String to,
}) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start(persona: persona);
  addTearDown(journey.dispose);
  journey.root
      .read(pendingDemoLinkProvider.notifier)
      .hold(DemoLink.parse({'space': 'pezenas', 'persona': persona.name, 'to': to}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await _settle(tester);
  return (journey, ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))));
}

/// A page and its transition, in bounded frames.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

String _path(ProviderContainer c) => c.read(routerProvider).routeInformationProvider.value.uri.path;

void main() {
  // the table measures its values: in the app's font, as at a desk
  setUpAll(loadRealFonts);

  testWidgets('walk 1: Chiara owes three invoices, two of them late; U-2026-04-01 is its total less her payment, late since 8 May', (
    tester,
  ) async {
    final (_, container) = await _open(tester, persona: DemoPersona.owner, to: '/invoices');
    expect(_path(container), '/invoices');

    // The invoicing home lists who owes: Chiara, with what she owes in all.
    final chiara = find.byKey(const ValueKey('records-row-member-3-EUR'));
    expect(find.descendant(of: chiara, matching: find.text('€381.28')), findsOneWidget);
    await tester.tap(chiara);
    await _settle(tester);
    expect(_path(container), '/invoices/customer/member-3');

    // Her record: the two late invoices, each with what is open of it and how late it is; the goods of today are not due yet.
    final record = find.byKey(const ValueKey('list-detail-record-customer:member-3'));
    for (final text in ['U-2026-04-01', '€113.28', '5 days late', 'U-2026-04-04', '€40.00', '6 days late']) {
      expect(
        find.descendant(of: record, matching: find.text(text)),
        findsOneWidget,
        reason: text,
      );
    }

    // The invoice: what is open, of which total, due when.
    await tester.tap(find.descendant(of: record, matching: find.text('U-2026-04-01')));
    await _settle(tester);
    final summary = find.byKey(const ValueKey('invoice-page-summary'));
    expect(summary, findsOneWidget);
    expect(find.descendant(of: summary, matching: find.text('€113.28')), findsOneWidget);
    expect(find.descendant(of: summary, matching: find.text('open of €226.55 · due 8 May')), findsOneWidget);
    expect(
      find.descendant(of: summary, matching: find.text('€113.27 already settled, €113.28 still owed')),
      findsOneWidget,
      reason: 'her payment, said on the invoice (#4737)',
    );
  });

  testWidgets('walk 2: Studio Nord is billed for April once its missing address is added from the Fix', (tester) async {
    final (journey, container) = await _open(tester, persona: DemoPersona.owner, to: '/invoices');
    final before = {for (final i in journey.fixture.money.invoices) i.id};
    await tester.tap(find.byKey(const ValueKey('invoicing-todo-invoiceTheMonth')));
    await _settle(tester);
    final fix = find.byKey(const ValueKey('invoice-month-fix-$demoStudioNord'));
    expect(fix, findsOneWidget, reason: 'Studio Nord has no postal address yet');
    await tester.tap(fix);
    await _settle(tester);
    expect(_path(container), '/member/$demoStudioNord', reason: 'the Fix opens the customer it names');
    await tester.tap(find.byKey(const ValueKey('member-section-manage')));
    await _settle(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('member-page-managed-edit')));
    await tester.tap(find.byKey(const ValueKey('member-page-managed-edit')));
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('personal-info-street')), '14 quai du Nord');
    await tester.enterText(find.byKey(const ValueKey('personal-info-postal-code')), '34120');
    await tester.enterText(find.byKey(const ValueKey('personal-info-city')), 'Pézenas');
    await tester.ensureVisible(find.byKey(const ValueKey('personal-info-save')));
    await tester.tap(find.byKey(const ValueKey('personal-info-save')));
    await _settle(tester);
    expect(_path(container), '/member/$demoStudioNord');
    await tester.pageBack();
    await _settle(tester);
    expect(_path(container), '/invoices', reason: 'back to the month it came from');
    expect(fix, findsNothing, reason: 'the address was the only gap');
    await tester.tap(find.byKey(const ValueKey('invoice-month-issue')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('invoice-month-result')), findsOneWidget);
    final result = find.byKey(const ValueKey('invoice-month-result'));
    expect(
      find.descendant(of: result, matching: find.text('Each customer sees it in their account now.')),
      findsOneWidget,
    );
    final nord = journey.fixture.money.invoices.singleWhere(
      (i) => !before.contains(i.id) && i.memberId == demoStudioNord,
    );
    expect(nord.memberAddress, contains('14 quai du Nord'));
    expect(nord.totalCents, 2 * demoMeetingRoomHalfDayCents, reason: 'two half days of the meeting room, at its price');
    expect(nord.dueOn, DateTime(2026, 5, 23), reason: 'issued on 13 May, Net 10: due as the server freezes it');

    // Its number: on the result (#4737), on Studio Nord's record, and on the invoice it opens.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('invoice-month-result')),
        matching: find.textContaining(nord.number),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('result-done')));
    await _settle(tester);
    final nordRow = find.byKey(const ValueKey('records-row-$demoStudioNord-EUR'));
    await tester.scrollUntilVisible(
      nordRow,
      100,
      scrollable: find
          .descendant(of: find.byKey(const ValueKey('records-rows')), matching: find.byType(Scrollable))
          .first,
    );
    expect(
      find.descendant(of: nordRow, matching: find.text('€80.00')),
      findsOneWidget,
      reason: 'owed, not yet due',
    );
    await tester.tap(nordRow);
    await _settle(tester);
    final record = find.byKey(const ValueKey('list-detail-record-customer:$demoStudioNord'));
    await tester.tap(find.descendant(of: record, matching: find.text(nord.number)));
    await _settle(tester);
    expect(
      find.descendant(of: find.byKey(const ValueKey('invoice-page-summary')), matching: find.text('€80.00')),
      findsOneWidget,
    );
    expect(find.text('open of €80.00 · due 23 May'), findsOneWidget);
    final page = find.byKey(ValueKey('invoice-page-${nord.id}'));
    expect(
      find.descendant(of: page, matching: find.textContaining(nord.number)),
      findsWidgets,
      reason: 'its number',
    );
    // Studio Nord has no account: the page does not claim that it sees the invoice.
    expect(find.text('Issued, not sent by e-mail yet'), findsOneWidget);
  });

  testWidgets("walk 3: Bruno's held room request is decided, and he is told", (tester) async {
    final (journey, container) = await _open(tester, persona: DemoPersona.admin, to: '/calendar');
    expect(_path(container), '/calendar');
    const request = 'demo-room-request-event';
    await tester.tap(find.byKey(const ValueKey('calendar-tab-alerts')));
    await _settle(tester);
    final accept = find.byKey(const ValueKey('pending-decisions-section-event-accept-$request'));
    expect(accept, findsOneWidget, reason: "Bruno's request waits for a decision");
    await Scrollable.ensureVisible(tester.element(accept), alignment: 0.5);
    await _settle(tester);
    await tester.tap(accept);
    await _settle(tester);

    final events = journey.fixture.events;
    final decided = events.events.singleWhere((e) => e.id == request);
    expect(decided.status, EventStatus.confirmed, reason: 'the decision is taken');
    expect(decided.subjectMemberId, 'member-2', reason: "Bruno's own request: he reads its answer in his events");
    expect(accept, findsNothing, reason: 'it leaves the decisions waiting');
  });

  testWidgets('walk 5: the bank lines are matched after the match is shown; the 42.00 without a reference waits', (
    tester,
  ) async {
    final (journey, container) = await _open(tester, persona: DemoPersona.owner, to: '/money/accounting');
    expect(_path(container), '/money/accounting');
    final bank = container.read(bankStatementRepositoryProvider) as FakeBankStatementRepository;
    final money = journey.fixture.money;
    final statement = (await bank.fetchStatements('ws-1')).singleWhere((s) => s.statementRef == 'DEMO-NTFCTN-1');
    expect(
      (await bank.fetchLines(statement.id)).where((l) => l.status == BankLineStatus.matched),
      isEmpty,
      reason: 'none matched as the walk starts',
    );

    // The page leads with the bank lines to match; the statement; the matches its references find.
    await tester.tap(find.byKey(const ValueKey('accounting-status-bank')));
    await _settle(tester);
    await tester.tap(find.byKey(ValueKey('bank-statement-${statement.id}')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('bank-confirm-references')));
    await _settle(tester);
    // Shown before they are confirmed (#4053): nothing is matched yet.
    expect(find.byKey(const ValueKey('bank-batch-confirm')), findsOneWidget);
    expect((await bank.fetchLines(statement.id)).where((l) => l.status == BankLineStatus.matched), isEmpty);
    await tester.tap(find.byKey(const ValueKey('bank-batch-confirm')));
    await _settle(tester);

    final lines = await bank.fetchLines(statement.id);
    final matched = [
      for (final l in lines)
        if (l.status == BankLineStatus.matched) l,
    ];
    expect(matched, hasLength(3), reason: 'the three payments that name their invoice');
    for (final l in matched) {
      expect(money.invoiceMatchesStore[l.invoiceId], isNotNull, reason: 'its invoice now reads paid');
    }
    final lumen = lines.singleWhere((l) => l.amountCents == 4200);
    expect(lumen.counterpartyName, contains('Studio Lumen'));
    expect(lumen.status, isNot(BankLineStatus.matched), reason: 'no reference: it waits for a person');
  });

  testWidgets(
    'walk 4: a supplier bill with a mistyped amount is refused under its field, corrected, saved and approved',
    (tester) async {
      final (_, container) = await _open(tester, persona: DemoPersona.owner, to: '/money/purchases');
      expect(_path(container), '/money/purchases');
      Future<int> owed() async =>
          (await container.read(supplierBalancesProvider('ws-1').future))
              .singleWhere((b) => b.supplierId == 'demo-supplier-cleaning' && b.currency == 'EUR')
              .remainingCents;
      final before = await owed();
      final purchases = container.read(purchaseRepositoryProvider) as FakePurchaseRepository;
      final known = {for (final d in purchases.documents) d.summary.id};

      await tester.tap(find.byKey(const ValueKey('add-purchase')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('add-purchase-unpaid')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('purchase-supplier')));
      await _settle(tester);
      await tester.tap(find.text('Net & Clair SARL').last);
      await _settle(tester);
      await tester.enterText(find.byKey(const ValueKey('purchase-reference')), 'NC-2026-118');
      await tester.enterText(find.byKey(const ValueKey('purchase-gross')), '12O.50');
      await tester.ensureVisible(find.byKey(const ValueKey('purchase-save')));
      await tester.tap(find.byKey(const ValueKey('purchase-save')));
      await _settle(tester);
      expect(find.byKey(const ValueKey('purchase-invalid')), findsOneWidget, reason: 'nothing is saved');
      expect(find.text('Not an amount. Use digits and one decimal separator.'), findsOneWidget);
      expect(await owed(), before);

      await tester.enterText(find.byKey(const ValueKey('purchase-gross')), '120.50');
      await tester.ensureVisible(find.byKey(const ValueKey('purchase-save')));
      await tester.tap(find.byKey(const ValueKey('purchase-save')));
      await _settle(tester);
      expect(find.byKey(const ValueKey('purchase-save')), findsNothing, reason: 'saved');
      final bill = purchases.documents.singleWhere((d) => !known.contains(d.summary.id));
      expect(
        (bill.summary.supplierId, bill.summary.reference, bill.summary.grossCents),
        ('demo-supplier-cleaning', 'NC-2026-118', 12050),
      );
      expect(bill.summary.state, PurchaseState.draft, reason: 'saved, not yet owed');

      // The bill is found by its number in the purchases table, sent for approval and approved; only then is it owed.
      await tester.enterText(find.byKey(const ValueKey('records-filter')), 'NC-2026-118');
      await _settle(tester);
      final row = find.byKey(ValueKey('records-row-${bill.summary.id}'));
      await tester.ensureVisible(row);
      await tester.tap(row);
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('purchase-submit')));
      await _settle(tester);
      // their own bill waits for another person, until the business lets one person decide up to an amount
      expect(find.byKey(const ValueKey('purchase-approve')), findsNothing);
      expect(find.byKey(const ValueKey('purchase-waiting-for')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('purchase-allow-limit')));
      await _settle(tester);
      await tester.enterText(find.byKey(const ValueKey('setting-value')), '200');
      // the notice that the bill was sent lies over the lower edge of the window until it closes by itself
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('setting-save')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('purchase-approve')));
      await _settle(tester);
      container.invalidate(supplierBalancesProvider('ws-1'));
      expect(await owed(), before + 12050, reason: 'what is now owed to Net & Clair');
    },
  );

  testWidgets('walk 6: how long customers have to pay is read from the default payment-term profile, unchanged', (
    tester,
  ) async {
    final (_, container) = await _open(tester, persona: DemoPersona.owner, to: '/settings');
    expect(_path(container), '/settings');
    final en = AppLocalizationsEn();

    // The business's master data, from the business tab of Settings (#4737); a member's own payment terms are not
    // what is asked.
    await tester.tap(find.byKey(const ValueKey('settings-workspace-tab')));
    await _settle(tester);
    final masterData = find.byKey(const ValueKey('settings-master-data'));
    await tester.ensureVisible(masterData);
    await tester.tap(masterData);
    await _settle(tester);
    expect(_path(container), '/settings/master-data');
    await tester.enterText(find.byKey(const ValueKey('master-data-search')), 'payment');
    await _settle(tester);
    final card = find.byKey(const ValueKey('master-data-card-paymentTermProfiles'));
    await tester.ensureVisible(card);
    await tester.tap(card);
    await _settle(tester);

    // #4795 -- the profile's row of the records table at the desk, its card on a phone
    final net10 = find.byWidgetPredicate(
      (w) =>
          w.key == const ValueKey('records-row-ws-1-terms-net10') || w.key == const ValueKey('records-card-ws-1-terms-net10'),
    );
    expect(find.descendant(of: net10, matching: find.text('Net 10')), findsOneWidget);
    expect(
      find.descendant(of: net10, matching: find.textContaining(en.paymentTermProfileDefaultMark)),
      findsOneWidget,
      reason: 'the default profile says so',
    );
    final profiles = await container.read(paymentTermProfilesProvider('ws-1').future);
    expect(
      [
        for (final p in profiles)
          if (p.isDefault) (p.label, p.dueDays),
      ],
      [('Net 10', 10)],
      reason: 'read, not changed',
    );
  });

  testWidgets("walk 7: Bruno's message is answered, and the owner is back on the alerts, in the same business", (
    tester,
  ) async {
    final (journey, container) = await _open(tester, persona: DemoPersona.owner, to: '/events');
    expect(_path(container), '/calendar', reason: 'the alerts are a view of the calendar');
    final notes = journey.fixture.workspaces.memberNotes;
    expect(
      notes.where((n) => n.conversationId == 'demo-conv-bruno' && n.readAt == null),
      isNotEmpty,
      reason: "Bruno's message waits unread",
    );

    // The alerts lead to the messages; Bruno's conversation; the reply.
    await tester.tap(find.byKey(const ValueKey('inbox-messenger-door')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('inbox-entry-demo-conv-bruno')));
    await _settle(tester);
    expect(find.textContaining('I will bring the coffee'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('member-note-body')), 'Perfect, see you Thursday.');
    await tester.tap(find.byKey(const ValueKey('member-note-send')));
    await _settle(tester);
    final reply = notes.singleWhere((n) => n.body == 'Perfect, see you Thursday.');
    expect((reply.conversationId, reply.toMemberId), ('demo-conv-bruno', 'member-2'), reason: 'sent to Bruno');

    // At a desk window the conversation stands beside the messages, which stay in sight: one way back leads to the
    // alerts they were opened from (#4737).
    expect(find.byKey(const ValueKey('inbox-entry-demo-conv-bruno')), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await _settle(tester);
    expect(container.read(routerProvider).routeInformationProvider.value.uri.toString(), '/calendar?view=alerts');
    expect(container.read(currentWorkspaceProvider).value?.id, 'ws-1', reason: 'the same business');
    await tester.pump(const Duration(seconds: 6)); // the sent note's notice runs out
  });
}
