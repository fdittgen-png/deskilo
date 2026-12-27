// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The month form offers who left for the months they were there in, with until when they were a member; for a later month
// it says until when. A wrong month of theirs is replaced from the page of the invoice.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/command_receipt.dart';
import 'package:deskilo/features/money/domain/invoice_queries.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_form_sheet.dart';
import 'package:deskilo/features/money/providers/invoicing_overview_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/invoices.dart';

final _line = find.byKey(const ValueKey('invoice-month-left-member'));
final _submit = find.byKey(const ValueKey('invoice-submit'));
final _dropdown = find.byKey(const ValueKey('invoice-member-dropdown'));
const _anna = 'Anna Berg · Was a member until November 2026';
const _later =
    'This person was a member until November 2026. Later months are not invoiced here: '
    'for anything after that, write them an invoice for goods or services.';

/// A business whose month names who left, as [months] says for each month.
class _Money extends DemoMoney {
  final Map<String, List<LeftMonth>> months = {};
  bool unread = false;

  /// What was issued, in order.
  final List<InvoiceIssueCommand> issued = [];

  @override
  DemoInvoiceQueries get invoiceQueries => _queries;
  late final _queries = _Months(this);

  @override
  DemoInvoiceCommands get invoiceCommands => _commands;
  late final _commands = _Commands(this);
}

/// The bills of [_Money].
class _Months extends DemoInvoiceQueries {
  _Months(this._o) : super(_o);
  final _Money _o;

  @override
  Future<MonthPreviews> previewMonth({
    required String workspaceId,
    required String period,
    required List<String> memberIds,
  }) async {
    if (_o.unread) throw StateError('no answer');
    final month = await super.previewMonth(workspaceId: workspaceId, period: period, memberIds: memberIds);
    return (bills: month.bills, failed: month.failed, left: _o.months[period] ?? const []);
  }
}

/// Keeps what is issued.
class _Commands extends DemoInvoiceCommands {
  _Commands(this._o) : super(_o);
  final _Money _o;

  @override
  Future<String> issueInvoiceWithReceipt(InvoiceIssueCommand command) {
    _o.issued.add(command);
    return super.issueInvoiceWithReceipt(command);
  }
}

/// Anna Berg, who left on 14 November and owes that month.
LeftMonth _gone(String id, {InvoiceKind kind = InvoiceKind.full, DateTime? until}) => (
  memberId: id,
  name: 'Anna Berg',
  until: until ?? DateTime(2026, 11, 14),
  kind: kind,
  bill: (lines: const [InvoiceLine(kind: 'subscription', label: '100', amountCents: 4000)], totalCents: 4000),
);

Member _member(String id, MemberStatus status) =>
    Member(id: id, workspaceId: 'ws-1', userId: 'user-$id', isAdmin: false, isOwner: false, status: status, subscriptionPct: 50);

/// Opens the month form in December, for [memberId] and [period] where they are given. Mia is a member, Anna left.
Future<void> _open(WidgetTester tester, _Money money, {String? memberId, String? period, Size size = const Size(900, 1400)}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) {
          ref
            ..watch(currentWorkspaceProvider)
            ..watch(workspaceMembersProvider);
          return TextButton(
            onPressed: () => unawaited(showInvoiceIssueSheet(context, ref, memberId: memberId, period: period)),
            child: const Text('open'),
          );
        },
      ),
    ),
    size: size,
    overrides: [
      ...standardTestOverrides(
        money: money,
        workspace: FakeWorkspaceRepository.withWorkspace(),
        clock: FixedClock(DateTime.utc(2026, 12, 10, 9)),
      ),
      workspaceMembersProvider.overrideWith(
        (ref) async => [_member('m-anna', MemberStatus.exited), _member('m-mia', MemberStatus.active)],
      ),
      memberNamesProvider.overrideWith((ref) async => {'m-mia': 'Mia'}),
    ],
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// Chooses [name] among the people the form offers.
Future<void> _choose(WidgetTester tester, String name) async {
  await tester.tap(_dropdown);
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.tap(what);
  await tester.pumpAndSettle();
}

final _next = find.byKey(const ValueKey('invoice-period-next'));
final _previous = find.byKey(const ValueKey('invoice-period-prev'));

void main() {
  late _Money money;
  setUp(() => money = _Money());

  testWidgets('who left is chosen for the month they were there in, and it is issued', (tester) async {
    money.months['2026-11'] = [_gone('m-anna')];
    await _open(tester, money);
    await _choose(tester, _anna);
    expect(_line, findsNothing);
    await _tap(tester, _submit);
    expect([for (final c in money.issued) (c.memberId, c.period, c.kind)], [('m-anna', '2026-11', InvoiceKind.full)]);
  });

  testWidgets('for a later month the form says until when they were a member, and issues nothing', (tester) async {
    money.months['2026-11'] = [_gone('m-anna')];
    await _open(tester, money, memberId: 'm-anna');
    expect(find.text(_anna), findsOneWidget, reason: 'opened for them, they are chosen');
    await _tap(tester, _next);
    expect(find.descendant(of: _line, matching: find.text(_later)), findsOneWidget);
    expect(find.text(_anna), findsNothing);
    expect(tester.widget<FilledButton>(_submit).onPressed, isNull);

    await _tap(tester, _previous);
    expect(_line, findsNothing);
    expect(find.text(_anna), findsOneWidget);
    expect(tester.widget<FilledButton>(_submit).onPressed, isNotNull);
  });

  testWidgets('a month of theirs without anything to invoice says that, not that it is too late', (tester) async {
    money.months['2026-11'] = [_gone('m-anna')];
    await _open(tester, money, memberId: 'm-anna');
    await _tap(tester, _previous);
    expect(_line, findsNothing);
    expect(find.text(_anna), findsOneWidget);
  });

  testWidgets('where only the use may be invoiced, only the use is issued', (tester) async {
    money.months['2026-11'] = [_gone('m-anna', kind: InvoiceKind.usage)];
    await _open(tester, money, memberId: 'm-anna');
    await _tap(tester, _submit);
    expect(money.issued.single.kind, InvoiceKind.usage);
  });

  testWidgets('a business that cannot say who left says so, and offers the members', (tester) async {
    money.unread = true;
    await _open(tester, money, memberId: 'm-anna');
    expect(find.byKey(const ValueKey('invoice-preview-unavailable')), findsOneWidget);
    expect(_line, findsNothing, reason: 'nobody is told a month is over that was not read');
    await _choose(tester, 'Mia');
    expect(tester.widget<FilledButton>(_submit).onPressed, isNotNull);
  });

  testWidgets('the longest line fits a phone', (tester) async {
    money.months['2026-11'] = [_gone('m-anna')];
    await _open(tester, money, memberId: 'm-anna', size: const Size(360, 740));
    await _tap(tester, _next);
    expect(tester.takeException(), isNull);
  });

  group('from the list to invoice of the page', () {
    final period = previousPeriodOf(kTestNow);

    /// Opens the month to invoice from the page, with Anna owing it.
    Future<void> openMonth(WidgetTester tester) async {
      money.months[period] = [_gone('m-anna')];
      await pumpInvoices(
        tester,
        money: money,
        overrides: [workspaceMembersProvider.overrideWith((ref) async => [_member('member-1', MemberStatus.active), _member('m-anna', MemberStatus.exited)])],
      );
      await openInvoicingTodo(tester);
      await _tap(tester, find.byKey(const ValueKey('invoicing-todo-invoiceTheMonth')));
      expect(find.textContaining('Anna Berg · Was a member until'), findsOneWidget);
    }

    final issue = find.byKey(const ValueKey('invoice-month-issue'));
    List<Invoice> hers() => money.invoices.where((i) => i.memberId == 'm-anna').toList();

    testWidgets('who left is issued, and is gone from it afterwards', (tester) async {
      await openMonth(tester);
      final container = ProviderScope.containerOf(tester.element(issue));
      await _tap(tester, issue);
      expect([for (final i in hers()) (i.period, i.kind)], [(period, InvoiceKind.full)]);
      expect((await container.read(invoicingOverviewProvider.future)).toInvoice, isEmpty);
    });

    testWidgets('a charge of theirs entered since is seen at Issue: nothing is issued', (tester) async {
      await openMonth(tester);
      final now = _gone('m-anna');
      money.months[period] = [
        (
          memberId: now.memberId,
          name: now.name,
          until: now.until,
          kind: now.kind,
          bill: (lines: const [InvoiceLine(kind: 'subscription', label: '100', amountCents: 5500)], totalCents: 5500),
        ),
      ];
      await _tap(tester, issue);
      expect(hers(), isEmpty);
      expect(find.textContaining('This month changed since you opened it'), findsOneWidget);
    });

    testWidgets('their month issued meanwhile by somebody else is not issued again', (tester) async {
      await openMonth(tester);
      await money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: 'm-anna', period: period);
      await _tap(tester, issue);
      expect(hers(), hasLength(1));
      expect(money.issued, isEmpty);
    });
  });

  testWidgets('a wrong month of theirs is replaced from the page of the invoice', (tester) async {
    final period = currentTestPeriod();
    await money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: 'm-anna', period: period);
    final wrong = money.invoices.single;
    money
      ..statement = money.statement.copyWith(feeCents: 20000)
      ..months[period] = [_gone('m-anna', until: kTestNow)];
    await pumpInvoices(
      tester,
      money: money,
      overrides: [
        workspaceMembersProvider.overrideWith(
          (ref) async => [_member('member-1', MemberStatus.active), _member('m-anna', MemberStatus.exited)],
        ),
      ],
    );
    await openInvoice(tester, wrong.id);
    await invoicePageMore(tester, 'invoice-more-replace');
    expect(find.byKey(const ValueKey('invoice-replaces-banner')), findsOneWidget);
    await _tap(tester, _submit);
    final right = money.invoices.singleWhere((i) => i.id != wrong.id);
    expect((right.memberId, right.period, right.replacesInvoiceId), ('m-anna', period, wrong.id));
    expect(money.invoices.singleWhere((i) => i.id == wrong.id).isVoided, isTrue);
  });
}
