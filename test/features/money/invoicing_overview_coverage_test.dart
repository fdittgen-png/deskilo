// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4946 -- a member whose invoice preview FAILED is not a member with nothing to bill: the overview names them, so the
// hub shows no complete total of the month until every member was read; and the previews are read a few at a time.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/providers/invoicing_overview_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

/// Previews by the member's id: `charge…` bills one line, `empty…` nothing, `timeout…` and `bad…` fail; it counts how
/// many are read at once.
class _Money extends DemoMoney {
  @override
  DemoInvoiceQueries get invoiceQueries => previews;
  late final previews = _Previews(this);
}

class _Previews extends DemoInvoiceQueries {
  // ignore: use_super_parameters
  _Previews(DemoMoney money) : super(money);

  final Set<String> failing = {};
  int inFlight = 0;
  int peak = 0;

  /// How many times each member's preview was read, by `workspace/member`.
  final Map<String, int> reads = {};

  /// While set, a preview of this workspace waits for it.
  Completer<void>? hold;
  String? holdWorkspace;

  @override
  Future<({List<InvoiceLine> lines, int totalCents})> previewInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
  }) async {
    inFlight++;
    if (inFlight > peak) peak = inFlight;
    reads.update('$workspaceId/$memberId', (n) => n + 1, ifAbsent: () => 1);
    try {
      await Future<void>.delayed(Duration.zero);
      if (hold != null && workspaceId == holdWorkspace) await hold!.future;
      if (failing.contains(memberId) || memberId.startsWith('timeout')) throw TimeoutException('preview');
      if (memberId.startsWith('bad')) throw const FormatException('malformed preview');
      if (memberId.startsWith('empty')) return (lines: const <InvoiceLine>[], totalCents: 0);
      return (lines: const [InvoiceLine(label: 'Desk', amountCents: 1200)], totalCents: 1200);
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

Future<InvoicingOverview> _overview(_Money money, List<String> ids) async {
  final spaces = FakeWorkspaceRepository.withWorkspace();
  final space = (await spaces.fetchMyWorkspaces()).first;
  final container = ProviderContainer(
    overrides: [
      ...standardTestOverrides(workspace: spaces, money: money),
      currentWorkspaceProvider.overrideWith((ref) async => space),
      workspaceMembersProvider.overrideWith((ref) async => [for (final id in ids) _member(id)]),
    ],
  );
  addTearDown(container.dispose);
  return container.read(invoicingOverviewProvider.future);
}

void main() {
  test('a charge, an empty month, a timeout and a malformed answer: two unchecked, one to invoice', () async {
    final overview = await _overview(_Money(), ['charge-1', 'empty-1', 'timeout-1', 'bad-1']);
    expect([for (final e in overview.toInvoice) e.memberId], ['charge-1']);
    expect(overview.unchecked, {'timeout-1', 'bad-1'}, reason: 'never read as nothing to bill');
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

  test('250 members are read a few at a time', () async {
    final money = _Money();
    final previews = money.previews;
    final overview = await _overview(money, [for (var i = 0; i < 250; i++) 'charge-$i']);
    expect(overview.toInvoice, hasLength(250));
    expect(previews.peak, lessThanOrEqualTo(previewConcurrency));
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
      retryUncheckedPreviews(container.invalidate, space.id, first);
      final retried = await container.read(invoicingOverviewProvider.future);
      expect([for (final e in retried.toInvoice) e.memberId]..sort(), ['charge-1', 'charge-2']);
      expect(retried.unchecked, isEmpty);
      expect(previews.reads['${space.id}/charge-1'], 1, reason: 'not read again');
      expect(previews.reads['${space.id}/charge-2'], 2);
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
      retryUncheckedPreviews(container.invalidate, first.id, before);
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
    });
  });
}
