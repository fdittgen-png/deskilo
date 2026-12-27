// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who left stands in the list to invoice until their last month is invoiced: named by the request that asks for the
// members anyway, kept and read again like the bills of the members.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/invoice_queries.dart';
import 'package:deskilo/features/money/domain/invoicing_wizard.dart';
import 'package:deskilo/features/money/presentation/screens/invoicing_wizard_screen.dart';
import 'package:deskilo/features/money/providers/invoicing_wizard_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/month_bills_provider.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

class _Money extends DemoMoney {
  @override
  DemoInvoiceQueries get invoiceQueries => month;
  late final month = _Month(this);
}

/// Every member owes 12.00; who left is what [left] says.
class _Month extends DemoInvoiceQueries {
  // ignore: use_super_parameters
  _Month(DemoMoney money) : super(money);

  List<LeftMonth> left = const [];
  List<Invoice> archive = const [];
  bool stopped = false;

  /// The people each request named, in order.
  final List<List<String>> calls = [];

  @override
  Future<List<Invoice>> fetchInvoices(String workspaceId) async => archive;

  @override
  Future<MonthPreviews> previewMonth({
    required String workspaceId,
    required String period,
    required List<String> memberIds,
  }) async {
    calls.add(memberIds);
    if (stopped) throw StateError('no answer');
    return (bills: {for (final id in memberIds) id: _bill(1200)}, failed: const <String>{}, left: left);
  }
}

InvoicePreview _bill(int fee, {int use = 0}) => (
  lines: [
    InvoiceLine(kind: 'subscription', label: '100', amountCents: fee),
    if (use > 0) InvoiceLine(kind: 'service', label: 'Lockers', amountCents: use),
  ],
  totalCents: fee + use,
);

/// Who left on 14 November and owes the fee and 15.00 of use.
LeftMonth _gone(String id, {InvoiceKind kind = InvoiceKind.full, bool read = true}) => (
  memberId: id,
  name: 'Anna Berg',
  until: DateTime(2026, 11, 14),
  kind: kind,
  bill: read ? _bill(4000, use: 1500) : null,
);

Invoice _issued(String memberId, InvoiceKind kind, {bool voided = false}) => Invoice(
  id: 'i-$memberId-${kind.name}',
  number: 'INV-1',
  title: '',
  lines: const [],
  totalCents: 4000,
  currency: 'EUR',
  workspaceId: 'ws-1',
  workspaceName: 'Demo',
  workspaceAddress: '',
  issuerName: '',
  signature: '',
  memberAddress: '',
  memberName: 'Anna Berg',
  issuedAt: DateTime(2026, 11, 30),
  period: '2026-11',
  memberId: memberId,
  kind: kind,
  voidedAt: voided ? DateTime(2026, 12, 2) : null,
);

/// A business with the active members [ids], which a test may change while it is open.
Future<ProviderContainer> _business(_Money money, List<String> ids) async {
  final spaces = FakeWorkspaceRepository.withWorkspace();
  final space = (await spaces.fetchMyWorkspaces()).first;
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      ...standardTestOverrides(workspace: spaces, money: money, clock: FixedClock(DateTime.utc(2026, 12, 10, 9))),
      currentWorkspaceProvider.overrideWith((ref) async => space),
      workspaceMembersProvider.overrideWith(
        (ref) async => [
          for (final (id, status) in [for (final id in ids) (id, MemberStatus.active), ('left-1', MemberStatus.exited)])
            Member(id: id, workspaceId: 'ws-1', userId: 'u-$id', isAdmin: false, isOwner: false, status: status),
        ],
      ),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// The list to invoice as it reads now: who, how much and which part.
Future<List<(String, int, InvoiceKind)>> _list(ProviderContainer container) async => [
  for (final e in (await container.read(invoicingOverviewProvider.future)).toInvoice) (e.memberId, e.totalCents, e.kind),
];

void main() {
  late _Money money;
  setUp(() => money = _Money());

  test('who left stands in the list with the last day, by the request that asks for the members', () async {
    money.month.left = [_gone('left-1')];
    final container = await _business(money, ['m-1']);
    final overview = await container.read(invoicingOverviewProvider.future);
    final entry = overview.toInvoice.singleWhere((e) => e.memberId == 'left-1');
    expect((entry.name, entry.totalCents, entry.kind), ('Anna Berg', 5500, InvoiceKind.full));
    expect(entry.wasMember, (until: DateTime(2026, 11, 14)));
    expect(overview.toInvoice.singleWhere((e) => e.memberId == 'm-1').wasMember, isNull);
    expect(money.month.calls, [
      ['m-1'],
    ]);
  });

  test('a business whose only member left is asked too, once', () async {
    money.month.left = [_gone('left-1')];
    final container = await _business(money, []);
    expect(await _list(container), [('left-1', 5500, InvoiceKind.full)]);
    container.invalidate(invoicingOverviewProvider);
    await _list(container);
    expect(money.month.calls, [<String>[]]);
  });

  test('they leave the list when the month is invoiced; after the fee went ahead the use is left', () async {
    money.month.left = [_gone('left-1')];
    final container = await _business(money, []);
    await _list(container);
    money.month.archive = [_issued('left-1', InvoiceKind.subscription)];
    container.invalidate(invoicesProvider);
    expect(await _list(container), [('left-1', 1500, InvoiceKind.usage)]);
    money.month.archive = [_issued('left-1', InvoiceKind.full)];
    container.invalidate(invoicesProvider);
    expect(await _list(container), isEmpty);
    final asked = money.month.calls.length;
    money.month.archive = [_issued('left-1', InvoiceKind.full, voided: true)];
    container.invalidate(invoicesProvider);
    expect(await _list(container), [('left-1', 5500, InvoiceKind.full)]);
    expect(money.month.calls, hasLength(asked + 1), reason: 'a voided invoice opens the month again: it is read again');
  });

  test('where the fee may not be invoiced the use alone is in the list, as an invoice of the use', () async {
    money.month.left = [_gone('left-1', kind: InvoiceKind.usage)];
    final container = await _business(money, []);
    expect(await _list(container), [('left-1', 1500, InvoiceKind.usage)]);
    money.month.archive = [_issued('left-1', InvoiceKind.usage)];
    container.invalidate(invoicesProvider);
    expect(await _list(container), isEmpty);
  });

  test('a bill of theirs that was not read is named as unread, and Try again reads it', () async {
    money.month.left = [_gone('left-1', read: false)];
    final container = await _business(money, ['m-1']);
    final overview = await container.read(invoicingOverviewProvider.future);
    expect(overview.unchecked, {'left-1'});
    money.month.left = [_gone('left-1')];
    retryUncheckedPreviews(container.read, container.invalidate, 'ws-1', overview);
    final again = await container.read(invoicingOverviewProvider.future);
    expect(again.unchecked, isEmpty);
    expect(again.toInvoice, hasLength(2));
  });

  test('when nobody answers who left, the month is not complete, and Try again asks once more', () async {
    money.month.stopped = true;
    final container = await _business(money, []);
    final overview = await container.read(invoicingOverviewProvider.future);
    expect(overview.unchecked, {leftUnread});
    money.month
      ..stopped = false
      ..left = [_gone('left-1')];
    retryUncheckedPreviews(container.read, container.invalidate, 'ws-1', overview);
    expect(await _list(container), [('left-1', 5500, InvoiceKind.full)]);
  });

  test('a member who leaves while the list is open is asked for again, and one who comes back stands in it once', () async {
    final ids = ['m-1', 'm-2'];
    final container = await _business(money, ids);
    expect(await _list(container), hasLength(2));
    ids.remove('m-2');
    money.month.left = [_gone('m-2')];
    container.invalidate(workspaceMembersProvider);
    expect(await _list(container), unorderedEquals([('m-1', 1200, InvoiceKind.full), ('m-2', 5500, InvoiceKind.full)]));
    ids.add('m-2');
    container.invalidate(workspaceMembersProvider);
    expect((await _list(container)).where((e) => e.$1 == 'm-2'), hasLength(1));
  });

  test('a charge entered since is seen: the change makes their bill old too', () async {
    money.month.left = [_gone('left-1')];
    final container = await _business(money, []);
    await _list(container);
    container.invalidate(billedChangeProvider);
    final bills = monthBillsProvider('ws-1', '2026-11');
    expect(container.read(bills).changedSince(container.read(billedChangeProvider)), isTrue);
    container.read(bills.notifier).forgetChanged();
    container.invalidate(invoicingOverviewProvider);
    await _list(container);
    expect(money.month.calls, hasLength(2));
  });

  test('the assistant has them for the month chosen in it', () async {
    money.month.left = [_gone('left-1')];
    final container = await _business(money, []);
    final bills = wizardPreviewsProvider('2026-11');
    container.listen(bills, (_, _) {});
    final month = await container.read(bills.future);
    expect([for (final l in month.left) l.memberId], ['left-1']);
    expect(money.month.calls, hasLength(1));
  });

  testWidgets('the assistant offers them with until when they were a member, until the month is invoiced', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    money.month.left = [_gone('left-1')];
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(money: money, clock: FixedClock(DateTime.utc(2026, 12, 10, 9))),
        child: const MaterialApp(home: InvoicingWizardScreen(initialRun: WizardRun.endOfMonth)),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final step = find.byKey(const ValueKey('wizard-step-issue'));
    await tester.ensureVisible(step);
    await tester.tap(step);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey('wizard-issue-left-1')), findsOneWidget);
    expect(find.text('Anna Berg · Was a member until November 2026'), findsOneWidget);
  });
}
