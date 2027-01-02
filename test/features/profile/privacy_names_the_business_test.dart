// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The privacy page of Me says which business each act is about, before the tap, and lets the person choose it there: the
// open business stays the open one, and whatever leaves the app carries the id of the chosen one.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/privacy/privacy_policy.dart';
import 'package:deskilo/features/members/domain/employment_repository.dart';
import 'package:deskilo/features/members/providers/employment_providers.dart';
import 'package:deskilo/features/profile/domain/left_business.dart';
import 'package:deskilo/features/profile/domain/privacy_notice.dart';
import 'package:deskilo/features/profile/domain/profile.dart';
import 'package:deskilo/features/profile/domain/rights_request.dart';
import 'package:deskilo/features/profile/presentation/widgets/privacy_erase_tile.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_calendar_repository.dart';
import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/fake_profile_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';

/// A server that keeps the ids of the businesses it was asked to erase the person in.
class _Eraser extends FakeCalendarRepository {
  final asked = <String>[];

  @override
  Future<void> eraseMyMembership(String workspaceId) async {
    asked.add(workspaceId);
    await super.eraseMyMembership(workspaceId);
  }
}

/// A server where only the test business, `ws-2`, publishes a notice of its own.
class _Notices extends FakeProfileRepository {
  _Notices()
    : super(
        profiles: [
          const Profile(id: 'user-1', displayName: 'Test User', privacyAcceptedVersion: kPrivacyPolicyVersion),
        ],
      ) {
    notices = PrivacyNotices(
      installation: notices.installation,
      workspace: const PrivacyNotice(
        version: 'nord-1',
        controllerName: 'Atelier Nord',
        controllerContact: 'nord@atelier.test',
        rightsContact: 'nord@atelier.test',
        retention: 'ten years',
        recipients: [],
      ),
    );
  }

  @override
  Future<PrivacyNotices> fetchPrivacyNotices(String? workspaceId) async {
    final all = await super.fetchPrivacyNotices(workspaceId);
    return PrivacyNotices(
      installation: all.installation,
      workspace: workspaceId == 'ws-2' ? all.workspace : null,
      workspaceId: workspaceId,
      acknowledgedVersions: all.acknowledgedVersions,
    );
  }
}

/// An employment register that keeps whose terms it was asked for, and cannot be read.
class _Employment implements EmploymentRepository {
  final asked = <(String, String)>[];

  @override
  dynamic noSuchMethod(Invocation call) {
    if (call.memberName == #of) asked.add((call.positionalArguments[0] as String, call.positionalArguments[1] as String));
    throw StateError('not to be read');
  }
}

/// The person's row in the business [workspaceId].
Member _member(String workspaceId, {bool owner = false}) => Member(
  id: 'member-$workspaceId',
  workspaceId: workspaceId,
  userId: 'user-1',
  isAdmin: owner,
  isOwner: owner,
  status: MemberStatus.active,
);

Finder _key(String key) => find.byKey(ValueKey(key));

/// The app at [path], with `Test Space` (`ws-1`) open and `Atelier Nord` (`ws-2`), a test business, beside it.
Future<({_Eraser server, _Notices profile, ProviderContainer app})> _pump(
  WidgetTester tester, {
  String path = '/me/account/privacy',
  bool ownsOpen = false,
  bool businesses = true,
  List<Override> more = const [],
  List<LeftBusiness> left = const [],
  Size size = const Size(800, 2400),
}) async {
  final space = businesses
      ? FakeWorkspaceRepository.withWorkspace(
          featureFlags: {'memberDataExport': true, WorkspaceFeature.employees.dbKey: false},
        )
      : FakeWorkspaceRepository();
  if (businesses) {
    final open = space.workspaces.single;
    space.workspaces.add(
      open.copyWith(
        id: 'ws-2',
        name: 'Atelier Nord',
        environment: 'dev',
        featureFlags: {...open.featureFlags, WorkspaceFeature.employees.dbKey: true},
      ),
    );
    space.myMember = _member('ws-1', owner: ownsOpen);
    space.extraMyMemberships.add(_member('ws-2'));
  }
  final server = _Eraser(), profile = _Notices()..leftBusinesses.addAll(left);
  server.onErased = (id) => profile.leftBusinesses.removeWhere((business) => business.id == id);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          profile: profile,
          workspace: space,
          calendar: server,
          floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
        ),
        newMe(),
        ...more,
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
  await tester.pumpAndSettle();
  return (server: server, profile: profile, app: ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))));
}

/// Taps what carries [key], wherever on the page it stands.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// The words of the row that leaves the business.
Finder _onRow(String words) => find.descendant(of: _key('privacy-erase'), matching: find.text(words));

/// Whether the row that leaves the business can be tapped.
bool _open(WidgetTester tester) => find.byType(PrivacyEraseTile).evaluate().isNotEmpty && tester.widget<ListTile>(_key('privacy-erase')).onTap != null;

void main() {
  testWidgets('the row, the question and the request name the business chosen, while the other one is open', (tester) async {
    final fakes = await _pump(tester);
    expect(_onRow('Leave Test Space and erase my data'), findsOneWidget, reason: 'it begins with the open business');
    expect(_key('privacy-space-notice'), findsNothing, reason: 'the open business publishes none');

    await _tap(tester, 'privacy-business-ws-2');
    expect(_onRow('Leave Atelier Nord and erase my data'), findsOneWidget);
    expect(find.text('Atelier Nord · Test'), findsNWidgets(2), reason: 'its chip and the heading say that it is a test');
    expect(fakes.app.read(currentWorkspaceProvider).value?.id, 'ws-1', reason: 'choosing changes this page alone');

    await _tap(tester, 'privacy-erase');
    expect(find.textContaining('This erases your data in Atelier Nord only.'), findsOneWidget);
    await tester.enterText(_key('privacy-erase-phrase'), 'ERASE');
    await tester.pump();
    await tester.tap(_key('privacy-erase-confirm'));
    await tester.pumpAndSettle();
    expect(fakes.server.asked, ['ws-2']);
  });

  testWidgets('a question that is cancelled sends nothing, and the business chosen stays chosen', (tester) async {
    final fakes = await _pump(tester);
    await _tap(tester, 'privacy-business-ws-2');
    await _tap(tester, 'privacy-erase');
    await _tap(tester, 'privacy-erase-cancel');
    expect(fakes.server.asked, isEmpty);
    expect(_onRow('Leave Atelier Nord and erase my data'), findsOneWidget);
    expect(_open(tester), isTrue);
  });

  testWidgets('a server that refuses leaves the person signed in, on the page, with the business still chosen', (tester) async {
    final fakes = await _pump(tester);
    fakes.server.eraseFailure = Exception('refused');
    await _tap(tester, 'privacy-business-ws-2');
    await _tap(tester, 'privacy-erase');
    await tester.enterText(_key('privacy-erase-phrase'), 'ERASE');
    await tester.pump();
    await tester.tap(_key('privacy-erase-confirm'));
    await tester.pumpAndSettle();
    expect(fakes.server.erased, isFalse);
    expect(find.text('Erasing your data in Atelier Nord failed. Please try again.'), findsOneWidget);
    expect(_onRow('Leave Atelier Nord and erase my data'), findsOneWidget);
    expect(_open(tester), isTrue, reason: 'it can be asked again');
  });

  testWidgets('what the question says of my employment is read with my membership of the business chosen', (tester) async {
    final employment = _Employment();
    await _pump(
      tester,
      more: [
        employmentRepositoryProvider.overrideWithValue(employment),
      ],
    );
    await _tap(tester, 'privacy-erase');
    await _tap(tester, 'privacy-erase-cancel');
    expect(employment.asked, isEmpty, reason: 'the open business keeps no employees');
    await _tap(tester, 'privacy-business-ws-2');
    await _tap(tester, 'privacy-erase');
    expect(employment.asked, [('ws-2', 'member-ws-2')]);
  });

  testWidgets('the notice and a request about my rights go to the business chosen', (tester) async {
    final fakes = await _pump(tester);
    await _tap(tester, 'privacy-business-ws-2');
    await _tap(tester, 'privacy-space-notice');
    await _tap(tester, 'privacy-space-notice-acknowledge');
    expect(fakes.profile.acknowledgedNotices, ['ws-2:nord-1']);
    expect(find.text('Not acknowledged yet — read it here.'), findsNothing);

    await _tap(tester, 'privacy-rights-requests');
    await _tap(tester, 'rights-request-new');
    await _tap(tester, 'rights-request-send');
    expect(fakes.profile.rightsRequests.single.workspaceId, 'ws-2');
  });

  testWidgets('the owner of one and a member of the other: closed for the first, open for the second', (tester) async {
    await _pump(tester, ownsOpen: true);
    expect(_open(tester), isFalse);
    expect(find.textContaining('An owner hands the business over first'), findsOneWidget);

    await _tap(tester, 'privacy-business-ws-2');
    expect(_open(tester), isTrue);
    expect(find.textContaining('An owner hands the business over first'), findsNothing);

    await _tap(tester, 'privacy-business-ws-1');
    expect(_open(tester), isFalse);
  });

  testWidgets('the desk of whoever decides the requests stands in the business and not in Me', (tester) async {
    await _pump(tester, ownsOpen: true);
    expect(_key('privacy-admin-open'), findsNothing);
    GoRouter.of(tester.element(_key('privacy-erase'))).go('/business-privacy');
    await tester.pumpAndSettle();
    expect(_key('privacy-admin-open'), findsOneWidget);
    expect(_onRow('Leave Test Space and erase my data'), findsOneWidget);
    expect(_key('privacy-business-ws-2'), findsNothing, reason: 'a page of a business is about that business');
  });

  testWidgets('a person in no business sees what is about them and this device only', (tester) async {
    await _pump(tester, businesses: false);
    expect(_key('privacy-who-can-see'), findsNothing, reason: 'there is no business to answer for');
    expect(_key('privacy-policy'), findsOneWidget);
    expect(_key('privacy-erase'), findsNothing);
    expect(_key('privacy-rights-requests'), findsNothing);
  });

  testWidgets('who has left reads what is kept and erases it, signed in and in no business', (tester) async {
    final (:server, :profile, app: _) = await _pump(
      tester,
      businesses: false,
      left: const [LeftBusiness(id: 'ws-9', name: 'Loft Sud')],
    );
    profile.erasurePreview = const ErasurePreview(retained: [ErasureStore(store: 'invoices', count: 2)]);
    expect(_key('privacy-left-ws-9'), findsOneWidget);
    expect(find.descendant(of: _key('privacy-left-ws-9'), matching: _key('erasure-preview')), findsOneWidget);
    await _tap(tester, 'privacy-erase-left-ws-9');
    await tester.enterText(_key('privacy-erase-phrase'), 'ERASE');
    await tester.pumpAndSettle();
    await tester.tap(_key('privacy-erase-confirm'));
    await tester.pumpAndSettle();
    expect(server.asked, ['ws-9']);
    expect(_key('privacy-left-ws-9'), findsNothing, reason: 'after the erasure it is on the list no more');
    expect(_key('privacy-policy'), findsOneWidget, reason: 'the person stays where they are');
  });

  for (final (width, scale, language, row) in const [
    (390.0, 1.0, 'en', 'Leave Atelier Nord and erase my data'),
    (390.0, 1.3, 'de', 'Atelier Nord verlassen und meine Daten löschen'),
    (1366.0, 1.0, 'en', 'Leave Atelier Nord and erase my data'),
    (1366.0, 1.3, 'de', 'Atelier Nord verlassen und meine Daten löschen'),
  ]) {
    testWidgets('at ${width.toInt()} wide, text times $scale, in $language the whole page has room', (tester) async {
      tester.platformDispatcher
        ..localesTestValue = [Locale(language)]
        ..localeTestValue = Locale(language)
        ..textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await _pump(tester, size: Size(width, 844));
      await _tap(tester, 'privacy-business-ws-2');
      await tester.ensureVisible(_key('privacy-erase'));
      await tester.pumpAndSettle();
      expect(_onRow(row), findsOneWidget);
      final box = tester.getRect(_key('privacy-erase'));
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(width));
      expect(tester.takeException(), isNull);
    });
  }
}
