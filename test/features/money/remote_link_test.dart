// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business on another server, on the supplier or the customer it is here: one button asks where the business is; an
// invitation is shown once and copied only on request; an invitation received is opened, looked at and agreed to; the
// inviting side agrees to what is shown and nothing else; the connection is paused, resumed, renewed and ended.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_remote_links.dart';
import 'package:deskilo/core/demo/data/instance_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/money/data/supabase_remote_link_repository.dart';
import 'package:deskilo/features/money/domain/party_link.dart' show PartyLinkKind;
import 'package:deskilo/features/money/domain/remote_link.dart';
import 'package:deskilo/features/money/presentation/other_server/agree_remote_link_task.dart';
import 'package:deskilo/features/money/presentation/other_server/connect_business.dart';
import 'package:deskilo/features/money/presentation/other_server/open_remote_invitation_task.dart';
import 'package:deskilo/features/money/presentation/other_server/remote_invitation_task.dart';
import 'package:deskilo/features/money/presentation/other_server/remote_link_section.dart';
import 'package:deskilo/features/money/presentation/widgets/party_link_card.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/instance_responsibles.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonShapeException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException, PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _l10n = AppLocalizationsEn();
const _party = (side: RemoteSide.buyer, id: 'supplier-1');
const _werkhof = OtherBusiness(server: 'https://werkhof.example', name: 'Werkhof', country: 'DE', taxNumber: 'DE811907980');
final _text = 'deskilo://connect?server=werkhof.example&link=00000000-0000-4000-8000-000000000001#${'0a' * 32}';

/// A connection of the supplier in [state].
RemoteLink _link(RemoteLinkState state, {OtherBusiness business = _werkhof, String? seen, RemoteRenewal? renewal, RemoteLinkTrouble? attention}) =>
    RemoteLink(id: 'link-1', side: _party.side, partyId: _party.id, state: state, business: business, seen: seen,
        renewal: renewal, attention: attention);

/// The in-memory server with [links].
FakeRemoteLinks _server([List<RemoteLink> links = const []]) =>
    FakeRemoteLinks(now: () => DateTime.utc(2026, 12), links: links);

/// Shows the button and the part of the page for the supplier.
Future<void> _pump(WidgetTester tester, FakeRemoteLinks server, {Size size = const Size(390, 844), double textScale = 1,
    bool on = true, FakeInstanceRepository? instance, VoidCallback? onHere, Widget? page}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: page ?? Column(children: [
          ConnectBusinessButton(key: const ValueKey('connect'), workspaceId: 'ws', party: _party, linkedHere: false,
              onHere: onHere ?? () {}),
          const RemoteLinkSection(workspaceId: 'ws', party: _party),
        ]),
      ),
    ),
    size: size,
    overrides: [
      ...standardTestOverrides(remoteLinks: server, instance: instance),
      supplierRepositoryProvider.overrideWithValue(FakeSupplierRepository()),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      enabledFeaturesSyncProvider.overrideWithValue({if (on) WorkspaceFeature.businessesOnOtherServers}),
    ],
  );
  await tester.pumpAndSettle();
}

/// Presses [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Whether the page that is open leads to the section [anchor] of the guide.
void _leadsTo(String anchor) => expect(
  find.byWidgetPredicate((widget) => widget is HelpDot && widget.anchor == anchor),
  findsOneWidget,
  reason: 'the help symbol of this page leads to $anchor',
);

/// Goes to the page that opens an invitation and shows the business behind [text].
Future<void> _show(WidgetTester tester, String text) async {
  if (find.byKey(const ValueKey('remote-invitation-field')).evaluate().isEmpty) {
    await _tap(tester, 'connect');
    await _tap(tester, 'connect-business-open');
  }
  await tester.enterText(find.byKey(const ValueKey('remote-invitation-field')), text);
  await _tap(tester, 'remote-invitation-show');
}

void main() {
  for (final (size, scale) in const [(Size(390, 844), 1.0), (Size(768, 1024), 1.0), (Size(1440, 900), 1.0), (Size(390, 844), 2.0)]) {
    testWidgets('an invitation is made, copied on request and shown once at ${size.width.round()} px, text $scale', (tester) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final server = _server();
      await _pump(tester, server, size: size, textScale: scale);
      await _tap(tester, 'connect');
      await _tap(tester, 'connect-business-invite');
      _leadsTo(MoneyHelpAnchor.moneyOtherServerInvite);
      await _tap(tester, 'remote-invitation-make');
      expect(find.byKey(const ValueKey('remote-invitation-code')), findsOneWidget);
      expect(copied, isEmpty);
      await _tap(tester, 'remote-invitation-copy');
      expect(isRemoteInvitation(copied.single), isTrue);
      await _tap(tester, 'remote-invitation-close');
      expect(find.textContaining('deskilo://'), findsNothing);
      expect(find.byKey(const ValueKey('remote-invitation-open')), findsOneWidget);
      await _tap(tester, 'remote-invitation-withdraw');
      expect(server.invitations, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an invitation is opened, looked at and agreed to at ${size.width.round()} px, text $scale', (tester) async {
      final server = _server();
      await _pump(tester, server, size: size, textScale: scale);
      await _show(tester, 'https://example.org');
      _leadsTo(MoneyHelpAnchor.moneyOtherServerOpen);
      expect(find.text(_l10n.refusalOtherServerInvitation), findsOneWidget);
      await _show(tester, _text);
      expect(find.text(_l10n.otherServerFrom('werkhof.example')), findsOneWidget);
      expect(find.text(_l10n.otherServerCheck), findsOneWidget);
      expect(find.textContaining(_l10n.countryNameDE, findRichText: true), findsOneWidget, reason: 'the country by its name');
      await _tap(tester, 'remote-invitation-agree');
      expect(server.links.single.partyId, _party.id);
      expect(find.text(_l10n.otherServerWaitingThem), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the card of a connected supplier does not say that it is linked to no business', (tester) async {
    const card = PartyLinkCard(workspaceId: 'ws', kind: PartyLinkKind.supplier, subjectId: 'supplier-1', subjectName: 'Werkhof');
    await _pump(tester, _server([_link(RemoteLinkState.active)]), page: card);
    expect(find.text(_l10n.otherServerActive), findsOneWidget);
    expect(find.text(_l10n.billingCustomerLinkNone), findsNothing);
    await _pump(tester, _server([_link(RemoteLinkState.ended)]), page: card);
    expect(find.text(_l10n.billingCustomerLinkNone), findsOneWidget, reason: 'a connection that ended is none');
  });

  testWidgets('without the function the way is the one on this server', (tester) async {
    var here = 0;
    await _pump(tester, _server(), on: false, onHere: () => here++);
    await _tap(tester, 'connect');
    expect(here, 1);
    expect(find.text(_l10n.otherServerConnectAction), findsNothing);
  });

  testWidgets('the operator reads what is missing', (tester) async {
    final server = _server()..available = false;
    await _pump(tester, server, instance: FakeInstanceRepository(state: const InstanceResponsibles(you: InstanceRole.owner))..linked = const LinkedServers());
    await _tap(tester, 'connect');
    expect(find.text(_l10n.otherServerNoAddress), findsOneWidget);
    expect(find.byKey(const ValueKey('connect-business-invite')), findsNothing);
  });

  testWidgets('who is no admin sees the business and reads who can agree', (tester) async {
    await _pump(tester, _server()..mayAgree = false);
    await _show(tester, _text);
    expect(find.text(_l10n.otherServerOnlyAdmin), findsOneWidget);
    expect(find.byKey(const ValueKey('remote-invitation-agree')), findsNothing);
  });

  testWidgets('an invitation of a business that wants to buy does not fit a supplier', (tester) async {
    await _pump(tester, _server()..partnerSide = RemoteSide.buyer);
    await _show(tester, _text);
    expect(find.text(_l10n.otherServerWantsCustomer), findsOneWidget);
    expect(find.byKey(const ValueKey('remote-invitation-agree')), findsNothing);
  });

  testWidgets('what changed since it was shown is named, and agreeing counts for the new card', (tester) async {
    final server = _server([_link(RemoteLinkState.waitingUs, seen: 'first')]);
    await _pump(tester, server);
    await _tap(tester, 'remote-link-look');
    const renamed = OtherBusiness(server: 'https://werkhof.example', name: 'Werkhof Neu', country: 'DE', taxNumber: 'DE811907980');
    server.links[0] = _link(RemoteLinkState.waitingUs, business: renamed, seen: 'second');
    await _tap(tester, 'remote-link-agree');
    expect(find.text(_l10n.refusalOtherServerCardChanged), findsOneWidget);
    expect(find.text(_l10n.otherServerChanged(_l10n.suppliersFieldName)), findsOneWidget);
    expect(find.textContaining('Werkhof Neu', findRichText: true), findsWidgets);
    expect(server.links.single.state, RemoteLinkState.waitingUs);
    await _tap(tester, 'remote-link-agree');
    expect(server.links.single.state, RemoteLinkState.active);
  });

  testWidgets('new keys from another server show the old address above the new one', (tester) async {
    const moved = OtherBusiness(server: 'https://neu.example', name: 'Werkhof', country: 'DE', taxNumber: 'DE811907980');
    const renewal = RemoteRenewal(waitsForUs: true, serverChanged: true, seen: 'renewed', business: moved);
    final server = _server([_link(RemoteLinkState.active, renewal: renewal)]);
    await _pump(tester, server);
    expect(find.text(_l10n.otherServerRenewUs), findsOneWidget);
    await _tap(tester, 'remote-link-look');
    _leadsTo(MoneyHelpAnchor.moneyOtherServerAgree);
    final old = tester.getTopLeft(find.text(_l10n.otherServerOldAddress('https://werkhof.example')));
    expect(tester.getTopLeft(find.text(_l10n.otherServerNewAddress('https://neu.example'))).dy, greaterThan(old.dy));
    await _tap(tester, 'remote-link-agree');
    expect(server.links.single.business.server, 'https://neu.example');
  });

  testWidgets('a connection is paused, resumed after a refusal, given new keys and ended', (tester) async {
    final server = _server([_link(RemoteLinkState.active, attention: RemoteLinkTrouble.undelivered)]);
    await _pump(tester, server);
    expect(find.text(_l10n.otherServerConnectAction), findsNothing);
    expect(find.text(_l10n.otherServerNotArrivedSilent), findsOneWidget);
    await _tap(tester, 'remote-link-pause');
    expect(find.text(_l10n.otherServerPausedUs), findsOneWidget);
    server.refuseNext = FakeRemoteLinks.refusal(DkCode.dkr12);
    await _tap(tester, 'remote-link-resume');
    expect(find.text(_l10n.refusalOtherServerLinkState), findsOneWidget);
    await _tap(tester, 'remote-link-resume');
    expect(find.text(_l10n.otherServerActive), findsOneWidget);
    expect(find.text(_l10n.refusalOtherServerLinkState), findsNothing);
    await _tap(tester, 'remote-link-renew');
    await _tap(tester, 'remote-invitation-make');
    expect(server.invitations.single.renews, isTrue);
    await _tap(tester, 'remote-invitation-close');
    await _tap(tester, 'remote-link-end');
    expect(find.text(_l10n.otherServerEndAsk('Werkhof')), findsOneWidget);
    await _tap(tester, 'remote-link-end-confirm');
    expect(find.text(_l10n.otherServerEnded), findsOneWidget);
    expect(find.byKey(const ValueKey('remote-link-pause')), findsNothing);
  });

  testWidgets('a connection can still be ended after the function was switched off', (tester) async {
    final server = _server([_link(RemoteLinkState.active)]);
    await _pump(tester, server, on: false);
    expect(find.byKey(const ValueKey('remote-link-renew')), findsNothing);
    await _tap(tester, 'remote-link-end');
    await _tap(tester, 'remote-link-end-confirm');
    expect(server.links.single.state, RemoteLinkState.ended);
  });

  testWidgets('without a record the person chooses the supplier the business is', (tester) async {
    final server = _server();
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showOpenRemoteInvitation(context, workspaceId: 'ws'),
          child: const Text('open'),
        ),
      ),
      overrides: standardTestOverrides(remoteLinks: server),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await _show(tester, _text);
    await _tap(tester, 'remote-invitation-agree');
    expect(find.text(_l10n.otherServerPickMissing), findsOneWidget);
    expect(server.links, isEmpty);
    expect(find.byKey(const ValueKey('remote-invitation-new-party')), findsOneWidget);
  });

  test('the answers of the server are read, and a state nobody knows is refused', () {
    RemoteLinks read(String state) => RemoteLinks.fromJson({
      'available': true, 'may_agree': false, 'invitations': const <Object?>[],
      'links': [
        {'link_id': 'l', 'side': 'buyer', 'party_id': 'p', 'state': state, 'server': 'https://a.example', 'name': 'A',
          'environment': 'test'},
      ],
    });
    final one = read('waiting_them').links.single;
    expect((one.state, one.business.isTest), (RemoteLinkState.waitingThem, true));
    expect(() => read('merged'), throwsA(isA<JsonShapeException>()));
    // the other business sells, so this one buys
    expect(OpenedInvitation.fromJson(const {'side': 'seller', 'server': 'https://a.example', 'name': 'A'}).side, RemoteSide.buyer);
  });

  test('a refusal of the server function keeps its code, another failure stays what it was', () {
    const refused = FunctionException(status: 409, details: {'error': 'invitation_used', 'code': DkCode.dkr07});
    expect(SupabaseRemoteLinkRepository.refusalOf(refused), isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkr07));
    const lost = FunctionException(status: 502, details: 'bad gateway');
    expect(SupabaseRemoteLinkRepository.refusalOf(lost), same(lost));
  });

  test('only a whole invitation is taken for one', () {
    expect(isRemoteInvitation(_text), isTrue);
    expect(isRemoteInvitation(_text.substring(0, 90)), isFalse);
    expect(remoteInvitationLink(_text), '00000000-0000-4000-8000-000000000001');
  });

  group('an invitation opened without a supplier or a customer first', () {
    const entry = OpenInvitationEntry(workspaceId: 'ws');

    /// A form field that holds [text].
    Finder filled(String text) => find.byWidgetPredicate((w) => w is EditableText && w.controller.text == text);

    for (final side in RemoteSide.values) {
      testWidgets('the ${side.name} behind it is made with the form that is there, filled in from the card', (tester) async {
        final server = _server()..partnerSide = side;
        await _pump(tester, server, size: const Size(768, 1024), page: entry);
        await _tap(tester, 'customer-links-open-invitation');
        await _show(tester, _text);
        await _tap(tester, 'remote-invitation-new-party');
        expect(filled(server.partner.name!), findsOneWidget);
        expect(filled(server.partner.taxNumber!), findsOneWidget);
      });
    }

    testWidgets('is not offered where no other server can be reached, nor with the function off', (tester) async {
      await _pump(tester, _server()..available = false, page: entry);
      expect(find.byKey(const ValueKey('customer-links-open-invitation')), findsNothing);
      await _pump(tester, _server(), on: false, page: entry);
      expect(find.byKey(const ValueKey('customer-links-open-invitation')), findsNothing);
    });
  });

  group('the pages, each opened by itself', () {
    /// A page with one button that does [act].
    Widget button(void Function(BuildContext context) act) => Builder(
      builder: (context) => TextButton(key: const ValueKey('go'), onPressed: () => act(context), child: const Text('x')),
    );

    testWidgets('the question where the other business is leads nowhere when it is left', (tester) async {
      var here = 0;
      await _pump(tester, _server(), onHere: () => here++);
      await _tap(tester, 'connect');
      expect(find.byType(ConnectBusinessQuestion), findsOneWidget);
      _leadsTo(MoneyHelpAnchor.moneyOtherServer);
      await _tap(tester, 'connect-business-close');
      expect((find.byType(ConnectBusinessQuestion).evaluate().length, here), (0, 0));
    });

    testWidgets('who is no admin sees the card and cannot agree', (tester) async {
      final server = _server([_link(RemoteLinkState.waitingUs, seen: 'first')]);
      await _pump(tester, server, page: button((context) => unawaited(
        showAgreeRemoteLink(context, workspaceId: 'ws', link: server.links.single, mayAgree: false),
      )));
      await _tap(tester, 'go');
      expect(find.byKey(const ValueKey('remote-link-only-admin')), findsOneWidget);
      expect(find.byKey(const ValueKey('remote-link-agree')), findsNothing);
    });

    testWidgets('an invitation that is refused is not shown, and the next try makes one', (tester) async {
      final server = _server()..refuseNext = FakeRemoteLinks.refusal(DkCode.dkr11);
      await _pump(tester, server, page: button((context) => unawaited(
        showRemoteInvitation(context, workspaceId: 'ws', hint: 'hint',
            make: (commands, requestId) => commands.invite('ws', _party.side, _party.id, requestId)),
      )));
      await _tap(tester, 'go');
      await _tap(tester, 'remote-invitation-make');
      expect(find.byKey(const ValueKey('remote-invitation-problem')), findsOneWidget);
      expect(find.byKey(const ValueKey('remote-invitation-text')), findsNothing);
      await _tap(tester, 'remote-invitation-make');
      expect(find.byKey(const ValueKey('remote-invitation-text')), findsOneWidget);
    });

    testWidgets('the camera page gives nothing when it is closed', (tester) async {
      final read = <String?>[];
      await _pump(tester, _server(), page: button((context) async => read.add(await scanRemoteInvitation(context))));
      await _tap(tester, 'go');
      await _tap(tester, 'remote-invitation-scan-close');
      expect(read, [null]);
    });

    testWidgets('ending is asked first, and leaving the question ends nothing', (tester) async {
      final sure = <bool>[];
      await _pump(tester, _server(), page: button(
        (context) async => sure.add(await showEndRemoteLink(context, _link(RemoteLinkState.active))),
      ));
      await _tap(tester, 'go');
      await _tap(tester, 'remote-link-end-cancel');
      expect(sure, [false]);
    });
  });
}
