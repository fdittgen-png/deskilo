// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The states of Me that stand behind a menu, a panel, a question or a second server: nobody meets them in the Demo by
// opening an address, so the guards and the picture sheet press their way there (MeScenario.reach).
import 'dart:async';

import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/core/backend/federation_authority.dart';
import 'package:deskilo/core/backend/secondary_federation.dart';
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/demo/data/demo_me_calendar_feed.dart';
import 'package:deskilo/core/demo/data/fake_organisation_repository.dart';
import 'package:deskilo/core/demo/data/invoice_group_repository.dart';
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/core/privacy/privacy_policy.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/me/domain/my_spaces.dart';
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/domain/invoice_groups.dart';
import 'package:deskilo/features/money/providers/invoice_group_providers.dart';
import 'package:deskilo/features/profile/domain/profile.dart';
import 'package:deskilo/features/workspace/domain/organisation.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_overview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/me/me_app.dart';
import '../helpers/fake_profile_repository.dart';
import '../helpers/mock_providers.dart';
import '../helpers/no_my_sessions.dart';
import 'me_screens.dart';

const _installation = '0ea54888-a3d7-441f-a025-ee4576cf2fa9';
const _one = '00000000-0000-4000-8000-00002554c001';
const _two = '00000000-0000-4000-8000-00002554c002';
const _elsewhere = 'https://coworkonti.example';
const _silent = 'https://down.example';

/// Presses each of [keys] in turn, bringing it into sight first, as a finger does.
Future<void> Function(WidgetTester) _press(List<String> keys) => (tester) async {
  for (final key in keys) {
    await _tap(tester, find.byKey(ValueKey(key)));
  }
};

/// Brings [target] into sight on whichever page or panel holds it and taps it.
Future<void> _tap(WidgetTester tester, Finder target) async {
  for (var turn = 0; target.evaluate().isEmpty && turn < 30; turn++) {
    final lists = find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical);
    await tester.drag(lists.hitTestable().last, const Offset(0, -300), warnIfMissed: false);
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  await tester.tap(target.first);
  await tester.pumpAndSettle();
}

/// A person who has just signed up: a name, the privacy text read, no place.
MeScenario _firstVisit() => MeScenario(
  workspace: FakeWorkspaceRepository(workspaces: []),
  overrides: meShellOverrides(),
  profile: FakeProfileRepository(
    profiles: [
      Profile(
        id: 'user-1',
        displayName: 'Ada Lovelace',
        privacyAcceptedVersion: kPrivacyPolicyVersion,
        privacyAcceptedAt: DateTime.utc(2026, 5),
      ),
    ],
  ),
);

ConnectedInstallation _linked(String url) => ConnectedInstallation(
  endpoint: BackendEndpoint(url, 'sb_publishable_other'),
  account: 'remote-user',
  installationId: 'inst-$url',
);

/// Two linked servers: one with two places, one of them waiting for an answer, and one that does not answer.
MeScenario _linkedServers() => MeScenario(
  workspace: twoSpaces(),
  overrides: meShellOverrides(),
  linkedMe: FakeLinkedMeRepository()
    ..linkedSpaces[_elsewhere] = const [
      LinkedSpace(id: 'remote-1', name: 'COWORKONTI'),
      LinkedSpace(
        id: 'remote-2',
        name: 'Atelier des Tanneurs',
        standing: MySpaceStanding.pending,
        environment: WorkspaceEnvironment.production,
      ),
    ]
    ..unavailable.add(_silent),
  connectedSources: [_linked(_elsewhere), _linked(_silent)],
);

Map<String, Object?> _ref(String workspace, String label) => {
  'network_id': '$_installation:$workspace',
  'hosted_here': true,
  'label': label,
  'status': 'active',
  'freshness': 'local',
  'is_default': false,
  'is_favorite': false,
  'audience_fields': <String>[],
};

/// Two houses of one organisation, the person in one of them; [asked] presses on to the question.
MeScenario _houses(List<String> asked) {
  final workspace = twoSpaces(serverDefault: null);
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(networkId: '$_installation:$_one', environment: 'prod');
  workspace.workspaces[1] = workspace.workspaces[1].copyWith(networkId: '$_installation:$_two', environment: 'prod');
  return MeScenario(
    workspace: workspace,
    overrides: meShellOverrides(),
    me: FakeMeRepository()
      ..workspaceRefs = PersonalWorkspaceRefs.fromJson({
        'home': {'installation_id': _installation},
        'refs': [_ref(_one, 'Pézenas'), _ref(_two, 'Second Space')],
      }),
    organisations: FakeOrganisationRepository(
      organisations: const [
        Organisation(
          id: 'org',
          name: 'Atelier',
          headWorkspaceId: 'ws-2',
          houses: [
            OrganisationHouse(
              workspaceId: 'ws-2',
              name: 'Second Space',
              countryCode: 'DE',
              currencyCode: 'EUR',
              role: HouseRole.member,
            ),
          ],
        ),
      ],
      joinable: const [
        JoinableHouse(
          organisationId: 'org',
          organisationName: 'Atelier',
          workspaceId: 'milan',
          name: 'Navigli',
          countryCode: 'IT',
          currencyCode: 'EUR',
        ),
      ],
    ),
    reach: _press(asked),
  );
}

/// The person's calendar in another calendar, [pressed] on from the open sheet.
MeScenario _feed(List<String> pressed, {String? thenWords}) => MeScenario(
  workspace: twoSpaces(),
  overrides: [
    ...meCalendarOverrides(const MeCalendarOf([])),
    meCalendarFeedRepositoryProvider.overrideWithValue(DemoMeCalendarFeedRepository()),
    meCalendarFeedBackendProvider.overrideWithValue('https://abc.supabase.co'),
  ],
  reach: (tester) async {
    await _press(['me-calendar-more', 'me-calendar-subscribe', ...pressed])(tester);
    if (thenWords != null) await _tap(tester, find.text(thenWords));
  },
);

const _make = 'me-calendar-feed-make';

/// The owners of a business, as the operator of the installation reads them: [owners] of it.
MeScenario _owners(List<WorkspaceOwner> owners) => MeScenario(
  workspace: twoSpaces()
    ..platformOwner = true
    ..allWorkspaces.add(
      const WorkspaceOverview(id: 'ws-9', name: 'Foreign Hub', environment: 'prod', memberCount: 4, ownerCount: 1),
    )
    ..ownersByWorkspace['ws-9'] = owners,
  overrides: meShellOverrides(),
  reach: _press(['profiles-platform-section', 'platform-workspace-ws-9']),
);

/// Two people the person blocked, the list opened.
MeScenario _blocked() => MeScenario(
  workspace: twoSpaces(),
  overrides: meShellOverrides(),
  messenger: FakeMessengerRepository()
    ..blocked['u-ana'] = 'Ana Lopes'
    ..blocked['u-kim'] = 'Kim-Alexandra Wintergarten-Oberhausen',
  reach: _press(['me-blocked-people']),
);

/// Another server that knows the person's identity, or says [unsupported].
class _Identity implements IdentityConnector {
  _Identity([this.unsupported]);

  final IdentityConnectUnsupported? unsupported;

  @override
  Future<IdentityConnectReadiness> assess(BackendEndpoint target) async {
    if (unsupported case final reason?) throw IdentityConnectUnavailable(reason);
    return IdentityConnectReadiness(
      target: target,
      authority: const FederationAuthority('00000000-0000-4000-8000-000000001834', 'https://home.example/auth/v1'),
      identity: const CanonicalIdentity('https://home.example/auth/v1', 'me'),
    );
  }

  @override
  Future<String> begin(SecondaryConnectIntent intent) async => 'flow-1';

  @override
  Future<void> cancel(String flow) async {}

  @override
  Stream<SecondaryConnectEvent> get events => const Stream.empty();
}

/// Asking to join a place of another server, [pressed] on from the sheet that connects it.
MeScenario _connect({IdentityConnectUnsupported? refused, List<String> pressed = const []}) => MeScenario(
  workspace: twoSpaces(),
  overrides: meShellOverrides(),
  directory: FakeDirectoryRepository()
    ..cards.add(
      const PublicWorkspace('ws-b', 'https://elsewhere.example', 'key', {'name': 'Space B', 'host_type': 'company'}),
    ),
  identityConnector: _Identity(refused),
  reach: (tester) async {
    await _tap(tester, find.text('Space B'));
    await _press(['portal-request-membership', ...pressed])(tester);
  },
);

/// The form that signs in on another server with an account the person has there; [refused] sends it empty.
MeScenario _signInElsewhere({bool refused = false}) => MeScenario(
  workspace: twoSpaces(),
  overrides: meShellOverrides(),
  reach: _press(['connections-none-connect', if (refused) 'connection-dialog-save']),
);

/// Three invoices, two of them in a group the person made, the group chosen.
MeScenario _aGroup() => MeScenario(
  workspace: twoSpaces(),
  overrides: [
    ...meShellOverrides(),
    financeHomeInstallationProvider.overrideWith((ref) async => _installation),
    invoiceGroupRepositoryProvider.overrideWithValue(
      FakeInvoiceGroupRepository(
        groups: const [
          InvoiceGroup(
            id: 'g1',
            name: 'Taxes 2026',
            items: [
              InvoiceGroupItem(InvoiceRef('$_installation:ws-1', '1'), 'F-1'),
              InvoiceGroupItem(InvoiceRef('$_installation:ws-1', '2'), 'F-2'),
              InvoiceGroupItem(InvoiceRef('$_installation:gone', 'x'), 'F-2025-117'),
            ],
          ),
        ],
      ),
    ),
  ],
  documents: FakeAccountActivityRepository()
    ..financeOverview = FinanceOverview(invoices: [meInvoice('1'), meInvoice('2', due: 4000), meInvoice('3')]),
  reach: _press(['finances-group-filter-g1']),
);

/// The same person in the old Me, without the personal shell.
MeScenario _oldMe() => MeScenario(
  workspace: twoSpaces(),
  overrides: [personalShellEnabledProvider.overrideWithValue(false), noMySessions],
  documents: twoCurrencies(),
);

/// A page of the old Me at [route].
MeScreen _old(String name, String route) =>
    MeScreen(id: 'old Me · $name', route: route, sources: const [], states: const {'populated': _oldMe}, inShell: false);

/// Every row below, for the pictures.
final List<MeScreen> meReachedScreens = [...meReachedPlaces, ...meReachedCalendar, ...meReachedAccount, ...meOldScreens];

/// The states of Today and My places, one row for each page they stand on.
final List<MeScreen> meReachedPlaces = [
  const MeScreen(id: 'home · first visit', route: '/me', sources: [], states: {'no place yet': _firstVisit}),
  const MeScreen(
    id: 'spaces · linked servers',
    route: '/me/spaces',
    sources: [],
    states: {'one does not answer': _linkedServers},
  ),
  MeScreen(
    id: 'spaces · houses',
    route: '/me/spaces',
    sources: const [],
    states: {
      'one to ask': () => _houses(const []),
      'the question': () => _houses(const ['house-join-milan']),
      'asked': () => _houses(const ['house-join-milan', 'house-join-confirm']),
    },
  ),
  MeScreen(
    id: 'spaces · owners',
    route: '/me/spaces/manage',
    sources: const [],
    states: {
      'two owners': () => _owners(const [
        WorkspaceOwner(memberId: 'o-1', name: 'Mathieu Garrigue', email: 'mathieu@example.org'),
        WorkspaceOwner(memberId: 'o-2', name: 'Praxedis Wintergarten-Oberhausen', email: 'p.wintergarten@example.org'),
      ]),
      'none': () => _owners(const []),
    },
  ),
];

/// The states of the calendar.
final List<MeScreen> meReachedCalendar = [
  MeScreen(
    id: 'calendar · elsewhere',
    route: '/me/calendar',
    sources: const [],
    states: {
      'no address': () => _feed(const []),
      'an address': () => _feed(const [_make]),
      'every date in full': () => _feed(const [_make], thenWords: 'Every date in full'),
      'a new address': () => _feed(const [_make, 'me-calendar-feed-rotate']),
      'remove it': () => _feed(const [_make, 'me-calendar-feed-revoke']),
    },
  ),
];

/// The states of the account, of another server and of My data.
final List<MeScreen> meReachedAccount = [
  const MeScreen(
    id: 'account · blocked people',
    route: '/me/account',
    sources: [],
    states: {'two people': _blocked},
  ),
  MeScreen(
    id: 'discover · another server',
    route: '/me/discover',
    sources: const [],
    states: {
      'to connect': _connect,
      'waiting': () => _connect(pressed: const ['identity-connect-continue']),
      'refused': () => _connect(refused: IdentityConnectUnsupported.values.first),
    },
  ),
  MeScreen(
    id: 'account · connect a server',
    route: '/me/account/connections',
    sources: const [],
    states: {'to sign in': _signInElsewhere, 'refused': () => _signInElsewhere(refused: true)},
  ),
  const MeScreen(
    id: 'data · a group of invoices',
    route: '/me/data?view=finances',
    sources: [],
    states: {'chosen': _aGroup},
  ),
];

/// The pages of the old Me, at the addresses it leads to itself.
final List<MeScreen> meOldScreens = [
  _old('home', '/me'),
  _old('messages', '/me?tab=messages'),
  _old('discover', '/me?tab=discover'),
  _old('data', '/account-activity'),
  _old('calendar', '/me/calendar'),
  _old('account', '/me?tab=me'),
  _old('privacy', '/privacy'),
  _old('spaces · manage', '/profiles'),
];
