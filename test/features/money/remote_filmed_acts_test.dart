// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is shown while the app is filmed is invented, so nothing is decided or stored from it: no agreement, no order confirmed,
// declined or cleared up, no new supplier. When the filming begins or ends, an open sheet reads the other business again.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_remote_links.dart';
import 'package:deskilo/core/demo/data/fake_remote_orders.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/presentation/other_server/connect_business.dart';
import 'package:deskilo/features/money/presentation/other_server/open_remote_invitation_task.dart';
import 'package:deskilo/features/money/presentation/other_server/remote_link_section.dart';
import 'package:deskilo/features/money/presentation/other_server/remote_sale_part.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';

final _l10n = AppLocalizationsEn();
final _now = DateTime.utc(2026, 12, 3, 9);
const _werkhof = OtherBusiness(server: 'https://werkhof.example', name: 'Werkhof', country: 'DE', taxNumber: 'DE811907980');
const _party = (side: RemoteSide.buyer, id: 'party');
final _invitation = 'deskilo://connect?server=werkhof.example&link=00000000-0000-4000-8000-000000000001#${'0a' * 32}';

/// A connection that waits for this side.
const _waiting = RemoteLink(id: 'link', side: RemoteSide.buyer, partyId: 'party', state: RemoteLinkState.waitingUs, business: _werkhof, seen: 's');

/// An agreed connection whose new keys wait for this side.
const _renewed = RemoteLink(id: 'link', side: RemoteSide.buyer, partyId: 'party', state: RemoteLinkState.active, business: _werkhof, seen: 's',
    renewal: RemoteRenewal(waitsForUs: true, business: _werkhof, seen: 'n'));

/// Connections that cannot be read while [broken].
class _Breaking extends FakeRemoteLinks {
  _Breaking({required super.links}) : super(now: () => _now, partner: _werkhof);

  bool broken = false;

  @override
  Future<RemoteLinks> of(String workspaceId) async => broken ? throw FakeRemoteLinks.refusal(DkCode.dkn01) : await super.of(workspaceId);
}

/// Shows [page]; the answer switches the filming on or off.
Future<Future<void> Function({required bool on})> _pump(WidgetTester tester, Widget page, {required bool filmed, FakeRemoteLinks? links, FakeRemoteOrders? orders}) async {
  final recording = recordingSwitch(start: filmed);
  await pumpApp(
    tester,
    Scaffold(body: SingleChildScrollView(child: page)),
    size: const Size(800, 900),
    overrides: [
      ...standardTestOverrides(remoteLinks: links, remoteOrders: orders),
      recording.override,
      supplierRepositoryProvider.overrideWithValue(FakeSupplierRepository()),
      enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.businessesOnOtherServers}),
    ],
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(Navigator).first));
  return ({required bool on}) async {
    container.read(recording.filming.notifier).turn(on: on);
    await tester.pumpAndSettle();
  };
}

/// The widget with [key].
Finder _by(String key) => find.byKey(ValueKey(key));

/// The true name of the other business on the open card.
final _trueName = find.descendant(of: _by('other-business-card'), matching: find.textContaining('Werkhof', findRichText: true));

/// Presses [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_by(key));
  await tester.pumpAndSettle();
  await tester.tap(_by(key));
  await tester.pumpAndSettle();
}

/// Opens the invitation of the supplier's server from the supplier's page.
Future<void> _openInvitation(WidgetTester tester, {bool direct = false}) async {
  await _tap(tester, 'connect');
  if (!direct) await _tap(tester, 'connect-business-open');
  await tester.enterText(_by('remote-invitation-field'), _invitation);
  await _tap(tester, 'remote-invitation-show');
  expect(_by('other-business-card'), findsOneWidget);
}

/// The button that connects; [party] is null where the supplier is still to be made.
ConnectBusinessButton _connect() =>
    ConnectBusinessButton(workspaceId: 'ws', key: const ValueKey('connect'), linkedHere: false, onHere: () {}, party: _party);

void main() {
  for (final (name, link) in const [('a connection', _waiting), ('new keys', _renewed)]) {
    testWidgets('filmed, nobody agrees to $name; when the filming ends the true card is shown before agreeing is offered', (tester) async {
      final server = _Breaking(links: [link]);
      final film = await _pump(tester, const RemoteLinkSection(workspaceId: 'ws', party: _party), filmed: true, links: server);
      await _tap(tester, 'remote-link-look');
      expect(_trueName, findsNothing);
      await _tap(tester, 'remote-link-agree');
      expect(find.text(_l10n.recordingPrivacyWriteRefused), findsOneWidget);
      expect(server.links.single, same(link));

      server.broken = true;
      await film(on: false);
      expect(_by('other-business-card'), findsNothing);
      expect(_by('remote-link-agree'), findsNothing, reason: 'what cannot be read cannot be agreed to');
      server.broken = false;
      await _tap(tester, 'remote-link-agree-retry');
      expect(_trueName, findsOneWidget);
      await _tap(tester, 'remote-link-agree');
      expect(server.links.single.waitsForUs, isFalse);
    });
  }

  testWidgets('the true card leaves an open sheet when the filming begins', (tester) async {
    final film = await _pump(tester, const RemoteLinkSection(workspaceId: 'ws', party: _party), filmed: false,
        links: FakeRemoteLinks(now: () => _now, links: const [_waiting]));
    await _tap(tester, 'remote-link-look');
    expect(_trueName, findsOneWidget);
    await film(on: true);
    expect(_by('other-business-card'), findsOneWidget);
    expect(_trueName, findsNothing);
  });

  testWidgets('filmed, an invitation is not accepted; when the filming ends the true card is shown and can be agreed to', (tester) async {
    final server = FakeRemoteLinks(now: () => _now, partner: _werkhof);
    final film = await _pump(tester, _connect(), filmed: true, links: server);
    await _openInvitation(tester);
    await _tap(tester, 'remote-invitation-agree');
    expect(find.text(_l10n.recordingPrivacyWriteRefused), findsOneWidget);
    expect(server.links, isEmpty);
    expect(_trueName, findsNothing);
    await film(on: false);
    expect(_trueName, findsOneWidget);
    await film(on: true);
    expect(_trueName, findsNothing);
    await film(on: false);
    await _tap(tester, 'remote-invitation-agree');
    expect(server.links, hasLength(1));
  });

  testWidgets('filmed, an invitation fills in no form of a new supplier', (tester) async {
    final open = Builder(
      builder: (context) => TextButton(
        key: const ValueKey('connect'),
        onPressed: () => showOpenRemoteInvitation(context, workspaceId: 'ws'),
        child: const Text('open'),
      ),
    );
    await _pump(tester, open, filmed: true, links: FakeRemoteLinks(now: () => _now, partner: _werkhof));
    await _openInvitation(tester, direct: true);
    await _tap(tester, 'remote-invitation-new-party');
    expect(find.text(_l10n.recordingPrivacyWriteRefused), findsOneWidget);
    expect(_by('other-business-card'), findsOneWidget, reason: 'no form opened over it');
  });

  testWidgets('filmed, an order is neither confirmed nor declined, and no line of it is chosen for', (tester) async {
    RemoteOrder order(List<RemoteLineDoubt> doubts) => RemoteOrder(id: 'r', side: RemoteSide.seller, state: RemoteOrderState.open,
        sentAt: _now, documentId: 'so', partyId: 'party', business: 'Werkhof', fingerprint: 'f',
        lines: [RemoteOrderLine(id: '1', description: 'Linen apron', doubts: doubts)]);
    const part = RemoteSalePart(workspaceId: 'ws', orderId: 'so');
    final clear = FakeRemoteOrders(now: () => _now, orders: [order(const [])]);
    final film = await _pump(tester, part, filmed: true, orders: clear);
    await _tap(tester, 'remote-order-confirm');
    await _tap(tester, 'remote-order-decline');
    expect(find.text(_l10n.recordingPrivacyWriteRefused), findsWidgets);
    expect(_by('remote-order-decline-reason'), findsNothing);
    await film(on: false);
    await _tap(tester, 'remote-order-decline');
    await tester.enterText(_by('remote-order-decline-reason'), 'Sold out');
    await film(on: true);
    await _tap(tester, 'remote-order-decline-confirm');
    expect(clear.orders.single.state, RemoteOrderState.open);
    expect(clear.requests, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());

    final doubtful = FakeRemoteOrders(now: () => _now, orders: [order(const [RemoteLineDoubt.noItem])]);
    final filmLine = await _pump(tester, part, filmed: false, orders: doubtful);
    await _tap(tester, 'remote-line-choose-1');
    expect(find.text('Linen apron'), findsWidgets);
    await filmLine(on: true);
    expect(find.text('Linen apron'), findsNothing);
    await _tap(tester, 'remote-line-as-written');
    await _tap(tester, 'remote-line-save');
    expect(doubtful.orders.single.lines.single.choice, isNull);
  });
}
