// SPDX-License-Identifier: AGPL-3.0-or-later
//
// My places beyond the person's own groups. The houses of an organisation stand first, under its name and in its order,
// each with its country and currency; nothing is carried into or out of them, the organisation's overview is one tap away,
// and its other houses can be asked for. The places on linked servers stand under their server's name and are entered there.
// Every place says the person's role and how much waits, and can be left from its menu.
import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/core/demo/data/fake_organisation_repository.dart';
import 'package:deskilo/core/storage/space_prefs_store.dart';
import 'package:deskilo/features/me/application/linked_places.dart';
import 'package:deskilo/features/me/application/organisation_places.dart';
import 'package:deskilo/features/me/application/personal_spaces_view.dart';
import 'package:deskilo/features/me/domain/my_spaces.dart';
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/me/providers/space_attention_provider.dart';
import 'package:deskilo/features/workspace/domain/organisation.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'me_app.dart';

const _home = '0ea54888-a3d7-441f-a025-ee4576cf2fa9';
const _one = '00000000-0000-4000-8000-00002554c001';
const _two = '00000000-0000-4000-8000-00002554c002';
const _server = 'https://coworkonti.example';
const _down = 'https://down.example';

Finder _key(String key) => find.byKey(ValueKey(key));

ConnectedInstallation _linked(String url) => ConnectedInstallation(
  endpoint: BackendEndpoint(url, 'sb_publishable_other'),
  account: 'remote-user',
  installationId: 'inst-$url',
);

Map<String, Object?> _ref(String workspace, String label, {String status = 'active'}) => {
  'network_id': '$_home:$workspace',
  'hosted_here': true,
  'label': label,
  'status': status,
  'freshness': 'local',
  'is_default': false,
  'is_favorite': false,
  'audience_fields': <String>[],
};

PersonalWorkspaceRefs _refs(List<Map<String, Object?>> refs) =>
    PersonalWorkspaceRefs.fromJson({
      'home': {'installation_id': _home},
      'refs': refs,
    });

/// ws-1, which the person owns, and ws-2, where they are a member, both real businesses of this server.
FakeWorkspaceRepository _realOnes() {
  final repo = twoSpaces(serverDefault: null);
  repo.workspaces[0] = repo.workspaces[0].copyWith(networkId: '$_home:$_one', environment: 'prod');
  repo.workspaces[1] = repo.workspaces[1].copyWith(networkId: '$_home:$_two', environment: 'prod');
  return repo;
}

FakeMeRepository _me() => FakeMeRepository()
  ..workspaceRefs = _refs([_ref(_one, 'Pézenas'), _ref(_two, 'Second Space')]);

OrganisationHouse _house(String id, String name, String country, String currency) => OrganisationHouse(
  workspaceId: id,
  name: name,
  countryCode: country,
  currencyCode: currency,
  role: HouseRole.member,
);

/// An organisation of [houses], the first one its head.
Organisation _organisation(List<OrganisationHouse> houses) =>
    Organisation(id: 'org', name: 'Atelier', headWorkspaceId: houses.first.workspaceId, houses: houses);

const _milan = JoinableHouse(
  organisationId: 'org',
  organisationName: 'Atelier',
  workspaceId: 'milan',
  name: 'Navigli',
  countryCode: 'IT',
  currencyCode: 'EUR',
);

Future<void> _open(
  WidgetTester tester, {
  FakeWorkspaceRepository? workspace,
  FakeMeRepository? me,
  FakeOrganisationRepository? organisations,
  FakeLinkedMeRepository? linked,
  List<ConnectedInstallation> sources = const [],
  List<Override> also = const [],
  Size size = const Size(800, 1600),
  String to = '/me/spaces',
}) async {
  final router = await pumpMeApp(
    tester,
    workspace: workspace ?? _realOnes(),
    me: me ?? _me(),
    linkedMe: linked,
    connectedSources: sources,
    organisations: organisations,
    size: size,
    extraOverrides: [personalShellEnabledProvider.overrideWithValue(true), ...also],
  );
  await goTo(tester, router, to);
}

/// Opens the menu of the place with [id].
Future<void> _menuOf(WidgetTester tester, String id) async {
  final more = find.descendant(of: _key('my-space-$_home:$id'), matching: find.byIcon(Icons.more_horiz_rounded));
  await tester.ensureVisible(more);
  await tester.tap(more);
  await tester.pumpAndSettle();
}

void main() {
  group('apart by organisation', () {
    PersonalSpaceRow row(String id, {String? test}) => PersonalSpaceRow(
      key: id,
      sides: [
        for (final side in [id, ?test])
          PersonalSpaceEntry(
            ref: PersonalWorkspaceRef(
              networkId: '$_home:$side',
              hostedHere: true,
              freshness: RefFreshness.local,
              label: side,
              status: RefStatus.active,
            ),
            local: Workspace(
              id: side,
              name: side,
              countryCode: 'FR',
              currencyCode: 'EUR',
              timezone: 'Europe/Paris',
              inviteCode: 'X',
            ),
          ),
      ],
    );

    test('the head stands first and then its houses by country, and what is of no house stays', () {
      final (:organisations, :rest) = placesByOrganisation(
        [row('zh'), row('ber'), row('head'), row('ldn')],
        [
          _organisation([
            _house('head', 'Atelier', 'FR', 'EUR'),
            _house('ldn', 'London', 'GB', 'GBP'),
            _house('zh', 'Zürich', 'CH', 'CHF'),
          ]),
        ],
      );
      expect([for (final r in organisations.single.houses) r.key], ['head', 'zh', 'ldn']);
      expect([for (final r in rest) r.key], ['ber']);
      expect(organisationGroupId(organisations.single.organisation), 'organisation:org');
    });

    test('a business and its test side, two houses to the server, are one place', () {
      final (:organisations, :rest) = placesByOrganisation(
        [row('head', test: 'head-test')],
        [
          _organisation([_house('head', 'Atelier', 'FR', 'EUR'), _house('head-test', 'Atelier', 'FR', 'EUR')]),
        ],
      );
      expect(organisations.single.houses, hasLength(1));
      expect(rest, isEmpty);
    });

    test('a house the person has asked to join stands last in its organisation', () {
      final (:organisations, :rest) = placesByOrganisation(
        [row('milan'), row('head'), row('other')],
        [
          _organisation([_house('head', 'Atelier', 'FR', 'EUR')]),
        ],
        joinable: [_milan.askedNow()],
      );
      expect([for (final r in organisations.single.houses) r.key], ['head', 'milan']);
      expect([for (final r in rest) r.key], ['other']);
    });

    test('an organisation none of whose houses is shown has no group', () {
      final (:organisations, :rest) = placesByOrganisation(
        [row('ber')],
        [
          _organisation([_house('head', 'Atelier', 'FR', 'EUR')]),
        ],
      );
      expect(organisations, isEmpty);
      expect(rest, hasLength(1));
    });
  });

  group('narrowed on linked servers', () {
    const servers = [
      LinkedServerSpaces(
        source: _server,
        key: 'k',
        spaces: [
          LinkedSpace(id: 'a', name: 'Atelier'),
          LinkedSpace(id: 'b', name: 'Bakery', standing: MySpaceStanding.pending),
        ],
      ),
      LinkedServerSpaces(source: _down, key: 'k', unavailable: true),
    ];
    List<String> ids(List<LinkedServerSpaces> of) => [for (final s in of) for (final p in s.spaces) p.id];

    test('by the words typed and by the view', () {
      expect(ids(linkedPlaces(servers)), ['a', 'b']);
      expect(ids(linkedPlaces(servers, query: ' bak ')), ['b']);
      expect(ids(linkedPlaces(servers, filter: PersonalSpaceFilter.active)), ['a']);
      expect(ids(linkedPlaces(servers, filter: PersonalSpaceFilter.requests)), ['b']);
      expect(ids(linkedPlaces(servers, filter: PersonalSpaceFilter.history)), isEmpty);
    });

    test('a server that did not answer stays: what it holds is not known', () {
      expect([for (final s in linkedPlaces(servers, query: 'nothing')) s.source], [_down]);
    });
  });

  group('the houses of an organisation', () {
    FakeOrganisationRepository organisations() => FakeOrganisationRepository(
      organisations: [
        _organisation([_house('ws-2', 'Second Space', 'DE', 'EUR'), _house('elsewhere', 'Not mine', 'IT', 'EUR')]),
      ],
      joinable: [_milan],
    );

    testWidgets('stand under its name before the other places, each with its country and currency', (tester) async {
      await _open(tester, organisations: organisations());
      final group = _key('me-places-group-organisation:org');
      expect(find.descendant(of: group, matching: find.text('Atelier')), findsOneWidget);
      expect(find.descendant(of: group, matching: find.text('Germany · EUR')), findsOneWidget);
      expect(find.descendant(of: group, matching: _key('my-space-$_home:$_two')), findsOneWidget);
      expect(find.descendant(of: group, matching: _key('my-space-$_home:$_one')), findsNothing);
      expect(
        tester.getTopLeft(group).dy,
        lessThan(tester.getTopLeft(_key('me-places-group-${SpaceGroup.otherGroup}')).dy),
      );
      expect(_key('me-group-overview-organisation:org'), findsOneWidget);
    });

    testWidgets('stay with it: their menu moves them nowhere', (tester) async {
      await _open(tester, organisations: organisations());
      await _menuOf(tester, _two);
      expect(find.text('Leave this place'), findsOneWidget);
      expect(find.byIcon(Icons.drive_file_move_outlined), findsNothing);
      expect(find.byIcon(Icons.arrow_upward_rounded), findsNothing);
    });

    testWidgets('another of its houses is asked after one question, and waits', (tester) async {
      await _open(tester, organisations: organisations());
      final ask = _key('house-join-milan');
      await tester.ensureVisible(ask);
      await tester.tap(ask);
      await tester.pumpAndSettle();
      expect(_key('house-join-sheet'), findsOneWidget);
      await tester.tap(_key('house-join-confirm'));
      await tester.pumpAndSettle();
      expect(_key('house-join-asked-milan'), findsOneWidget);
      expect(ask, findsNothing);
      await tester.pump(const Duration(seconds: 6)); // the notice that it was asked runs out
    });

    testWidgets('one that was asked stands among the places, and only there', (tester) async {
      const asked = '00000000-0000-4000-8000-00002554c003';
      await _open(
        tester,
        me: FakeMeRepository()
          ..workspaceRefs = _refs([
            _ref(_one, 'Pézenas'),
            _ref(_two, 'Second Space'),
            _ref(asked, 'Navigli', status: 'pending'),
          ]),
        organisations: FakeOrganisationRepository(
          organisations: [
            _organisation([_house('ws-2', 'Second Space', 'DE', 'EUR')]),
          ],
          joinable: const [
            JoinableHouse(
              organisationId: 'org',
              organisationName: 'Atelier',
              workspaceId: asked,
              name: 'Navigli',
              countryCode: 'IT',
              currencyCode: 'EUR',
              asked: true,
            ),
          ],
        ),
      );
      final group = _key('me-places-group-organisation:org');
      expect(find.descendant(of: group, matching: _key('my-space-$_home:$asked')), findsOneWidget);
      expect(find.text('Navigli'), findsOneWidget);
      expect(_key('me-other-houses-org'), findsNothing);
    });

    testWidgets('the ones to ask are not among those a word or a view narrows the page to', (tester) async {
      await _open(tester, organisations: organisations());
      expect(_key('me-other-houses-org'), findsOneWidget);
      await tester.tap(_key('me-choice-menu'));
      await tester.pumpAndSettle();
      await tester.tap(_key('my-spaces-filter-active'));
      await tester.pumpAndSettle();
      expect(_key('my-space-$_home:$_two'), findsOneWidget);
      expect(_key('me-other-houses-org'), findsNothing);
    });
  });

  group('the places on linked servers', () {
    FakeLinkedMeRepository linked() => FakeLinkedMeRepository()
      ..linkedSpaces[_server] = const [
        LinkedSpace(id: 'remote-1', name: 'Atelier', environment: WorkspaceEnvironment.production),
        LinkedSpace(
          id: 'remote-2',
          name: 'Bakery',
          standing: MySpaceStanding.pending,
          environment: WorkspaceEnvironment.production,
        ),
      ]
      ..unavailable.add(_down);
    final sources = [_linked(_server), _linked(_down)];

    testWidgets('stand under their server; a request offers nothing to open, a silent server says so', (tester) async {
      await _open(tester, linked: linked(), sources: sources);
      final open = _key('linked-space-coworkonti.example-remote-1');
      await tester.scrollUntilVisible(open, 200, scrollable: find.byType(Scrollable).last);
      expect(find.text('coworkonti.example'), findsOneWidget);
      expect(open, findsOneWidget);
      expect(_key('linked-space-coworkonti.example-remote-2'), findsNothing);
      expect(find.text('Request sent · waiting for an answer'), findsOneWidget);
      expect(_key('linked-unavailable-down.example'), findsOneWidget);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(_key('linked-space-open'), findsOneWidget);
    });

    testWidgets('are places: a person who has no other is not told that they have none', (tester) async {
      final nobody = FakeWorkspaceRepository.withWorkspace()..workspaces.clear();
      await _open(
        tester,
        workspace: nobody,
        me: FakeMeRepository()..workspaceRefs = _refs(const []),
        linked: linked(),
        sources: sources,
      );
      expect(_key('my-spaces-empty'), findsNothing);
      expect(find.text('2 places'), findsOneWidget);
      expect(_key('linked-space-coworkonti.example-remote-1'), findsOneWidget);
      // they are searched and narrowed, and there is a way to another
      expect(_key('my-spaces-join'), findsOneWidget);
      await tester.tap(_key('me-choice-menu'));
      await tester.pumpAndSettle();
      await tester.tap(_key('my-spaces-filter-requests'));
      await tester.pumpAndSettle();
      expect(_key('linked-space-coworkonti.example-remote-1'), findsNothing);
      expect(find.text('Bakery'), findsOneWidget);
    });
  });

  group('each place', () {
    testWidgets('says its country and what it counts in where the places differ in it, and not where they are alike', (
      tester,
    ) async {
      final abroad = _realOnes();
      abroad.workspaces[0] = abroad.workspaces[0].copyWith(countryCode: 'FR', currencyCode: 'EUR');
      abroad.workspaces[1] = abroad.workspaces[1].copyWith(countryCode: 'CH', currencyCode: 'CHF');
      await _open(tester, workspace: abroad);
      expect(tester.widget<Text>(_key('my-space-where-$_home:$_one')).data, 'France · EUR');
      expect(tester.widget<Text>(_key('my-space-where-$_home:$_two')).data, 'Switzerland · CHF');
      final alike = _realOnes();
      for (final i in const [0, 1]) {
        alike.workspaces[i] = alike.workspaces[i].copyWith(countryCode: 'FR', currencyCode: 'EUR');
      }
      await _open(tester, workspace: alike);
      expect(_key('my-space-where-$_home:$_one'), findsNothing);
      expect(_key('my-space-where-$_home:$_two'), findsNothing);
    });

    testWidgets('stands beside another where the person wants it and two have room: else there is no such question', (
      tester,
    ) async {
      double top(String id) => tester.getTopLeft(_key('my-space-$_home:$id')).dy;
      await _open(tester, size: const Size(1280, 1000));
      expect(top(_one), top(_two));
      await tester.tap(_key('my-spaces-layout-list'));
      await tester.pumpAndSettle();
      expect(top(_one), isNot(top(_two)));
      await _open(tester, size: const Size(700, 1000));
      expect(top(_one), isNot(top(_two)));
      expect(_key('my-spaces-layout-list'), findsNothing);
      expect(_key('my-spaces-layout-grid'), findsNothing);
    });

    testWidgets('says the role there and how much waits', (tester) async {
      await _open(
        tester,
        also: [spaceAttentionCountsProvider.overrideWithValue(const {'ws-2': 3})],
      );
      expect(tester.widget<Text>(_key('my-space-state-$_home:$_one')).data, startsWith('Owner'));
      expect(tester.widget<Text>(_key('my-space-state-$_home:$_two')).data, startsWith('Member'));
      expect(find.descendant(of: _key('my-space-waiting-$_home:$_two'), matching: find.text('3')), findsOneWidget);
      expect(_key('my-space-waiting-$_home:$_one'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('3 notifications wait here')), findsWidgets);
    });

    testWidgets('is left from its menu after a question; its owner is told to hand it over first', (tester) async {
      await _open(tester);
      await _menuOf(tester, _one);
      expect(find.text('Owners hand the business over before leaving'), findsOneWidget);
      await tester.tap(find.text('Leave this place'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing, reason: 'an owner is not even asked');
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
      await _menuOf(tester, _two);
      await tester.tap(find.text('Leave this place'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });
}
