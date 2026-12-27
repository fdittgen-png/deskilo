// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-e -- "Invoice the month" as a person meets it: the customers are
// read first and ticked, one filled action issues them, a customer with a gap
// cannot be issued until it is fixed, a gap of the business is said once, the
// result page says what happened (never an e-mail) and what was refused stays
// listed with a retry for those only; no rule of the experience breaks at 320
// and 390 px.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/money/application/issue_invoice.dart';
import 'package:deskilo/features/money/application/issue_month.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_month_flow.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_month_result.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart';

const _entries = <ToInvoiceEntry>[
  (memberId: 'anna', name: 'Anna Alder', totalCents: 12000, kind: InvoiceKind.full, wasMember: null),
  (memberId: 'ben', name: 'Ben Birk', totalCents: 4550, kind: InvoiceKind.full, wasMember: null),
];

Finder _key(String k) => find.byKey(ValueKey(k));

/// Lets the flow's reads and writes finish.
Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle();

/// The money fake whose dry run says what the test set.
class _Repo extends DemoMoney {
  final Map<String, List<String>> missing = {};
  final Set<String> failing = {};

  /// A read held until the test lets it answer.
  final Map<String, Completer<void>> held = {};

  /// What each customer's month comes to, for the tests that read the month itself; none fails that read.
  final Map<String, int> bills = {};

  /// While set, the month's reads wait for it.
  Completer<void>? heldBills;

  @override
  DemoInvoiceQueries get invoiceQueries => _invoiceQueries;
  late final _invoiceQueries = _RepoInvoiceQueries(this);
}

class _RepoInvoiceQueries extends DemoInvoiceQueries {
  _RepoInvoiceQueries(this._o) : super(_o);
  final _Repo _o;

  @override
  Future<List<String>> invoiceIssueReadiness({
    required String workspaceId,
    required String memberId,
    required String period,
    InvoiceKind kind = InvoiceKind.full,
    String? replacesId,
    String correctionReason = '',
  }) async {
    await _o.held[memberId]?.future;
    if (_o.failing.contains(memberId)) throw StateError('offline');
    return _o.missing[memberId] ?? const [];
  }

  @override
  Future<({List<InvoiceLine> lines, int totalCents})> previewInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
  }) async {
    await _o.heldBills?.future;
    final cents = _o.bills[memberId] ?? (throw StateError('offline'));
    return (lines: [InvoiceLine(label: 'Desk', amountCents: cents)], totalCents: cents);
  }
}

/// A customer of the business, for the tests that read the month itself.
Member _customer(String id) =>
    Member(id: id, workspaceId: 'ws-1', userId: 'u-$id', isAdmin: false, isOwner: false, status: MemberStatus.active);

void main() {
  late _Repo repo;
  // #4949 -- the month as the overview reads it at Issue: the month the flow was opened with, unless a test changes it.
  var nowPeriod = '2026-10';
  List<ToInvoiceEntry>? nowEntries;
  final fixedCustomers = <String>[];
  var fixedBusiness = 0;

  void charge(String member) => repo.ledger.add(
    LedgerEntry(
      id: 'l-$member',
      memberId: member,
      kind: LedgerKind.charge,
      category: LedgerCategory.service,
      amountCents: 450,
      description: 'Coffee',
      period: '2026-10',
      createdAt: DateTime(2026, 10),
    ),
  );

  setUp(() {
    repo = _Repo();
    nowPeriod = '2026-10';
    nowEntries = null;
    fixedCustomers.clear();
    fixedBusiness = 0;
    charge('anna');
    charge('ben');
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    Future<void> Function(String memberId)? onFixCustomer,
    Future<void> Function()? onFixBusiness,
    List<ToInvoiceEntry> entries = _entries,
    FakeWorkspaceRepository? workspace,
    bool readsMonth = false,
  }) async {
    await pumpApp(
      tester,
      // The app's router keeps the auth stream alive; here a watcher does.
      Consumer(
        builder: (context, ref, _) {
          ref.watch(authStateProvider);
          // As the invoicing page under the flow does: its answer is the one the month was reviewed with.
          if (readsMonth) ref.watch(invoicingOverviewProvider);
          return InvoiceMonthFlow(
            period: '2026-10',
            entries: entries,
            currency: 'EUR',
            workspaceId: 'ws-1',
            onFixCustomer:
                onFixCustomer ?? (id) async => fixedCustomers.add(id),
            onFixBusiness: onFixBusiness ?? () async => fixedBusiness++,
          );
        },
      ),
      size: size,
      overrides: [
        ...standardTestOverrides(
          money: repo,
          auth: FakeAuthRepository.signedIn(),
          workspace: workspace ?? FakeWorkspaceRepository.withWorkspace(),
          clock: readsMonth ? FixedClock(DateTime.utc(2026, 11, 3, 12)) : null,
        ),
        if (readsMonth)
          workspaceMembersProvider.overrideWith((ref) async => [for (final e in entries) _customer(e.memberId)])
        else
          invoicingOverviewProvider.overrideWith(
            (ref) async => (period: nowPeriod, toInvoice: nowEntries ?? entries, open: const <OpenInvoiceEntry>[], unchecked: const <String>{}),
          ),
      ],
    );
    await _settle(tester);
  }

  testWidgets('every customer is ticked; the one filled action says how many '
      'and how much', (tester) async {
    await pump(tester);
    expect(find.text('Anna Alder'), findsOneWidget);
    expect(find.text('Ben Birk'), findsOneWidget);
    expect(find.text('Issue 2 invoices · €165.50'), findsOneWidget);
    expect(find.textContaining('2 OF 2 SELECTED'), findsOneWidget);
    expect(
      find.textContaining('can no longer be edited'),
      findsOneWidget,
      reason: 'the rule is said before issuing',
    );
    await tester.tap(_key('invoice-month-select-ben'));
    await _settle(tester);
    expect(find.text('Issue 1 invoice · €120.00'), findsOneWidget);
    expect(find.textContaining('1 OF 2 SELECTED'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the All row ticks and unticks every free customer', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(_key('invoice-month-all'));
    await _settle(tester);
    expect(find.textContaining('0 OF 2 SELECTED'), findsOneWidget);
    await tester.tap(_key('invoice-month-all'));
    await _settle(tester);
    expect(find.textContaining('2 OF 2 SELECTED'), findsOneWidget);
  });

  testWidgets('issuing ends on a result page that claims no e-mail', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(_key('invoice-month-issue'));
    await _settle(tester);
    expect(find.text('2 invoices issued'), findsOneWidget);
    expect(find.text('Issued'), findsNWidgets(2));
    expect(
      find.text('Each customer sees it in their account now.'),
      findsOneWidget,
    );
    expect(find.textContaining('e-mail'), findsNothing);
    expect(find.textContaining('sent'), findsNothing);
    expect(repo.invoices, hasLength(2));
    expect(_key('invoice-month-retry'), findsNothing);
  });

  group('#4949 -- the month is issued as it was reviewed', () {
    testWidgets('a ticked customer whose amount changed since the review: nothing is issued, and the person is told', (
      tester,
    ) async {
      await pump(tester);
      nowEntries = [
        (memberId: 'anna', name: 'Anna Alder', totalCents: 15000, kind: InvoiceKind.full, wasMember: null),
        _entries.last,
      ];
      await tester.tap(_key('invoice-month-issue'));
      await _settle(tester);
      expect(repo.invoices, isEmpty, reason: 'not one invoice of a month that moved under the review');
      expect(find.textContaining('This month changed since you opened it'), findsOneWidget);
    });

    testWidgets('the month to close moved on (its midnight passed): nothing is issued', (tester) async {
      await pump(tester);
      nowPeriod = '2026-11';
      await tester.tap(_key('invoice-month-issue'));
      await _settle(tester);
      expect(repo.invoices, isEmpty);
      expect(find.textContaining('This month changed since you opened it'), findsOneWidget);
    });

    testWidgets('a change of a customer who is not ticked does not stop the others', (tester) async {
      await pump(tester);
      await tester.tap(_key('invoice-month-select-ben'));
      await _settle(tester);
      nowEntries = [
        _entries.first,
        (memberId: 'ben', name: 'Ben Birk', totalCents: 9999, kind: InvoiceKind.full, wasMember: null),
      ];
      await tester.tap(_key('invoice-month-issue'));
      await _settle(tester);
      expect(repo.invoices, hasLength(1));
      expect(find.textContaining('This month changed since you opened it'), findsNothing);
    });

    testWidgets('the bills are kept between two reads, and asked again at Issue: a charge entered since is seen', (tester) async {
      repo.bills.addAll({'anna': 12000, 'ben': 4550});
      await pump(tester, readsMonth: true);
      repo.bills['anna'] = 15000;
      await tester.tap(_key('invoice-month-issue'));
      await _settle(tester);
      expect(repo.invoices, isEmpty, reason: 'the person reviewed €120.00');
      expect(find.textContaining('This month changed since you opened it'), findsOneWidget);
    });

    testWidgets('the same bills at Issue: the month is issued', (tester) async {
      repo.bills.addAll({'anna': 12000, 'ben': 4550});
      await pump(tester, readsMonth: true);
      await tester.tap(_key('invoice-month-issue'));
      await _settle(tester);
      expect(repo.invoices, hasLength(2));
    });

    testWidgets('who goes is settled when Issue is pressed: nobody is ticked in while the bills are read again', (tester) async {
      repo.bills.addAll({'anna': 12000, 'ben': 4550});
      await pump(tester, readsMonth: true);
      await tester.tap(_key('invoice-month-select-ben'));
      await _settle(tester);
      repo.heldBills = Completer<void>();
      await tester.tap(_key('invoice-month-issue'));
      await tester.pump();
      await tester.tap(_key('invoice-month-select-ben'), warnIfMissed: false);
      await tester.pump();
      repo.heldBills!.complete();
      await _settle(tester);
      expect(repo.invoices.map((i) => i.memberId), ['anna'], reason: "ben's bill was not read again");
    });

    testWidgets('a bill that cannot be read at Issue is a failed read with Try again, not a changed month', (tester) async {
      repo.bills.addAll({'anna': 12000, 'ben': 4550});
      await pump(tester, readsMonth: true);
      repo.bills.remove('anna');
      await tester.tap(_key('invoice-month-issue'));
      await _settle(tester);
      expect(repo.invoices, isEmpty);
      expect(find.textContaining('This month changed since you opened it'), findsNothing);
      expect(_key('invoice-month-review-retry'), findsOneWidget);
      repo.bills['anna'] = 12000;
      await tester.tap(_key('invoice-month-review-retry'));
      await _settle(tester);
      expect(repo.invoices, hasLength(2), reason: 'the page works again after a check that failed');
    });
  });

  group('a customer with a gap', () {
    testWidgets('is unticked, named "Needs a fix", cannot be ticked or '
        'issued, and is counted', (tester) async {
      repo.missing['ben'] = ['buyer_address'];
      await pump(tester);
      expect(_key('invoice-month-status-ben'), findsOneWidget);
      expect(find.textContaining('Needs a fix'), findsWidgets);
      expect(find.text('1 needs a fix'), findsOneWidget);
      expect(find.text('Issue 1 invoice · €120.00'), findsOneWidget);
      await tester.tap(_key('invoice-month-select-ben'));
      await _settle(tester);
      expect(
        find.text('Issue 1 invoice · €120.00'),
        findsOneWidget,
        reason: 'a row that needs a fix cannot be ticked',
      );
      await tester.tap(_key('invoice-month-issue'));
      await _settle(tester);
      expect(repo.invoices, hasLength(1), reason: 'only Anna was issued');
    });

    testWidgets('Fix opens the place, and on return the row is free again', (
      tester,
    ) async {
      repo.missing['ben'] = ['buyer_address'];
      await pump(tester);
      expect(_key('invoice-month-fix-ben'), findsOneWidget);
      // The details are completed while the person is away.
      repo.missing.clear();
      await tester.tap(_key('invoice-month-fix-ben'));
      await _settle(tester);
      expect(fixedCustomers, ['ben']);
      expect(_key('invoice-month-fix-ben'), findsNothing);
      expect(find.text('Issue 2 invoices · €165.50'), findsOneWidget);
      expect(find.text('1 needs a fix'), findsNothing);
    });
  });

  testWidgets('a gap of the business is said once, with one Fix, and the bar '
      'waits', (tester) async {
    repo.missing['anna'] = ['seller_region'];
    repo.missing['ben'] = ['seller_region'];
    await pump(tester);
    expect(_key('invoice-month-business-notice'), findsOneWidget);
    expect(_key('invoice-month-business-fix'), findsOneWidget);
    expect(_key('invoice-month-fix-anna'), findsNothing);
    expect(_key('invoice-month-fix-ben'), findsNothing);
    final bar = tester.widget<FilledButton>(find.descendant(of: _key('invoice-month-issue'), matching: find.byType(FilledButton)));
    expect(bar.onPressed, isNull, reason: 'nothing can be issued yet');
    repo.missing.clear();
    await tester.tap(_key('invoice-month-business-fix'));
    await _settle(tester);
    expect(fixedBusiness, 1);
    expect(_key('invoice-month-business-notice'), findsNothing);
    final again = tester.widget<FilledButton>(find.descendant(of: _key('invoice-month-issue'), matching: find.byType(FilledButton)));
    expect(again.onPressed, isNotNull);
  });

  testWidgets("the business's address is entered in the short sheet, over the flow", (tester) async {
    repo.missing['anna'] = ['seller_address'];
    repo.missing['ben'] = ['seller_address'];
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.workspaces[0] = workspace.workspaces[0].copyWith(vatRegimeConfirmedAt: DateTime.utc(2026));
    await pump(tester, workspace: workspace);
    await tester.tap(_key('invoice-month-business-fix'));
    await _settle(tester);
    await tester.enterText(_key('legal-identity-street'), '4 rue des Lilas');
    await tester.enterText(_key('legal-identity-postal-code'), '34120');
    await tester.enterText(_key('legal-identity-city'), 'Pézenas');
    repo.missing.clear();
    await tester.tap(_key('seller-facts-save'));
    await _settle(tester);
    expect(workspace.workspaces.first.city, 'Pézenas');
    expect(fixedBusiness, 0, reason: 'nobody was sent to another page');
    expect(_key('invoice-month-business-notice'), findsNothing);
  });

  testWidgets('#4948 a readiness read that fails leaves the row out until it '
      'is checked again', (tester) async {
    repo
      ..failing.add('ben')
      ..missing['anna'] = ['buyer_address'];
    await pump(tester);
    expect(
      _key('invoice-month-status-anna'),
      findsOneWidget,
      reason: 'the read of the other row did mark it',
    );
    expect(_key('invoice-month-status-ben'), findsNothing);
    expect(_key('invoice-month-unchecked-ben'), findsOneWidget);
    expect(find.text('1 not checked yet: left out of this run'), findsOneWidget);
    final off = tester.widget<FilledButton>(find.descendant(of: _key('invoice-month-issue'), matching: find.byType(FilledButton)));
    expect(off.onPressed, isNull, reason: 'nobody verified is in the run');
    repo.failing.clear();
    await tester.ensureVisible(_key('invoice-month-check-again-ben'));
    await _settle(tester);
    await tester.tap(_key('invoice-month-check-again-ben'));
    await _settle(tester);
    expect(
      find.text('Issue 1 invoice · €45.50'),
      findsOneWidget,
      reason: 'checked now: back in the run as first chosen',
    );
    await tester.tap(_key('invoice-month-issue'));
    await _settle(tester);
    expect(repo.invoices, hasLength(1));
    expect(repo.invoices.single.memberId, 'ben');
  });

  testWidgets('a customer the server refused is listed in words, the result '
      'is partial, and the retry is for those only', (tester) async {
    // Anna is invoiced for October already: the server refuses her alone.
    await repo.invoiceCommands.createInvoice(
      workspaceId: 'ws-1',
      memberId: 'anna',
      period: '2026-10',
    );
    await pump(tester);
    await tester.tap(_key('invoice-month-issue'));
    await _settle(tester);
    expect(find.text('1 of 2 invoices issued'), findsOneWidget);
    expect(find.text('Not done'), findsOneWidget);
    expect(find.text('Anna Alder'), findsOneWidget);
    expect(find.text('Ben Birk'), findsOneWidget);
    expect(
      find.text('The server did not issue it.'),
      findsNothing,
      reason: 'never that sentence',
    );
    expect(find.text('What was not done stays in To do.'), findsOneWidget);
    expect(_key('invoice-month-retry'), findsOneWidget);
    expect(find.text('Retry for these'), findsOneWidget);
    expect(
      find.text('The customer sees it in their account now.'),
      findsOneWidget,
      reason: 'one invoice, one customer',
    );
    expect(repo.invoices, hasLength(2), reason: 'only Ben was added');
  });

  testWidgets('#4948 a check still running keeps its customer out: issuing '
      'meanwhile sends only the verified ones', (tester) async {
    repo.held['ben'] = Completer<void>();
    await pump(tester);
    expect(_key('invoice-month-checking-ben'), findsOneWidget);
    expect(find.text('1 not checked yet: left out of this run'), findsOneWidget);
    expect(find.text('Issue 1 invoice · €120.00'), findsOneWidget);
    await tester.tap(_key('invoice-month-select-ben'), warnIfMissed: false);
    await tester.pump();
    expect(
      find.text('Issue 1 invoice · €120.00'),
      findsOneWidget,
      reason: 'a row not checked yet cannot be ticked',
    );
    await tester.tap(_key('invoice-month-issue'));
    await _settle(tester);
    expect(repo.invoices, hasLength(1), reason: 'Anna only: Ben was never checked');
    expect(repo.invoices.single.memberId, 'anna');
    repo.held['ben']!.complete();
    await _settle(tester);
  });

  testWidgets('a business Fix reads everyone again and undoes no untick', (
    tester,
  ) async {
    repo.missing['anna'] = ['seller_region'];
    repo.missing['ben'] = ['seller_region'];
    await pump(tester);
    await tester.tap(_key('invoice-month-select-ben'));
    await _settle(tester);
    // The business details are completed while the person is away.
    repo.missing.clear();
    await tester.tap(_key('invoice-month-business-fix'));
    await _settle(tester);
    expect(find.text('Issue 1 invoice · €120.00'), findsOneWidget);
    await tester.tap(_key('invoice-month-issue'));
    await _settle(tester);
    expect(repo.invoices, hasLength(1), reason: 'Ben stayed unticked');
  });

  testWidgets('leaving while issuing is held, and the run goes on if the page '
      'is gone', (tester) async {
    await pump(tester);
    await tester.tap(_key('invoice-month-issue'));
    await tester.pump();
    // The page goes away mid-run.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(repo.invoices, hasLength(2), reason: 'the run finished by itself');
  });

  testWidgets('a request a validator declined is said as the issue form says '
      'it and is not retried', (tester) async {
    // A receipt of a declined request: its look returns the declined outcome.
    const report = MonthIssueReport({
      'anna': (
        attempt: InvoiceIssueAttempt(
          workspaceId: 'ws-1',
          memberId: 'anna',
          period: '2026-10',
        ),
        outcome: CommandRefused<String>(
          Refusal(cause: InvoiceIssueDeclined('evt-1')),
        ),
      ),
    });
    expect(report.declined, ['anna']);
    expect(report.refused, isEmpty);
    expect(report.notDone, ['anna']);
    await pumpApp(
      tester,
      MonthResultView(
        report: report,
        entries: _entries,
        currency: 'EUR',
        busy: false,
        onRetry: () {},
        workspaceId: 'ws-1',
        onFixCustomer: (_) async {},
        onFixBusiness: (_) async {},
      ),
      size: const Size(390, 844),
      overrides: standardTestOverrides(money: repo),
    );
    await _settle(tester);
    expect(
      find.text(
        'The validation was declined or expired. No invoice was issued.',
      ),
      findsOneWidget,
      reason: 'one wording for every surface that issues',
    );
    expect(find.text('Could not be issued. Try again.'), findsNothing);
    expect(_key('invoice-month-retry'), findsNothing);
  });

  testWidgets('nothing issued is the failure tone: "No invoice issued"', (
    tester,
  ) async {
    await repo.invoiceCommands.createInvoice(
      workspaceId: 'ws-1',
      memberId: 'anna',
      period: '2026-10',
    );
    await repo.invoiceCommands.createInvoice(
      workspaceId: 'ws-1',
      memberId: 'ben',
      period: '2026-10',
    );
    await pump(tester);
    await tester.tap(_key('invoice-month-issue'));
    await _settle(tester);
    expect(find.text('No invoice issued'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsWidgets);
    expect(find.byIcon(Icons.check_circle), findsNothing);
    expect(_key('invoice-month-retry'), findsOneWidget);
  });

  for (final (width, scale) in [(320.0, 1.3), (390.0, 1.0), (1280.0, 1.0)]) {
    testWidgets('review and result keep the rules at $width px, ×$scale', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      repo.missing['ben'] = ['buyer_address'];
      await pump(tester, size: Size(width, 3000));
      expect(guardProblems(tester, width: width), isEmpty);
      await tester.tap(_key('invoice-month-issue'));
      await _settle(tester);
      expect(guardProblems(tester, width: width), isEmpty);
      semantics.dispose();
    });
  }

  // The pictures a pull request attaches (SHEET=1), at a phone's own height.
  testWidgets('sheet: review with a row that needs a fix, and the results', (
    tester,
  ) async {
    await loadSheetFonts();
    repo.missing['ben'] = ['buyer_address'];
    await pump(tester);
    await writeSheet(tester, sheet: 'invoice-month', name: 'review-fix');
    await tester.tap(_key('invoice-month-issue'));
    await _settle(tester);
    await writeSheet(tester, sheet: 'invoice-month', name: 'result');
  });

  testWidgets('sheet: a partial result', (tester) async {
    await loadSheetFonts();
    await repo.invoiceCommands.createInvoice(
      workspaceId: 'ws-1',
      memberId: 'anna',
      period: '2026-10',
    );
    await pump(tester);
    await tester.tap(_key('invoice-month-issue'));
    await _settle(tester);
    await writeSheet(tester, sheet: 'invoice-month', name: 'result-partial');
  });

  testWidgets('sheet: a business gap', (tester) async {
    await loadSheetFonts();
    repo.missing['anna'] = ['seller_address'];
    repo.missing['ben'] = ['seller_address'];
    await pump(tester);
    await writeSheet(tester, sheet: 'invoice-month', name: 'review-business');
  });

  testWidgets('#4945 -- a customer without a name is said so, never ticked, never issued', (tester) async {
    charge('cara');
    await pump(tester, entries: const [
      (memberId: 'anna', name: 'Anna Alder', totalCents: 12000, kind: InvoiceKind.full, wasMember: null),
      (memberId: 'ben', name: '   ', totalCents: 4550, kind: InvoiceKind.full, wasMember: null),
      (memberId: 'cara', name: '', totalCents: 450, kind: InvoiceKind.full, wasMember: null),
    ]);
    expect(find.text("The customer's name or company"), findsNWidgets(2), reason: 'no blank row');
    expect(find.text('Issue 1 invoice · €120.00'), findsOneWidget);
    await tester.tap(_key('invoice-month-select-ben'));
    await _settle(tester);
    expect(find.text('Issue 1 invoice · €120.00'), findsOneWidget, reason: 'it cannot be ticked');
    await tester.tap(_key('invoice-month-all'));
    await _settle(tester);
    await tester.tap(_key('invoice-month-all'));
    await _settle(tester);
    expect(find.text('Issue 1 invoice · €120.00'), findsOneWidget, reason: 'All ticks only the named');
    await tester.tap(_key('invoice-month-issue'));
    await _settle(tester);
    expect([for (final i in repo.invoices) i.memberId], ['anna'], reason: 'no unnamed customer reaches the command');
  });

  testWidgets('#4945 -- two customers of one name, and the owner of it, read apart on screen and to a screen reader',
      (tester) async {
    final semantics = tester.ensureSemantics();
    charge('cara');
    final spaces = FakeWorkspaceRepository.withWorkspace();
    spaces.memberEmails.addAll({'anna': 'sam@studio.example', 'ben': 'lee@work.example', 'cara': 'owner@space.example'});
    await pump(tester, workspace: spaces, entries: const [
      (memberId: 'anna', name: 'Sam Lee', totalCents: 12000, kind: InvoiceKind.full, wasMember: null),
      (memberId: 'ben', name: 'Sam Lee', totalCents: 4550, kind: InvoiceKind.full, wasMember: null),
      (memberId: 'cara', name: 'Sam Lee', totalCents: 450, kind: InvoiceKind.full, wasMember: null),
    ]);
    expect(find.text('Sam Lee'), findsNothing, reason: 'never three identical rows');
    for (final email in ['sam@studio.example', 'lee@work.example', 'owner@space.example']) {
      expect(find.text('Sam Lee · $email'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(email))), findsWidgets, reason: 'said to a screen reader');
    }
    semantics.dispose();
  });

  testWidgets('who left stands among the others, with until when they were a member', (tester) async {
    await pump(tester, entries: [
      const (memberId: 'anna', name: 'Anna Alder', totalCents: 12000, kind: InvoiceKind.full, wasMember: null),
      (memberId: 'ben', name: 'Ben Birk', totalCents: 4550, kind: InvoiceKind.full, wasMember: (until: DateTime(2026, 11, 14))),
    ]);
    expect(find.text('Anna Alder'), findsOneWidget);
    expect(find.text('Ben Birk · Was a member until November 2026'), findsOneWidget);
  });

  testWidgets('#4945 -- a name repaired is read again: that customer is ticked, the person\'s other choices are kept',
      (tester) async {
    charge('cara');
    final spaces = FakeWorkspaceRepository.withWorkspace();
    await pump(
      tester,
      workspace: spaces,
      entries: const [
        (memberId: 'anna', name: 'Anna Alder', totalCents: 12000, kind: InvoiceKind.full, wasMember: null),
        (memberId: 'ben', name: 'Ben Birk', totalCents: 4550, kind: InvoiceKind.full, wasMember: null),
        (memberId: 'cara', name: '', totalCents: 450, kind: InvoiceKind.full, wasMember: null),
      ],
      onFixCustomer: (id) async => spaces.memberNames[id] = 'Cara Cole',
    );
    await tester.tap(_key('invoice-month-select-ben'));
    await _settle(tester);
    expect(find.text('Issue 1 invoice · €120.00'), findsOneWidget);
    await tester.tap(_key('invoice-month-fix-cara'));
    await _settle(tester);
    expect(find.text('Cara Cole'), findsOneWidget, reason: 'the name is read again');
    expect(find.text('Issue 2 invoices · €124.50'), findsOneWidget, reason: 'Cara ticked, Ben left as the person chose');
  });
}
