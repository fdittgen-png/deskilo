// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1823 — the whole app, pumped for the Me-layer tests: the real router,
// the real chrome, in-memory repositories.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/core/backend/secondary_federation.dart';
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/demo/data/fake_organisation_repository.dart';
import 'package:deskilo/core/demo/data/personal_preferences_repository.dart';
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/storage/resume_place_store.dart';
import 'package:deskilo/core/storage/space_prefs_store.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_my_waiting.dart';
import '../../helpers/fake_profile_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/replacing_overrides.dart';

/// ws-1 (owner) and ws-2 (a plain member, a development space);
/// [serverDefault] is where the person was last.
FakeWorkspaceRepository twoSpaces({String? serverDefault = 'ws-1'}) {
  final repo = FakeWorkspaceRepository.withWorkspace()
    ..serverDefaultWorkspaceId = serverDefault;
  repo.workspaces.add(
    Workspace(
      id: 'ws-2',
      rolePermissions: everydayMatrix(),
      name: 'Second Space',
      countryCode: 'DE',
      currencyCode: 'EUR',
      timezone: 'Europe/Berlin',
      inviteCode: 'SECOND9999',
    ),
  );
  repo.extraMyMemberships.add(
    const Member(
      id: 'member-b',
      workspaceId: 'ws-2',
      userId: 'user-1',
      isAdmin: false,
      isOwner: false,
      status: MemberStatus.active,
    ),
  );
  return repo;
}

Future<GoRouter> pumpMeApp(
  WidgetTester tester, {
  FakeWorkspaceRepository? workspace,
  FakeAuthRepository? auth,
  FakeMeRepository? me,
  FakeLinkedMeRepository? linkedMe,
  FakeOrganisationRepository? organisations,
  FakePersonalPreferencesRepository? preferences,
  FakeDirectoryRepository? directory,
  FakeAccountActivityRepository? accountActivity,
  List<ConnectedInstallation> connectedSources = const [],
  IdentityConnector? identityConnector,
  FakeMessengerRepository? messenger,
  FakeAccountContactRepository? contacts,
  FakeGuestParticipationRepository? guestVisits,
  Size size = const Size(800, 1600),
  LinkLauncher? launcher,
  ResumePlaceStore? resumePlaces,
  SpacePrefsStore? spacePrefs,
  FakeProfileRepository? profile,
  FakeMyWaiting? waiting,
  Clock? clock,
  TimeZoneMode? timeZoneMode,
  List<Override> extraOverrides = const [],
  bool opensOnPlan = true,
  bool settles = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: replacingOverrides(
          standardTestOverrides(
            workspace: workspace,
            auth: auth,
            me: me,
            linkedMe: linkedMe,
            organisations: organisations,
            personalPreferences: preferences,
            directory: directory,
            accountActivity: accountActivity,
            connectedSources: connectedSources,
            identityConnector: identityConnector,
            messenger: messenger,
            contacts: contacts,
            guestVisits: guestVisits,
            resumePlaces: resumePlaces,
            spacePrefs: spacePrefs,
            profile: profile,
            waiting: waiting,
            clock: clock,
            timeZoneMode: timeZoneMode ?? TimeZoneMode.workspace,
            opensOnPlan: opensOnPlan,
          ),
          [
            if (launcher != null)
              linkLauncherProvider.overrideWithValue(launcher),
            ...extraOverrides,
          ],
      ),
      child: const DeskiloApp(),
    ),
  );
  if (settles) {
    await tester.pumpAndSettle();
  } else {
    // the page in front loads until the test gives its answer
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
  return GoRouter.of(tester.element(find.byType(Scaffold).first));
}

Future<String> goTo(
  WidgetTester tester,
  GoRouter router,
  String to, {
  Object? extra,
}) async {
  router.go(to, extra: extra);
  await tester.pumpAndSettle();
  return router.state.uri.toString();
}

Future<void> pushTo(WidgetTester tester, GoRouter router, String to) async {
  unawaited(router.push(to));
  await tester.pumpAndSettle();
}

/// Brings [finder] into view in the list keyed [list], then taps it.
Future<void> tapIn(WidgetTester tester, String list, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(
          of: find.byKey(ValueKey(list)),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// #2558 — opens "More sharing settings" on the privacy card, where name
/// and photo, profession and bio, presence and About me live; a no-op when
/// it is already open.
Future<void> openMoreSharing(WidgetTester tester) async {
  if (find
          .byKey(const ValueKey('visibility-about-edit'))
          .evaluate()
          .isNotEmpty ||
      find.byKey(const ValueKey('visibility-more')).evaluate().isEmpty) {
    return;
  }
  await tapIn(
    tester,
    'me-account-list',
    find.byKey(const ValueKey('visibility-more')),
  );
}

/// #4921 S5 -- whether the chip [key] of a Me dial is the chosen one.
bool dialChosen(WidgetTester tester, String key) =>
    tester.widget<RawChip>(find.byKey(ValueKey(key))).selected;
