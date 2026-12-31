// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stopped halfway outside DesKilo on What needs you: for each way out the line, who is told, from when on and until when.
import 'package:deskilo/app/attention_sources/stopped_outside_attention_sources.dart';
import 'package:deskilo/core/demo/data/fake_stopped_outside.dart';
import 'package:deskilo/core/demo/data/instance_repository.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/domain/instance_responsibles.dart';
import 'package:deskilo/features/workspace/domain/stopped_outside.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/attention_stopped_words.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/attention_sources.dart';
import 'package:deskilo/features/workspace/providers/instance_providers.dart';
import 'package:deskilo/features/workspace/providers/stopped_outside_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 12, 30, 12);

const _house = Workspace(
  id: 'w',
  name: 'House',
  inviteCode: 'x',
  countryCode: 'DE',
  currencyCode: 'EUR',
  timezone: 'Europe/Berlin',
);

/// [source] with one row [what] asked for [ago] before now.
OutsideFact _fact(StoppedSource source, String what, {Duration ago = const Duration(hours: 1), bool open = true, bool tries = false}) => (
  source: source,
  row: StoppedOutside(what: StoppedKind.values.byName(what), since: _now.subtract(ago), label: 'F-12', minor: 2400, currency: 'EUR', target: 't-1', id: 'x-1'),
  open: open,
  tries: tries,
);

/// A person who is an operator of the server, or not.
class _Person extends FakeInstanceRepository {
  _Person(this.role);

  final InstanceRole? role;

  @override
  Future<InstanceResponsibles> responsibles() async => InstanceResponsibles(you: role);
}

/// Fails every read.
class _Unreadable extends FakeStoppedOutside {
  _Unreadable() : super(now: () => _now);

  @override
  Future<List<StoppedOutside>> of(String workspaceId, StoppedSource source) async => throw StateError('no answer');
}

void main() {
  final all = WorkspacePermission.values.toSet();

  /// The lines of these sources for a person with [held].
  Future<List<Attention>> lines(FakeStoppedOutside outside, {Set<WorkspacePermission>? held, InstanceRole? role}) async {
    final container = ProviderContainer(overrides: [
      stoppedOutsideRepositoryProvider.overrideWithValue(outside),
      instanceRepositoryProvider.overrideWithValue(_Person(role)),
      currentWorkspaceProvider.overrideWith((ref) async => _house),
      attentionSourcesProvider.overrideWithValue(stoppedOutsideAttentionSources),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(held ?? all),
    ]);
    addTearDown(container.dispose);
    container.listen(attentionProvider, (_, _) {});
    return container.read(attentionProvider.future);
  }

  FakeStoppedOutside of(OutsideFact fact) => FakeStoppedOutside(now: () => _now, facts: [fact]);

  for (final (source, what, action, route, right) in const [
    (StoppedSource.cardPayments, 'unknown', AttentionAction.answerCardPayment, '/till/receipts', WorkspacePermission.issueInvoices),
    (StoppedSource.tillSignatures, 'requested', AttentionAction.checkSaleSignature, '/till/receipts', WorkspacePermission.issueInvoices),
    (StoppedSource.tillSignatures, 'left', AttentionAction.checkSaleSignature, '/till/drawer', WorkspacePermission.issueInvoices),
    (StoppedSource.invoiceMails, 'invoice', AttentionAction.sayWhetherMailArrived, '/invoices/t-1', WorkspacePermission.issueInvoices),
    (StoppedSource.invoiceMails, 'reminder', AttentionAction.sayWhetherMailArrived, '/invoices/t-1', WorkspacePermission.issueInvoices),
    (StoppedSource.orderMails, 'order', AttentionAction.sayWhetherMailArrived, '/money/purchase-orders/order/t-1', WorkspacePermission.managePurchases),
    (StoppedSource.classNotices, 'notice', AttentionAction.tellClassYourself, '/sessions/roster/t-1', WorkspacePermission.viewRoster),
    (StoppedSource.accountingTransfers, 'transfer', AttentionAction.deliverToAccountingAgain, '/money/accounting', WorkspacePermission.manageBilling),
    (StoppedSource.accountingUnclear, 'unclear', AttentionAction.deliverToAccountingAgain, '/money/accounting', WorkspacePermission.viewFinances),
    (StoppedSource.passNotices, 'passNotice', AttentionAction.tellClassYourself, '/sessions/customers', WorkspacePermission.viewRoster),
    (StoppedSource.roomNotices, 'roomNotice', AttentionAction.tellClassYourself, '/sessions/roster?day=t-1', WorkspacePermission.viewRoster),
  ]) {
    test('${source.name} ($what): a line for who may act, none without the right, gone once solved', () async {
      final line = (await lines(of(_fact(source, what)))).single;
      expect((line.action, line.route, line.waitingSince), (action, route, _now.subtract(const Duration(hours: 1))));
      expect(await lines(of(_fact(source, what)), held: all.difference({right})), isEmpty);
      expect(await lines(of(_fact(source, what, open: false))), isEmpty);
    });
  }

  test('a card payment of 14 minutes raises no line, one of 15 does', () async {
    Future<int> after(int minutes) async =>
        (await lines(of(_fact(StoppedSource.cardPayments, 'requested', ago: Duration(minutes: minutes))))).length;
    expect((await after(14), await after(15)), (0, 1));
  });

  test('a transfer and a notice that are still tried raise none', () async {
    for (final source in [StoppedSource.accountingTransfers, StoppedSource.classNotices]) {
      expect(await lines(of(_fact(source, 'unknown', tries: true))), isEmpty);
    }
  });

  test('a source that cannot be read says so, each by its own name', () async {
    final said = await lines(_Unreadable());
    expect({for (final l in said) (l.action, l.subject)}, {
      for (final s in StoppedSource.values) (AttentionAction.retryRead, s.name),
    });
  });

  test('only the operator is told which server refused, and the line names the server', () async {
    FakeStoppedOutside refused() => FakeStoppedOutside(
      now: () => _now,
      servers: [RefusedStatuses(id: 's-1', server: 'https://partner.example', count: 1, again: true, since: _now)],
    );
    final line = (await lines(refused(), role: InstanceRole.delegate)).single;
    expect((line.action, line.route, line.business, line.waitingSince), (AttentionAction.askServerOperator, '/installation/diagnostics?tab=businesses', 'https://partner.example', _now));
    expect(await lines(refused()), isEmpty);
    final sent = refused();
    await sent.sendAgain('s-1');
    expect(await lines(sent, role: InstanceRole.owner), isEmpty);
  });

  test('past the time of the message the line no longer says to send it again', () async {
    final l10n = AppLocalizationsEn();
    Future<String> said({required bool again}) async => attentionStoppedTitle(
      l10n,
      (await lines(
        FakeStoppedOutside(now: () => _now, servers: [RefusedStatuses(id: 's-1', server: 'https://partner.example', count: 1, again: again, since: _now)]),
        role: InstanceRole.owner,
      )).single,
      const AppFormat(locale: 'en_GB', currencyCode: 'EUR'),
    );
    expect(await said(again: true), contains('send it again'));
    expect(await said(again: false), allOf(contains('can no longer be sent'), contains('Tell its operator, then mark it as settled'), isNot(contains('send it again'))));
  });

  test('a line says what happened, which amount or document, and what it means', () async {
    final l10n = AppLocalizationsEn();
    Future<String> said(StoppedSource source, String what) async =>
        attentionStoppedTitle(l10n, (await lines(of(_fact(source, what)))).single, const AppFormat(locale: 'en_GB', currencyCode: 'EUR'));
    expect(await said(StoppedSource.cardPayments, 'unknown'), allOf(contains('24.00'), contains('no receipt yet')));
    expect(await said(StoppedSource.invoiceMails, 'invoice'), contains('Not known whether invoice F-12'));
    expect(await said(StoppedSource.accountingTransfers, 'transfer'), contains('Document F-12 from x-1 did not reach'));
    expect(await said(StoppedSource.accountingUnclear, 'unclear'), allOf(contains('not certain that document F-12'), contains('creates nothing twice')));
    expect(await said(StoppedSource.passNotices, 'passNotice'), contains('their pass is ending'));
    expect(await said(StoppedSource.roomNotices, 'roomNotice'), contains('a room was reserved for them or moved'));
  });

  test('a refused membership says that it is sent again by itself, an ended one what is left to do', () async {
    Future<Attention> line(ServerMessageKind kind) async => (await lines(
      FakeStoppedOutside(
        now: () => _now,
        servers: [RefusedStatuses(id: kind.name, server: 'https://home.example', count: 2, again: false, kind: kind, since: _now)],
      ),
      role: InstanceRole.owner,
    )).single;
    Future<String> said(ServerMessageKind kind) async =>
        attentionStoppedTitle(AppLocalizationsEn(), await line(kind), const AppFormat(locale: 'en_GB', currencyCode: 'EUR'));
    expect((await line(ServerMessageKind.membership)).waitingSince, _now);
    expect(await said(ServerMessageKind.membership), allOf(contains('https://home.example refused 2 memberships'), contains('sent again by themselves')));
    expect(await said(ServerMessageKind.endedMembership), allOf(contains('not sent again'), contains('mark them as settled')));
  });
}
