// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4946 -- a member whose invoice preview FAILED is not a member with nothing to bill: the overview names them, so the
// hub shows no complete total of the month until every member was read. The month is asked in one request, only for the
// people whose bill is not known yet.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/invoice_queries.dart';
import 'package:deskilo/features/money/providers/invoicing_overview_providers.dart';
import 'package:deskilo/features/money/providers/invoicing_wizard_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

/// The month by the member's id: `charge…` bills one line, `empty…` nothing, `bad…` could not be computed.
class _Money extends DemoMoney {
  @override
  DemoInvoiceQueries get invoiceQueries => previews;
  late final previews = _Previews(this);
}

class _Previews extends DemoInvoiceQueries {
  // ignore: use_super_parameters
  _Previews(DemoMoney money) : super(money);

  final Set<String> failing = {};

  /// A request that names one of these people is stopped as a whole.
  final Set<String> stopping = {};

  /// Who left and may be invoiced for the month, named by every request.
  List<LeftMonth> left = const [];

  /// The invoices of the business.
  List<Invoice> archive = const [];

  /// The people each request named, in order, and how many requests ran at once.
  final List<List<String>> calls = [];
  int inFlight = 0;
  int peak = 0;

  /// While set, a request of this workspace waits for it.
  Completer<void>? hold;
  String? holdWorkspace;

  @override
  Future<List<Invoice>> fetchInvoices(String workspaceId) async => archive;

  @override
  Future<MonthPreviews> previewMonth({
    required String workspaceId,
    required String period,
    required List<String> memberIds,
  }) async {
    calls.add(memberIds);
    inFlight++;
    if (inFlight > peak) peak = inFlight;
    try {
      await Future<void>.delayed(Duration.zero);
      if (hold != null && workspaceId == holdWorkspace) await hold!.future;
      if (memberIds.any(stopping.contains)) throw TimeoutException('the month');
      final failed = {for (final id in memberIds) if (failing.contains(id) || id.startsWith('bad')) id};
      return (
        bills: {
          for (final id in memberIds)
            if (!failed.contains(id) && !id.startsWith('empty'))
              id: (lines: const [InvoiceLine(label: 'Desk', amountCents: 1200)], totalCents: 1200),
        },
        failed: failed,
        left: left,
      );
    } finally {
      inFlight--;
    }
  }
}

Member _member(String id) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: 'u-$id',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
);

/// A business with the people [ids], its bills read from [money].
Future<ProviderContainer> _business(_Money money, List<String> ids) async {
  final spaces = FakeWorkspaceRepository.withWorkspace();
  final space = (await spaces.fetchMyWorkspaces()).first;
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      ...standardTestOverrides(workspace: spaces, money: money),
      currentWorkspaceProvider.overrideWith((ref) async => space),
      workspaceMembersProvider.overrideWith((ref) async => [for (final id in ids) _member(id)]),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<InvoicingOverview> _overview(_Money money, List<String> ids) async =>
    (await _business(money, ids)).read(invoicingOverviewProvider.future);

/// The bills the invoicing run reviews for a month.
Future<MonthPreviews> _run(_Money money, List<String> ids) async {
  final container = await _business(money, ids);
  final bills = wizardPreviewsProvider('2026-11');
  container.listen(bills, (_, _) {});
  return container.read(bills.future);
}

void main() {
  test('a charge, an empty month and two bills that failed: two unchecked, one to invoice', () async {
    final overview = await _overview(_Money(), ['charge-1', 'empty-1', 'bad-1', 'bad-2']);
    expect([for (final e in overview.toInvoice) e.memberId], ['charge-1']);
    expect(overview.unchecked, {'bad-1', 'bad-2'}, reason: 'never read as nothing to bill');
  });

  test('a business of 26 people is one request', () async {
    final money = _Money();
    final people = [for (var i = 0; i < 26; i++) 'charge-$i'];
    final overview = await _overview(money, people);
    expect(overview.toInvoice, hasLength(26));
    expect(money.previews.calls, [people]);
  });

  test('the invoicing run asks for its month in one request, and a bill that failed is no empty bill', () async {
    final money = _Money();
    final people = ['empty-1', 'bad-1', for (var i = 0; i < 24; i++) 'charge-$i'];
    final bills = (await _run(money, people)).bills;
    expect(money.previews.calls, [people]);
    expect(bills['charge-0']!.totalCents, 1200);
    expect(bills['empty-1']!.lines, isEmpty);
    expect(bills.keys, isNot(contains('bad-1')));
  });

  test('a run whose request is stopped is a failed read, never a month without bills', () async {
    final money = _Money()..previews.stopping.add('charge-1');
    await expectLater(_run(money, ['charge-1', 'charge-2']), throwsA(isA<TimeoutException>()));
  });

  test('a person whose month is invoiced is not asked for', () async {
    final money = _Money();
    money.previews.archive = [
      Invoice(
        id: 'inv-1',
        workspaceId: 'ws-1',
        memberId: 'charge-1',
        number: '2026-0001',
        title: 'The month',
        lines: const [InvoiceLine(label: 'Desk', amountCents: 1200)],
        currency: 'EUR',
        workspaceName: 'Space',
        workspaceAddress: '',
        memberName: 'One',
        memberAddress: '',
        issuerName: 'Space',
        signature: '',
        issuedAt: DateTime.utc(2026, 12),
        totalCents: 1200,
        period: (await _overview(_Money(), const [])).period,
      ),
    ];
    final overview = await _overview(money, ['charge-1', 'charge-2']);
    expect([for (final e in overview.toInvoice) e.memberId], ['charge-2']);
    expect(money.previews.calls, [
      ['charge-2'],
    ]);
  });

  test('a request stopped by the time limit leaves its own people unchecked, not the others', () async {
    final money = _Money()..previews.stopping.add('charge-60');
    final overview = await _overview(money, [for (var i = 0; i < 120; i++) 'charge-$i']);
    expect(money.previews.calls.map((c) => c.length), [50, 50, 20]);
    expect(overview.unchecked, {for (var i = 50; i < 100; i++) 'charge-$i'});
    expect(overview.toInvoice, hasLength(70));
  });

  test('all fail, then the retry reads them: no empty success before, no duplicate after', () async {
    final money = _Money();
    final previews = money.previews..failing.addAll({'charge-1', 'charge-2'});
    final failed = await _overview(money, ['charge-1', 'charge-2']);
    expect(failed.toInvoice, isEmpty);
    expect(failed.unchecked, {'charge-1', 'charge-2'});
    previews.failing.clear();
    final retried = await _overview(money, ['charge-1', 'charge-2']);
    expect([for (final e in retried.toInvoice) e.memberId]..sort(), ['charge-1', 'charge-2']);
    expect(retried.unchecked, isEmpty);
  });

  test('250 members are asked fifty at a time, one request after the other', () async {
    final money = _Money();
    final previews = money.previews;
    final overview = await _overview(money, [for (var i = 0; i < 250; i++) 'charge-$i']);
    expect(overview.toInvoice, hasLength(250));
    expect(previews.calls.map((c) => c.length), everyElement(monthPreviewBatch));
    expect(previews.calls, hasLength(5));
    expect(previews.peak, 1);
  });

  group('Try again reads only the customers it could not read', () {
    test('the customers already read keep their answer; the failed one is read again, once', () async {
      final money = _Money();
      final previews = money.previews..failing.add('charge-2');
      final spaces = FakeWorkspaceRepository.withWorkspace();
      final space = (await spaces.fetchMyWorkspaces()).first;
      final container = ProviderContainer(
        overrides: [
          ...standardTestOverrides(workspace: spaces, money: money),
          currentWorkspaceProvider.overrideWith((ref) async => space),
          workspaceMembersProvider.overrideWith((ref) async => [_member('charge-1'), _member('charge-2')]),
        ],
      );
      addTearDown(container.dispose);
      final first = await container.read(invoicingOverviewProvider.future);
      expect(first.unchecked, {'charge-2'});
      expect([for (final e in first.toInvoice) e.memberId], ['charge-1'], reason: 'the read customer stays usable');
      previews.failing.clear();
      retryUncheckedPreviews(container.read, container.invalidate, space.id, first);
      final retried = await container.read(invoicingOverviewProvider.future);
      expect([for (final e in retried.toInvoice) e.memberId]..sort(), ['charge-1', 'charge-2']);
      expect(retried.unchecked, isEmpty);
      expect(previews.calls, [
        ['charge-1', 'charge-2'],
        ['charge-2'],
      ], reason: 'who was read is not read again');
    });

    test("a workspace switched during the retry: the old workspace's answers never fill the new review", () async {
      final money = _Money();
      final previews = money.previews..failing.add('charge-old');
      final spaces = FakeWorkspaceRepository.withWorkspace();
      final first = (await spaces.fetchMyWorkspaces()).first;
      final second = first.copyWith(id: 'ws-2', name: 'Second');
      var current = first;
      final container = ProviderContainer(
        overrides: [
          ...standardTestOverrides(workspace: spaces, money: money),
          currentWorkspaceProvider.overrideWith((ref) async => current),
          workspaceMembersProvider.overrideWith((ref) async {
            final space = await ref.watch(currentWorkspaceProvider.future);
            return space?.id == second.id ? [_member('charge-new')] : [_member('charge-old')];
          }),
        ],
      );
      addTearDown(container.dispose);
      // The hub is open and follows the overview, as whenever Try again can be pressed.
      container.listen(invoicingOverviewProvider, (_, _) {});
      final before = await container.read(invoicingOverviewProvider.future);
      expect(before.unchecked, {'charge-old'});
      // The retry of the first workspace is slow; the person switches before it answers.
      previews
        ..failing.clear()
        ..hold = Completer<void>()
        ..holdWorkspace = first.id;
      retryUncheckedPreviews(container.read, container.invalidate, first.id, before);
      final pending = container.read(invoicingOverviewProvider.future);
      current = second;
      container.invalidate(currentWorkspaceProvider);
      final after = await container.read(invoicingOverviewProvider.future);
      previews.hold!.complete();
      await pending.then((_) {}, onError: (_) {});
      final latest = await container.read(invoicingOverviewProvider.future);
      for (final overview in [after, latest]) {
        expect([for (final e in overview.toInvoice) e.memberId], ['charge-new']);
        expect(overview.unchecked, isEmpty);
      }

      // Back in the first business its month is asked again: what was kept there may be old by now.
      final asked = previews.calls.length;
      current = first;
      container.invalidate(currentWorkspaceProvider);
      final back = await container.read(invoicingOverviewProvider.future);
      expect([for (final e in back.toInvoice) e.memberId], ['charge-old']);
      expect(previews.calls.skip(asked), [
        ['charge-old'],
      ]);
    });
  });
}
