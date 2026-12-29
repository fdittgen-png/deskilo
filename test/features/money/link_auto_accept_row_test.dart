// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The switch at a confirmed link: what the linked business sends about orders is taken over by itself. It stands where a
// supplier's link and where a customer's link is managed, for whoever writes the orders of that side.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart' show BillingPartyLink;
import 'package:deskilo/features/money/domain/counterpart.dart';
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_party_link_dialog.dart';
import 'package:deskilo/features/money/presentation/widgets/link_auto_accept_row.dart';
import 'package:deskilo/features/money/presentation/widgets/party_link_card.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/counterpart_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = lookupAppLocalizations(const Locale('en'));

const _phone = Size(390, 844), _desk = Size(1440, 900);

/// Which link is managed.
enum _Place { supplier, teacher, customer }

/// A server that keeps the setting of one link with the requests that changed it. It loses its first answer where
/// [loses] is set, and refuses with [refusal].
class _Server implements CounterpartRepository {
  _Server({this.auto, this.loses = false});

  LinkAutoAccept? auto;
  final bool loses;
  PostgrestException? refusal;

  /// The limits that were sent, in order.
  final List<LinkAutoLimit> limits = [];

  @override
  Future<void> setAutoLimit(String workspaceId, String linkId, LinkAutoLimit limit, {required String requestId}) async {
    limits.add(limit);
    if (refusal case final refused?) throw refused;
    auto = LinkAutoAccept(since: auto!.since, by: auto!.by, limit: limit);
  }

  @override
  Future<void> confirmAutoLimit(String workspaceId, String linkId, {required String requestId}) async {
    if (refusal case final refused?) throw refused;
    auto = LinkAutoAccept(since: auto!.since, by: auto!.by, limit: auto!.limit);
  }

  /// What was asked, in order.
  final List<({String link, bool on, String request})> asked = [];

  @override
  Future<LinkAutoAccept?> setAutoAccept(String workspaceId, String linkId, {required bool on, required String requestId}) async {
    asked.add((link: linkId, on: on, request: requestId));
    if (refusal case final refused?) throw refused;
    if (loses && asked.length == 1) throw Exception('Connection closed before full header was received');
    return auto = on ? LinkAutoAccept(since: DateTime(2026, 12, 26), by: 'Nora Vidal') : null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Lets what was started arrive.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The part of the page with [key].
Finder _key(String key) => find.byKey(ValueKey(key));

final _row = _key('link-auto-accept');

/// Opens the task that manages the link at [place], as somebody with the rights [may].
Future<void> _open(
  WidgetTester tester,
  _Server server, {
  _Place place = _Place.supplier,
  Size size = _phone,
  BillingPartyLinkState state = BillingPartyLinkState.confirmed,
  bool exchanges = true,
  bool filming = false,
  Set<WorkspacePermission> may = const {WorkspacePermission.managePurchases, WorkspacePermission.issueInvoices},
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox.shrink());
  final asked = DateTime(2026, 12, 20);
  await pumpApp(
    tester,
    Scaffold(
      key: UniqueKey(),
      body: place == _Place.customer
          ? Builder(
              builder: (context) => TextButton(
                key: const ValueKey('party-link-open'),
                onPressed: () => showBillingPartyLinkDialog(
                  context,
                  workspaceId: 'ws',
                  customer: const BillingParty(
                    subjectId: 'party',
                    revision: 1,
                    capacity: 'business',
                    draft: BillingPartyDraft(company: 'Lindner Beratung', countryCode: 'DE'),
                  ),
                ),
                child: const Text('open'),
              ),
            )
          : PartyLinkCard(
              workspaceId: 'ws',
              kind: place == _Place.teacher ? PartyLinkKind.teacher : PartyLinkKind.supplier,
              subjectId: 'party',
              subjectName: 'Boismont',
            ),
    ),
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesProvider.overrideWith(
        (ref) async => {
          WorkspaceFeature.purchases,
          WorkspaceFeature.salesOrders,
          WorkspaceFeature.billingCustomers,
          if (exchanges) WorkspaceFeature.interWorkspaceOrders,
        },
      ),
      recordingPrivacyProvider.overrideWithValue(filming),
      counterpartRepositoryProvider.overrideWithValue(server),
      partyLinksProvider.overrideWith(
        (ref, key) async => [
          PartyLink(
            id: 'link',
            kind: key.$2,
            subjectId: 'party',
            targetWorkspaceId: 'other',
            state: state,
            requestedAt: asked,
            business: 'Boismont',
            autoAccept: server.auto,
          ),
        ],
      ),
      billingPartyLinksProvider.overrideWith(
        (ref, workspaceId) async => [
          BillingPartyLink(
            id: 'link',
            subjectId: 'party',
            targetWorkspaceId: 'other',
            state: state,
            requestedAt: asked,
            business: 'Boismont',
            autoAccept: server.auto,
          ),
        ],
      ),
      myPermissionsProvider.overrideWithValue(may),
    ],
  );
  await _settle(tester);
  await tester.tap(_key('party-link-open'));
  await _settle(tester);
}

/// Presses the switch and lets the answer arrive.
Future<void> _press(WidgetTester tester) async {
  final control = find.descendant(of: _row, matching: find.byType(Switch));
  await tester.ensureVisible(control);
  await tester.pump();
  await tester.tap(control);
  await _settle(tester);
}

/// Whether the switch stands on.
bool _isOn(WidgetTester tester) => tester.widget<Switch>(find.descendant(of: _row, matching: find.byType(Switch))).value;

/// The row with [words] in it.
Finder _says(String words) => find.descendant(of: _row, matching: find.textContaining(words));

void main() {
  for (final size in [_phone, _desk]) {
    for (final place in [_Place.supplier, _Place.customer]) {
      testWidgets('it goes on and off at the link of a ${place.name} at ${size.width}', (tester) async {
        final server = _Server();
        await _open(tester, server, place: place, size: size);
        expect(_isOn(tester), isFalse);
        expect(_says('Off at first'), findsOneWidget);
        expect(_says('A quote always waits for a person'), findsOneWidget);
        await _press(tester);
        expect(_isOn(tester), isTrue);
        expect(_says('switched on by Nora Vidal'), findsOneWidget, reason: 'the link was read again');
        await _press(tester);
        expect(_isOn(tester), isFalse);
        expect(_says('Nora Vidal'), findsNothing);
        expect([for (final a in server.asked) (a.link, a.on)], [('link', true), ('link', false)]);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final place in [_Place.supplier, _Place.customer]) {
    testWidgets('its help symbol at the link of a ${place.name} opens its own section of the guide', (tester) async {
      await _open(tester, _Server(), place: place);
      final help = find.descendant(of: find.byType(LinkAutoAcceptRow), matching: find.byType(HelpDot));
      expect(tester.widget<HelpDot>(help).anchor, 'user.money.orders.automatic');
    });
  }

  testWidgets('it stands at a confirmed link only, never at a teacher\'s, and for whoever writes these orders', (tester) async {
    await _open(tester, _Server(), place: _Place.teacher);
    expect(_key('party-link-end'), findsOneWidget);
    expect(_row, findsNothing);
    for (final (place, needs, other) in [
      (_Place.supplier, WorkspacePermission.managePurchases, WorkspacePermission.issueInvoices),
      (_Place.customer, WorkspacePermission.issueInvoices, WorkspacePermission.managePurchases),
    ]) {
      await _open(tester, _Server(), place: place, may: {needs});
      expect(_row, findsOneWidget, reason: place.name);
      await _open(tester, _Server(), place: place, may: {other});
      expect(_row, findsNothing, reason: '${place.name} without the right');
      await _open(tester, _Server(), place: place, state: BillingPartyLinkState.requested);
      expect(_row, findsNothing, reason: '${place.name} not confirmed');
    }
  });

  testWidgets('with linked orders off it shows only while it is on, and goes off', (tester) async {
    await _open(tester, _Server(), exchanges: false);
    expect(_row, findsNothing);
    final server = _Server(auto: LinkAutoAccept(since: DateTime(2026, 12, 24)));
    await _open(tester, server, exchanges: false);
    expect(_isOn(tester), isTrue);
    expect(_says('nothing is taken over now'), findsOneWidget);
    expect(_says('switched on by'), findsNothing, reason: 'nobody of that name is left');
    await _press(tester);
    expect(server.asked.single.on, isFalse);
    expect(_row, findsNothing);
  });

  /// Opens the form of the limit, types [percent] and [amount] and saves.
  Future<void> limitTo(WidgetTester tester, String percent, String amount) async {
    await tester.ensureVisible(_key('link-limit-set'));
    await tester.tap(_key('link-limit-set'));
    await _settle(tester);
    await tester.enterText(_key('link-limit-percent'), percent);
    await tester.enterText(_key('link-limit-amount'), amount);
    await tester.tap(_key('link-limit-save'));
    await _settle(tester);
  }

  for (final (percent, amount, limit) in [
    ('2.5', '', const LinkAutoLimit(percentTenths: 25)),
    ('', '50', const LinkAutoLimit(cents: 5000)),
    ('5', '50.25', const LinkAutoLimit(percentTenths: 50, cents: 5025)),
    ('', '', const LinkAutoLimit()),
  ]) {
    testWidgets('the limit "$percent" percent and "$amount" is saved and said below the switch', (tester) async {
      final server = _Server(auto: LinkAutoAccept(since: DateTime(2026, 12, 26), limit: const LinkAutoLimit(percentTenths: 70)));
      await _open(tester, server);
      await limitTo(tester, percent, amount);
      expect((server.limits.single.percentTenths, server.limits.single.cents), (limit.percentTenths, limit.cents));
      expect(_key('link-limit-save'), findsNothing);
      expect(tester.widget<Text>(_key('link-limit')).data, limit.isEmpty ? _en.linkAutoLimitNone : isNot(contains('7%')));
    });
  }

  testWidgets('a percent that is none is said at its field and nothing is sent', (tester) async {
    final server = _Server(auto: LinkAutoAccept(since: DateTime(2026, 12, 26)));
    await _open(tester, server);
    await limitTo(tester, '2.55', '');
    expect(find.text(_en.linkAutoLimitPercentWrong), findsWidgets);
    expect(server.limits, isEmpty);
  });

  testWidgets('a limit the server refuses is said and the form stays', (tester) async {
    final server = _Server(auto: LinkAutoAccept(since: DateTime(2026, 12, 26)))
      ..refusal = const PostgrestException(message: 'no', code: DkCode.dkq22, details: 'no_link');
    await _open(tester, server);
    await limitTo(tester, '5', '');
    expect(find.text(_en.linkedOrderRefusedNoLink), findsOneWidget);
    expect(_key('link-limit-save'), findsOneWidget);
  });

  testWidgets('the notice of a link of before stays until it is confirmed', (tester) async {
    final server = _Server(
      auto: LinkAutoAccept(since: DateTime(2026, 12, 26), limit: const LinkAutoLimit(percentTenths: 0), notice: true),
    )..refusal = const PostgrestException(message: 'no', code: DkCode.dkn01);
    await _open(tester, server);
    await tester.ensureVisible(_key('link-limit-seen'));
    await tester.tap(_key('link-limit-seen'));
    await _settle(tester);
    expect(_key('link-limit-notice'), findsOneWidget);
    expect(_key('link-limit-seen-refused'), findsOneWidget, reason: 'why it is refused stands at the button');
    server.refusal = null;
    await tester.tap(_key('link-limit-seen'));
    await _settle(tester);
    expect((_key('link-limit-notice').evaluate().length, _key('link-limit-seen').evaluate().length), (0, 0));
    expect(server.auto?.limit.percentTenths, 0, reason: 'the limit stays');
  });

  testWidgets('a refusal is said and the switch goes back', (tester) async {
    final server = _Server()..refusal = const PostgrestException(message: 'no', code: DkCode.dkq22, details: 'no_link');
    await _open(tester, server);
    await _press(tester);
    expect(_isOn(tester), isFalse);
    expect(find.text(_en.linkedOrderRefusedNoLink), findsOneWidget);
  });

  testWidgets('after a lost answer the same request goes again', (tester) async {
    final server = _Server(loses: true);
    await _open(tester, server);
    await _press(tester);
    expect(find.text(_en.counterpartUnreached), findsOneWidget);
    expect(_isOn(tester), isFalse);
    await _press(tester);
    expect(_isOn(tester), isTrue);
    expect(server.asked, hasLength(2));
    expect(server.asked.first.request, server.asked.last.request);
  });

  testWidgets('while the app is filmed neither the business nor the person is named', (tester) async {
    await _open(tester, _Server(auto: LinkAutoAccept(since: DateTime(2026, 12, 24), by: 'Nora Vidal')), filming: true);
    expect(_row, findsOneWidget);
    expect(_says('Boismont'), findsNothing);
    expect(_says('Nora Vidal'), findsNothing);
  });
}
