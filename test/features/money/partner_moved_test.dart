// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business on another server says where it is now: a sentence to read on the page of the connection, beside the orders that wait and
// under What needs you, never something that connects. And the other side: a connection that came with a move asks for a new invitation.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_remote_links.dart';
import 'package:deskilo/core/demo/data/fake_remote_orders.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/presentation/other_server/remote_link_section.dart';
import 'package:deskilo/features/money/presentation/other_server/remote_purchase_part.dart';
import 'package:deskilo/features/money/presentation/other_server/remote_sale_part.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/attention_lines.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _l10n = AppLocalizationsEn();
final _now = DateTime.utc(2026, 12, 3, 9);
const _address = 'https://new.werkhof.example';
const _werkhof = OtherBusiness(server: 'https://werkhof.example', name: 'Werkhof', country: 'DE');
const _party = (side: RemoteSide.buyer, id: 'party');
final _says = _l10n.partnerMovedSays('Werkhof', _address);
const _draft = PurchaseOrder(id: 'po', reference: 'PO-1', supplierId: 'party', supplierName: 'Werkhof', state: PurchaseOrderState.draft,
    currency: 'EUR', revision: 1, lines: []);

/// The connection with the supplier, as the server writes it, with what [more] says.
RemoteLink _link(Map<String, Object?> more) => RemoteLink.fromJson({
  'link_id': 'link',
  'side': 'buyer',
  'party_id': 'party',
  'state': 'active',
  'server': _werkhof.server,
  'business': const {'name': 'Werkhof', 'country': 'DE'},
  ...more,
});

/// The supplier has moved.
RemoteLink _moved({RemoteRenewal? renewal}) => RemoteLink(id: 'link', side: RemoteSide.buyer, partyId: 'party', state: RemoteLinkState.active,
    business: _werkhof, movedTo: _address, movedSaidAt: _now, attention: RemoteLinkTrouble.undelivered, renewal: renewal);

/// This business has moved, and the keys of the connection stayed behind.
const _withoutKeys = RemoteLink(id: 'link', side: RemoteSide.buyer, partyId: 'party', state: RemoteLinkState.waitingUs, business: _werkhof,
    needsInvitation: true);

/// The order of [side] in [state] with a business that has moved.
RemoteOrder _order(RemoteSide side, RemoteOrderState state) => RemoteOrder(id: 'r', side: side, state: state, sentAt: _now, documentId: 'po',
    partyId: 'party', business: 'Werkhof', partnerMoved: true);

/// Shows [page] over [links] and [orders].
Future<FakeRemoteLinks> _pump(WidgetTester tester, Widget page, {List<RemoteLink> links = const [], List<RemoteOrder> orders = const [],
    bool filmed = false, bool mayAgree = true, Size size = const Size(390, 844), Locale? locale, double? textScale}) async {
  final server = FakeRemoteLinks(now: () => _now, links: links, mayAgree: mayAgree);
  await pumpApp(
    tester,
    Scaffold(body: SingleChildScrollView(child: page)),
    size: size,
    locale: locale,
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
        remoteLinks: server,
        remoteOrders: FakeRemoteOrders(now: () => _now, orders: orders),
      ),
      recordingPrivacyProvider.overrideWithValue(filmed),
      supplierRepositoryProvider.overrideWithValue(FakeSupplierRepository()),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.businessesOnOtherServers}),
    ],
  );
  await tester.pumpAndSettle();
  return server;
}

/// The lines under What needs you.
Widget _needsYou() => Consumer(
  builder: (context, ref, _) => SizedBox(height: 800, child: AttentionSections(lines: ref.watch(attentionProvider).value ?? const [])),
);

/// No text on the screen can be pressed, and no button carries the address.
void _addressIsOnlyText(WidgetTester tester) {
  for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
    text.text.visitChildren((span) {
      expect(span is TextSpan && span.recognizer is TapGestureRecognizer, isFalse);
      return true;
    });
  }
  expect(find.ancestor(of: find.textContaining(_address), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)), findsNothing);
}

void main() {
  test('the words of the server are read, and an older server says none of them', () {
    final read = _link({'moved_to': _address, 'moved_said_at': '2026-12-03T09:00:00Z', 'needs_invitation': true});
    expect((read.movedTo, read.movedSaidAt, read.needsInvitation), (_address, _now, true));
    final older = _link(const {});
    expect((older.movedTo, older.needsInvitation), (null, false));
  });

  testWidgets('the page of the connection says it once, as text, and that orders wait', (tester) async {
    await _pump(tester, const RemoteLinkSection(workspaceId: 'ws', party: _party), links: [_moved()]);
    expect(find.text(_says), findsOneWidget);
    expect(find.text(_l10n.partnerMovedOrdersWait), findsOneWidget);
    expect(find.byKey(const ValueKey('remote-link-attention')), findsNothing, reason: 'a message that waits for the move is no fault');
    _addressIsOnlyText(tester);
  });

  testWidgets('under What needs you it is one line until the new invitation was opened', (tester) async {
    await _pump(tester, _needsYou(), links: [_moved()]);
    expect(find.textContaining(_address), findsOneWidget);
    expect(find.text(_l10n.attentionOtherServerMessage), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, _needsYou(), links: [_moved(renewal: const RemoteRenewal(waitsForUs: false, business: _werkhof))]);
    expect(find.textContaining(_address), findsNothing);
  });

  testWidgets('orders to a business that moved wait and say so; a finished one does not', (tester) async {
    const page = RemotePurchasePart(workspaceId: 'ws', order: _draft);
    const note = ValueKey('remote-order-partner-moved');
    await _pump(tester, page, links: [_moved()]);
    expect(find.byKey(note), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, page, links: [_moved()], orders: [_order(RemoteSide.buyer, RemoteOrderState.received)]);
    expect(find.text(_l10n.partnerMovedOrderWaits('Werkhof')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, page, links: [_moved()], orders: [_order(RemoteSide.buyer, RemoteOrderState.confirmed)]);
    expect(find.byKey(note), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, const RemoteSalePart(workspaceId: 'ws', orderId: 'po'), orders: [_order(RemoteSide.seller, RemoteOrderState.open)]);
    expect(find.byKey(note), findsOneWidget);
  });

  testWidgets('a connection without its keys asks for an invitation, and is done once it is made', (tester) async {
    await _pump(tester, _needsYou(), links: const [_withoutKeys]);
    expect(find.text(_l10n.attentionPartnerInvite('Werkhof')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, _needsYou(), links: const [_withoutKeys], mayAgree: false);
    expect(find.text(_l10n.attentionPartnerInvite('Werkhof')), findsNothing, reason: 'who agrees makes the invitation');
    await tester.pumpWidget(const SizedBox.shrink());

    final server = await _pump(tester, const RemoteLinkSection(workspaceId: 'ws', party: _party), links: const [_withoutKeys]);
    expect(find.text(_l10n.partnerNeedsInvitation), findsOneWidget);
    expect(find.byKey(const ValueKey('remote-link-look')), findsNothing, reason: 'there is nothing to agree to yet');
    expect(find.byKey(const ValueKey('remote-link-pause')), findsNothing);
    expect((await server.of('ws')).waiting, hasLength(1));
    await server.renew('link', 'renew');
    expect((await server.of('ws')).waiting, isEmpty);
    expect(find.byKey(const ValueKey('remote-link-renew')), findsOneWidget);
  });

  testWidgets('filmed, neither the name nor the address can be read', (tester) async {
    for (final page in [const RemoteLinkSection(workspaceId: 'ws', party: _party), _needsYou()]) {
      await _pump(tester, page, links: [_moved()], filmed: true);
      expect(find.textContaining('is now at'), findsOneWidget);
      expect(find.textContaining('erkhof'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('German with large text fits ${size.width}', (tester) async {
      final page = Column(children: [
        const RemoteLinkSection(workspaceId: 'ws', party: _party),
        const RemotePurchasePart(workspaceId: 'ws', order: _draft),
        _needsYou(),
      ]);
      for (final link in [_moved(), _withoutKeys]) {
        await _pump(tester, page, links: [link], size: size, locale: const Locale('de'), textScale: 2);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }
}
