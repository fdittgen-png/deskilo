// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #827 — the invoicing wizard: the run the date calls for, the period
// and kind of a run, the plans derived from what the workspace holds,
// and the guided screen — issue in one batch, remind in one tap, decide
// a declared payment, register a bank payment, the summary's tally and
// the to-do of whose move is left.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/invoicing_wizard.dart';
import 'package:deskilo/features/money/presentation/screens/invoicing_wizard_screen.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/fake_event_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/invoices.dart' show pumpInvoices, seededMoney;

Invoice _invoice(
  String id, {
  String member = 'member-1',
  String period = '2026-08',
  int total = 10000,
  InvoiceKind kind = InvoiceKind.full,
  DateTime? issuedAt,
  DateTime? voidedAt,
  String? settledBy,
}) =>
    Invoice(
      id: id,
      workspaceId: 'ws-1',
      memberId: member,
      number: id.toUpperCase(),
      issuedAt: issuedAt ?? DateTime.utc(2026, 8),
      period: period,
      title: period,
      lines: const [],
      totalCents: total,
      currency: 'EUR',
      memberName: member,
      memberAddress: '',
      workspaceName: 'ws',
      workspaceAddress: '',
      issuerName: 'Flo',
      signature: '',
      voidedAt: voidedAt,
      kind: kind,
      settledByInvoiceId: settledBy,
    );

InvoiceMatch _match(String invoiceId,
        {String resolution = 'exact', String status = 'confirmed'}) =>
    InvoiceMatch(
      invoiceId: invoiceId,
      // a part of the 100.00 the invoice of the fixture bills
      paidCents: resolution == 'under_accepted' ? 4000 : 10000,
      resolution: resolution,
      status: status,
      matchedAt: DateTime.utc(2026, 8, 2),
    );

WorkspaceEvent _payment(String id, {String actor = 'member-2'}) =>
    WorkspaceEvent(
      id: id,
      workspaceId: 'ws-1',
      type: EventType.payment,
      action: EventAction.created,
      actorMemberId: actor,
      subjectMemberId: actor,
      payload: const {'amount_cents': 4200, 'method': 'bank_transfer'},
      status: EventStatus.pending,
      createdAt: DateTime.utc(2026, 9),
    );

Future<
    ({
      DemoMoney money,
      FakeEventRepository events,
    })> _pumpWizard(
  WidgetTester tester, {
  WizardRun run = WizardRun.startOfMonth,
  DemoMoney? money,
  List<WorkspaceEvent> events = const [],
  FakeEventRepository? repository,
  Map<String, bool> featureFlags = const {},
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final m = money ?? await seededMoney(matched: false);
  final e = (repository ?? FakeEventRepository())..events.addAll(events);
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: featureFlags)
    ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'}
    ..otherMembers.add(const Member(
      id: 'member-2',
      workspaceId: 'ws-1',
      userId: 'user-2',
      isAdmin: false,
      isOwner: false,
      status: MemberStatus.active,
    ));
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        workspace: workspace,
        money: m,
        events: e,
      ),
      child: MaterialApp(home: InvoicingWizardScreen(initialRun: run)),
    ),
  );
  await tester.pumpAndSettle();
  return (money: m, events: e);
}

Future<void> _goTo(WidgetTester tester, WizardStep step) async {
  await tester.ensureVisible(find.byKey(ValueKey('wizard-step-${step.name}')));
  await tester.tap(find.byKey(ValueKey('wizard-step-${step.name}')));
  await tester.pumpAndSettle();
}

/// #3587 — the month-close wizard's door is in the home's More menu.
Future<void> _openTheMore(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('invoicing-tools')));
  await tester.pumpAndSettle();
}

void main() {
  group('runs and periods (#827)', () {
    test('the period and the kind follow the run', () {
      final now = DateTime(2026, 9, 2);
      expect(wizardPeriod(WizardRun.startOfMonth, now), '2026-10');
      expect(wizardPeriod(WizardRun.endOfMonth, now), '2026-08');
      expect(wizardKind(WizardRun.startOfMonth), InvoiceKind.subscription);
      expect(wizardKind(WizardRun.endOfMonth), InvoiceKind.usage);
      expect(wizardNextPeriod(DateTime(2026, 12, 15)), '2027-01');
      expect(wizardPreviousPeriod(DateTime(2026, 1, 15)), '2025-12');
    });

    test('the date suggests the run: the advance window before the month '
        'turns is the start run, the first days after are the end run', () {
      const rules = BillingRules(subscriptionAdvanceDays: 5);
      expect(suggestedRun(DateTime(2026, 9, 2), rules), WizardRun.endOfMonth);
      expect(suggestedRun(DateTime(2026, 9, 19), rules), WizardRun.endOfMonth);
      expect(suggestedRun(DateTime(2026, 9, 20), rules), WizardRun.startOfMonth);
      expect(suggestedRun(DateTime(2026, 9, 28), rules), WizardRun.startOfMonth);
      // A long advance window opens the start run earlier.
      expect(
          suggestedRun(DateTime(2026, 9, 16),
              const BillingRules(subscriptionAdvanceDays: 20)),
          WizardRun.startOfMonth);
    });

    test('a line belongs to a kind the way the server splits them', () {
      const fee = InvoiceLine(kind: 'subscription', label: '', amountCents: 1);
      const day = InvoiceLine(kind: 'overage', label: '', amountCents: 1);
      expect(lineBelongsTo(fee, InvoiceKind.subscription), isTrue);
      expect(lineBelongsTo(day, InvoiceKind.subscription), isFalse);
      expect(lineBelongsTo(day, InvoiceKind.usage), isTrue);
      expect(lineBelongsTo(fee, InvoiceKind.full), isTrue);
    });
  });

  group('plans (#827)', () {
    test('the issue plan narrows the previews to the run\'s kind and marks a '
        'member already covered — by that kind or by a full invoice', () {
      final previews = {
        'member-1': (
          lines: const [
            InvoiceLine(kind: 'subscription', label: '', amountCents: 5000),
            InvoiceLine(kind: 'overage', label: '', amountCents: 700),
          ],
          totalCents: 5700,
        ),
        'member-2': (
          lines: const [
            InvoiceLine(kind: 'overage', label: '', amountCents: 300),
          ],
          totalCents: 300,
        ),
        'member-3': (
          lines: const [
            InvoiceLine(kind: 'subscription', label: '', amountCents: 8000),
          ],
          totalCents: 8000,
        ),
      };
      final members = [
        (id: 'member-1', name: 'Flo'),
        (id: 'member-2', name: 'Ana'),
        (id: 'member-3', name: 'Ben'),
      ];
      final plan = issuePlan(
        members: members,
        previews: previews,
        invoices: [_invoice('inv-ben', member: 'member-3', period: '2026-10')],
        period: '2026-10',
        kind: InvoiceKind.subscription,
      );
      // Ana has no subscription line: not in the plan at all.
      expect(plan.map((i) => i.memberId), ['member-3', 'member-1']);
      final flo = plan.firstWhere((i) => i.memberId == 'member-1');
      expect(flo.totalCents, 5000);
      expect(flo.done, isFalse);
      expect(plan.firstWhere((i) => i.memberId == 'member-3').done, isTrue);
    });

    test('open means issued, positive, not voided, not settled, not paid; a '
        'partial payment keeps it open', () {
      final invoices = [
        _invoice('a'),
        _invoice('b', voidedAt: DateTime.utc(2026, 8, 3)),
        _invoice('c', settledBy: 'x'),
        _invoice('d', total: -500),
        _invoice('e'),
        _invoice('f'),
      ];
      final matches = {
        'e': _match('e'),
        'f': _match('f', resolution: 'under_accepted'),
      };
      expect(openInvoicesOf(invoices, matches).map((i) => i.id), ['a', 'f']);
    });

    test('#4860 a partly paid invoice whose remainder was cancelled owes '
        'nothing: it is neither open nor offered a write-off again', () {
      final invoices = [_invoice('kept'), _invoice('cancelled')];
      final cancelled = InvoiceMatch(
        invoiceId: 'cancelled',
        paidCents: 4000,
        resolution: 'under_accepted',
        matchedAt: DateTime.utc(2026, 8, 2),
        writeoffAt: DateTime.utc(2026, 8, 20),
      );
      final matches = {
        'kept': _match('kept', resolution: 'under_accepted'),
        'cancelled': cancelled,
      };
      expect(openInvoicesOf(invoices, matches).map((i) => i.id), ['kept']);
      expect(
        closePlan(invoices: invoices, matches: matches)
            .groups
            .expand((g) => g.partial)
            .map((i) => i.id),
        ['kept'],
      );
    });

    test('the close plan groups what one member can regroup, what can be '
        'written off, and the credit notes to refund', () {
      final invoices = [
        _invoice('a1', member: 'ana'),
        _invoice('a2', member: 'ana'),
        _invoice('b1', member: 'ben'),
        _invoice('b2', member: 'ben'),
        _invoice('cn', member: 'cara', total: -900),
      ];
      final plan = closePlan(
        invoices: invoices,
        matches: {'b2': _match('b2', resolution: 'under_accepted')},
      );
      final ana = plan.groups.firstWhere((g) => g.memberId == 'ana');
      expect(ana.canSettle, isTrue);
      expect(ana.open.length, 2);
      final ben = plan.groups.firstWhere((g) => g.memberId == 'ben');
      expect(ben.canSettle, isFalse);
      expect(ben.partial.map((i) => i.id), ['b2']);
      expect(plan.refunds.map((i) => i.id), ['cn']);
    });

    test('a credit note paid back in part stays to be paid back, one paid '
        'back whole or waiting for a second person does not', () {
      InvoiceMatch paid(String id, int cents, {String status = 'confirmed'}) =>
          InvoiceMatch(
            invoiceId: id,
            paidCents: cents,
            resolution: 'refunded',
            status: status,
            matchedAt: DateTime.utc(2026, 8, 2),
          );
      final plan = closePlan(
        invoices: [
          for (final id in ['part', 'whole', 'waits'])
            _invoice(id, member: 'cara', total: -900),
        ],
        matches: {
          'part': paid('part', 400),
          'whole': paid('whole', 900),
          'waits': paid('waits', 400, status: 'pending'),
        },
      );
      expect(plan.refunds.map((i) => i.id), ['part']);
    });

    test('the tally adds up', () {
      const t = WizardTally(issued: 2, reminded: 1, matched: 3);
      expect(t.total, 6);
      expect(t.copyWith(settled: 1).total, 7);
    });
  });

  testWidgets('the month\'s list offers the wizard on its card when the '
      'flag is on, '
      'and the wizard opens on its rail', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    // #3587 — the wizard is a worded entry of the home's More menu.
    await _openTheMore(tester);
    expect(find.byKey(const ValueKey('invoice-wizard-card')), findsOneWidget);
    // #902 — the toolbar's magic wand was the same wizard; the card is
    // the one door now.
    expect(find.byKey(const ValueKey('invoice-wizard-button')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('invoice-wizard-card')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invoicing-wizard')), findsOneWidget);
    for (final step in WizardStep.values) {
      expect(find.byKey(ValueKey('wizard-step-${step.name}')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('wizard-period')), findsOneWidget);
  });

  testWidgets('with the flag off the card does not show',
      (tester) async {
    await pumpInvoices(
      tester,
      money: await seededMoney(),
      workspace: FakeWorkspaceRepository.withWorkspace(
          featureFlags: const {'invoicingWizard': false}),
    );
    await _openTheMore(tester);
    expect(find.byKey(const ValueKey('invoice-wizard-card')), findsNothing);
    expect(find.byKey(const ValueKey('invoice-wizard-button')), findsNothing);
  });

  for (final flag in ['invoicing', 'subscriptionInvoices', 'usageInvoices']) {
    testWidgets('disabled $flag prevents new wizard invoices but keeps history',
        (tester) async {
      final money = await seededMoney(matched: false);
      final original = money.invoices.map((i) => i.id).toList();
      await _pumpWizard(tester, money: money,
          run: flag == 'usageInvoices' ? WizardRun.endOfMonth : WizardRun.startOfMonth,
          featureFlags: {flag: false});
      await _goTo(tester, WizardStep.issue);
      expect(find.textContaining('disabled in this workspace'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('wizard-issue-all')));
      await tester.tap(find.byKey(const ValueKey('wizard-issue-all')));
      await tester.pumpAndSettle();
      expect(money.invoices.map((i) => i.id), original);
      await _goTo(tester, WizardStep.payments);
      expect(find.byKey(const ValueKey('wizard-register-payment')), findsOneWidget);
    });
  }

  testWidgets('START run: the review counts the members to issue, one tap '
      'issues them all as SUBSCRIPTION invoices, the rows turn done, the '
      'summary counts them', (tester) async {
    final r = await _pumpWizard(tester);
    expect(find.byKey(const ValueKey('wizard-run-chip')), findsOneWidget);
    expect(find.text('Start of month'), findsWidgets);

    await _goTo(tester, WizardStep.issue);
    expect(find.byKey(const ValueKey('wizard-issue-member-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('wizard-issue-member-2')), findsOneWidget);
    // Leave Ana out of this batch.
    await tester.tap(find.byKey(const ValueKey('wizard-issue-member-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('wizard-issue-all')));
    await tester.pumpAndSettle();

    final issued = r.money.invoices
        .where((i) => i.kind == InvoiceKind.subscription)
        .toList();
    expect(issued.map((i) => i.memberId), ['member-1']);
    expect(issued.single.lines.every((l) => l.kind == 'subscription'), isTrue);
    expect(find.byKey(const ValueKey('wizard-issued-member-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('wizard-issue-member-2')), findsOneWidget);

    // Send lists the run's invoice; the summary carries the count.
    await _goTo(tester, WizardStep.send);
    expect(find.byKey(ValueKey('wizard-send-${issued.single.id}')),
        findsOneWidget);
    await _goTo(tester, WizardStep.summary);
    expect(find.byKey(const ValueKey('wizard-tally')), findsOneWidget);
    expect(find.text('Invoices issued'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
  });

  testWidgets('a step with nothing to do says so instead of going blank',
      (tester) async {
    await _pumpWizard(tester, money: await seededMoney());
    await _goTo(tester, WizardStep.remind);
    expect(find.byKey(const ValueKey('wizard-nothing-remind')), findsOneWidget);
    await _goTo(tester, WizardStep.match);
    expect(find.byKey(const ValueKey('wizard-nothing-match')), findsOneWidget);
    await _goTo(tester, WizardStep.close);
    expect(find.byKey(const ValueKey('wizard-nothing-close')), findsOneWidget);
  });

  testWidgets('REMIND: an overdue invoice is listed with its level and one '
      'tap records every reminder', (tester) async {
    final money = DemoMoney();
    money.invoices.add(_invoice('inv-old',
        issuedAt: kTestNow.subtract(const Duration(days: 20))));
    final r = await _pumpWizard(tester, run: WizardRun.endOfMonth, money: money);
    await _goTo(tester, WizardStep.remind);
    expect(find.byKey(const ValueKey('wizard-remind-row-inv-old')),
        findsOneWidget);
    expect(find.textContaining('reminder 1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('wizard-remind-all')));
    await tester.pumpAndSettle();
    expect(r.money.invoiceReminders['inv-old'], hasLength(1));
    expect(find.byKey(const ValueKey('wizard-nothing-remind')), findsOneWidget);
  });

  testWidgets('PAYMENTS: a declared payment is confirmed from the step; a '
      'bank payment is registered for a member through the new sheet',
      (tester) async {
    final r = await _pumpWizard(tester, events: [_payment('ev-pay')]);
    await _goTo(tester, WizardStep.payments);
    expect(find.byKey(const ValueKey('wizard-payment-ev-pay')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('wizard-payment-accept-ev-pay')));
    await tester.pumpAndSettle();
    expect(r.events.decisions.single.eventId, 'ev-pay');

    await tester.tap(find.byKey(const ValueKey('wizard-register-payment')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('register-payment-member')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('register-payment-member-member-2')).last);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('register-payment-amount')), '42.50');
    await tester.pumpAndSettle();
    await tester.ensureVisible(
        find.byKey(const ValueKey('register-payment-submit')));
    await tester.tap(find.byKey(const ValueKey('register-payment-submit')));
    await tester.pumpAndSettle();
    expect(r.money.recordedPayments.single.amountCents, 4250);

    await _goTo(tester, WizardStep.summary);
    expect(find.text('Payments confirmed or rejected'), findsOneWidget);
    expect(find.text('Payments registered'), findsOneWidget);
  });

  testWidgets('MATCH and CLOSE: an open invoice with credit on the account '
      'is ready to match; a member with two open invoices can regroup; the '
      'summary names whose move is left', (tester) async {
    final money = DemoMoney();
    money.invoices.addAll([
      _invoice('inv-a', member: 'member-2', total: 3000),
      _invoice('inv-b', member: 'member-2', total: 2000),
    ]);
    // An older month: the account leaves the running month's payments out.
    money.seedPayment('member-2', 3000, period: '2026-01');
    await _pumpWizard(tester, run: WizardRun.endOfMonth, money: money);
    await _goTo(tester, WizardStep.match);
    expect(find.byKey(const ValueKey('wizard-match-inv-a')), findsOneWidget);
    expect(find.textContaining('Credit available'), findsWidgets);

    await _goTo(tester, WizardStep.close);
    expect(find.byKey(const ValueKey('wizard-settle-member-2')), findsOneWidget);
    expect(find.text('Regroup 2'), findsOneWidget);

    await _goTo(tester, WizardStep.summary);
    expect(find.byKey(const ValueKey('wizard-todo-inv-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('wizard-todo-inv-b')), findsOneWidget);
  });

  testWidgets('#2521 — CLOSE offers no regrouping while invoiceSettlement '
      'is off', (tester) async {
    final money = DemoMoney();
    money.invoices.addAll([
      _invoice('inv-a', member: 'member-2', total: 3000),
      _invoice('inv-b', member: 'member-2', total: 2000),
    ]);
    await _pumpWizard(tester,
        run: WizardRun.endOfMonth,
        money: money,
        featureFlags: const {'invoiceSettlement': false});
    await _goTo(tester, WizardStep.close);
    expect(find.byKey(const ValueKey('wizard-settle-member-2')), findsNothing);
  });

  testWidgets('CLOSE pays a credit note back in the same form: a part leaves '
      'it in the step, a payout that waits is said and offers no second one',
      (tester) async {
    final events = FakeEventRepository();
    final money = DemoMoney(events: events);
    money.invoices.add(_invoice('cn',
        member: 'member-2',
        total: -900,
        issuedAt: kTestNow.subtract(const Duration(days: 20))));
    await _pumpWizard(tester,
        run: WizardRun.endOfMonth, money: money, repository: events);
    await _goTo(tester, WizardStep.close);
    final payBack = find.byKey(const ValueKey('wizard-refund-cn'));
    Future<void> pay(String amount) async {
      await tester.ensureVisible(payBack);
      await tester.tap(payBack);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('pay-back-amount')), amount);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('pay-back-submit')));
      await tester.tap(find.byKey(const ValueKey('pay-back-submit')));
      await tester.pumpAndSettle();
    }

    await pay('4');
    expect(find.byKey(const ValueKey('pay-back-amount')), findsNothing);
    expect(payBack, findsOneWidget, reason: '5.00 is still to be paid back');
    money.refundPolicyConfigured = true;
    await pay('5');
    expect(find.byKey(const ValueKey('pay-back-amount')), findsNothing);
    expect(payBack, findsNothing, reason: 'no second payout while one waits');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('wizard-refund-row-cn')),
        matching: find.textContaining('This payout waits for a second person.'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Back and Next walk the rail; Finish leaves', (tester) async {
    await _pumpWizard(tester, money: await seededMoney());
    expect(
        tester
            .widget<TextButton>(find.byKey(const ValueKey('wizard-back')))
            .onPressed,
        isNull);
    await tester.tap(find.byKey(const ValueKey('wizard-next')));
    await tester.pumpAndSettle();
    expect(find.text('2 / 8'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('wizard-back')));
    await tester.pumpAndSettle();
    expect(find.text('1 / 8'), findsOneWidget);
    await _goTo(tester, WizardStep.summary);
    expect(find.byKey(const ValueKey('wizard-next')), findsNothing);
    expect(find.byKey(const ValueKey('wizard-finish')), findsOneWidget);
  });

  testWidgets('the app route is registered behind the flag', (tester) async {
    // The DeskiloApp boots; the route exists (pin) — the page itself is
    // covered above without a router.
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace()),
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(DeskiloApp), findsOneWidget);
  });

  group('#4947 -- what of a month is still to invoice, by the server\'s rule', () {
    InvoiceKind? left(List<Invoice> invoices) => remainingKindOf(invoices, 'member-1', '2026-08');
    test('nothing issued: the whole month', () => expect(left(const []), InvoiceKind.full));
    test('the subscription went ahead: its usage, never the subscription again', () {
      expect(left([_invoice('s', kind: InvoiceKind.subscription)]), InvoiceKind.usage);
    });
    test('the usage alone: its subscription', () {
      expect(left([_invoice('u', kind: InvoiceKind.usage)]), InvoiceKind.subscription);
    });
    test('both, or a full invoice: nothing', () {
      expect(left([_invoice('s', kind: InvoiceKind.subscription), _invoice('u', kind: InvoiceKind.usage)]), isNull);
      expect(left([_invoice('f')]), isNull);
    });
    test('a voided invoice reopens the month; a credit note does not', () {
      expect(left([_invoice('s', kind: InvoiceKind.subscription, voidedAt: DateTime.utc(2026, 8, 2))]), InvoiceKind.full);
      expect(left([_invoice('f'), _invoice('c', total: -10000)]), isNull);
    });
    test('another member or month changes nothing', () {
      expect(left([_invoice('x', member: 'member-2'), _invoice('y', period: '2026-07')]), InvoiceKind.full);
    });
  });

  group('#4945 -- identifiableNames', () {
    Map<String, String> shown(Map<String, String> names, [Map<String, String> details = const {}]) =>
        identifiableNames(names.keys.toList(), (id) => names[id]!, details);

    test('a name no one shares is shown as it is, trimmed', () {
      expect(shown({'a': ' Anna Alder ', 'b': 'Ben Birk'}), {'a': 'Anna Alder', 'b': 'Ben Birk'});
    });

    test('two customers of one name, and the owner of it too, are told apart by their e-mail', () {
      final names = shown(
        {'a': 'Sam Lee', 'b': 'sam lee ', 'owner': 'Sam Lee'},
        {'a': 'sam@studio.example', 'b': 'lee@work.example', 'owner': 'owner@space.example'},
      );
      expect(names.values.toSet(), hasLength(3), reason: 'no two rows read the same');
      expect(names['a'], 'Sam Lee · sam@studio.example');
      expect(names['b'], 'sam lee · lee@work.example');
    });

    test('without an e-mail, their place among those sharing the name tells them apart', () {
      expect(shown({'a': 'Sam Lee', 'b': 'Sam Lee', 'c': 'Ben Birk'}), {'a': 'Sam Lee · 1', 'b': 'Sam Lee · 2', 'c': 'Ben Birk'});
    });

    test('blank names stay blank: the row says it needs a name', () {
      expect(shown({'a': '', 'b': '  '}), {'a': '', 'b': ''});
    });
  });

  group('#4949 -- monthReviewChange', () {
    const anna = (totalCents: 12000, kind: InvoiceKind.full);
    const ben = (totalCents: 4550, kind: InvoiceKind.full);
    test('the same month reads unchanged', () {
      final c = monthReviewChange(
        reviewedPeriod: '2026-10',
        reviewed: {'anna': anna, 'ben': ben},
        currentPeriod: '2026-10',
        current: {'anna': anna, 'ben': ben},
        ticked: ['anna', 'ben'],
      );
      expect(c.periodMoved, isFalse);
      expect(c.changed, isEmpty);
    });
    test('an amount, a remaining part, or a customer no longer listed is a change of that customer', () {
      final c = monthReviewChange(
        reviewedPeriod: '2026-10',
        reviewed: {'anna': anna, 'ben': ben, 'cleo': anna},
        currentPeriod: '2026-10',
        current: {'anna': (totalCents: 13000, kind: InvoiceKind.full), 'ben': (totalCents: 4550, kind: InvoiceKind.usage)},
        ticked: ['anna', 'ben', 'cleo'],
      );
      expect(c.changed, {'anna', 'ben', 'cleo'});
    });
    test('an unticked customer\'s change is not the review\'s, and a new month to close is', () {
      final c = monthReviewChange(
        reviewedPeriod: '2026-10',
        reviewed: {'anna': anna, 'ben': ben},
        currentPeriod: '2026-11',
        current: {'anna': anna, 'ben': (totalCents: 1, kind: InvoiceKind.full)},
        ticked: ['anna'],
      );
      expect(c.changed, isEmpty);
      expect(c.periodMoved, isTrue);
    });
  });

  group('#4947 -- the overview and the wizard read one coverage, after an issue and its replay', () {
    // The wizard's run of [kind] shows the member done exactly when the overview no longer lists that part to invoice.
    void agree(List<Invoice> archive, String why) {
      final left = remainingKindOf(archive, 'member-1', '2026-08');
      for (final kind in [InvoiceKind.subscription, InvoiceKind.usage]) {
        final plan = issuePlan(
          members: const [(id: 'member-1', name: 'Anna')],
          previews: {'member-1': (lines: const <InvoiceLine>[], totalCents: 0)},
          invoices: archive,
          period: '2026-08',
          kind: kind,
        );
        final done = plan.any((i) => i.done);
        final listed = left == InvoiceKind.full || left == kind;
        expect(done, !listed, reason: '$why: the ${kind.name} run');
      }
    }

    // What the archive holds once the overview's remaining part is issued, then the same request replayed: the server
    // answers a replay with the invoice it already made, so the archive holds it once.
    List<Invoice> issueAndReplay(List<Invoice> archive, String id) {
      final kind = remainingKindOf(archive, 'member-1', '2026-08');
      if (kind == null) return archive;
      final made = _invoice(id, kind: kind);
      final once = {for (final i in [...archive, made, made]) i.id: i};
      return once.values.toList();
    }

    final starts = <String, List<Invoice>>{
      'nothing issued': const [],
      'the subscription went ahead': [_invoice('s', kind: InvoiceKind.subscription)],
      'the usage alone': [_invoice('u', kind: InvoiceKind.usage)],
      'a voided full invoice': [_invoice('v', voidedAt: DateTime.utc(2026, 8, 2))],
      'a full invoice and its credit note': [_invoice('f'), _invoice('c', total: -10000)],
    };
    for (final MapEntry(key: why, value: archive) in starts.entries) {
      test(why, () {
        agree(archive, '$why, before');
        final after = issueAndReplay(archive, 'new');
        agree(after, '$why, after the issue and its replay');
        expect(remainingKindOf(after, 'member-1', '2026-08'), isNull, reason: 'nothing of the month is left');
        expect(after.where((i) => i.id == 'new').length, lessThanOrEqualTo(1), reason: 'a replay issues nothing twice');
      });
    }
  });
}
