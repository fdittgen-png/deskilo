// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Who can see my data" answers for the business the person chose on the page: its rules, its people, its log and what is on
// in it, whichever business is open. What could not be read says so, never "nobody else".
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/calendar/domain/calendar_repository.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_calendar_repository.dart';
import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';

/// A server that answers who can see and who looked for each business by its id, and keeps which ids it was asked for.
class _Calendar extends FakeCalendarRepository {
  final asked = <String>{};

  /// What stands in the way of the answer, as long as it does.
  Exception? unanswered;

  @override
  Future<AccessMap> whoCanAccessMe(String workspaceId) async {
    asked.add(workspaceId);
    if (unanswered case final unanswered?) throw unanswered;
    return AccessMap(
      finances: ['admin-$workspaceId', 'nameless-$workspaceId'],
      membersAdmin: const [],
      negotiations: ['admin-$workspaceId'],
    );
  }

  @override
  Future<List<DataAccessEntry>> fetchAccessLog(String workspaceId) async {
    asked.add(workspaceId);
    return [
      DataAccessEntry(
        id: 'log-$workspaceId',
        actorMemberId: 'admin-$workspaceId',
        subjectMemberId: 'member-$workspaceId',
        category: 'negotiations',
        at: DateTime.utc(2026, 12, 20, 9),
      ),
    ];
  }
}

/// The businesses of the person, each with the names of its own members.
class _Space extends FakeWorkspaceRepository {
  _Space()
    : super.withWorkspace(
        featureFlags: {
          WorkspaceFeature.dataAccessLog.dbKey: false,
          WorkspaceFeature.priceNegotiations.dbKey: true,
        },
      );

  /// Whether the names cannot be read.
  bool namesFail = false;

  @override
  Future<Map<String, String>> fetchMemberNames(String workspaceId) async {
    if (namesFail) throw StateError('no names');
    return {
      'admin-$workspaceId': workspaceId == 'ws-1' ? 'Olga Open' : 'Nora Nord',
      'member-$workspaceId': 'Test User',
    };
  }
}

/// The person's row in the business [workspaceId].
Member _member(String workspaceId) => Member(
  id: 'member-$workspaceId',
  workspaceId: workspaceId,
  userId: 'user-1',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
);

/// The open business `ws-1` lives on a connected installation.
class _OtherHost extends SelectedWorkspaceHost {
  @override
  ({String workspaceId, String source})? build() => (workspaceId: 'ws-1', source: 'https://other.example');
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Words on the panel, not on the page behind it.
Finder _onPanel(String words) => find.descendant(of: _key('access-sheet'), matching: find.textContaining(words));

/// The app at [path], with `Test Space` (`ws-1`) open and `Atelier Nord` (`ws-2`), a test business, beside it: the open one
/// keeps no log and has the negotiations, the other one the opposite.
Future<({_Calendar server, _Space space, ProviderContainer app})> _pump(
  WidgetTester tester, {
  String path = '/me/account/privacy',
  Size size = const Size(800, 2400),
}) async {
  final space = _Space(), server = _Calendar();
  final open = space.workspaces.single;
  space.workspaces.add(
    open.copyWith(
      id: 'ws-2',
      name: 'Atelier Nord',
      environment: 'dev',
      featureFlags: {
        ...open.featureFlags,
        WorkspaceFeature.dataAccessLog.dbKey: true,
        WorkspaceFeature.priceNegotiations.dbKey: false,
      },
    ),
  );
  space.myMember = _member('ws-1');
  space.extraMyMemberships.add(_member('ws-2'));
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(
          workspace: space,
          calendar: server,
          floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
        ),
        newMe(),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
  await tester.pumpAndSettle();
  return (server: server, space: space, app: ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))));
}

/// Taps what carries [key], wherever on the page it stands.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the panel names the business chosen, with its people, its log and what is on in it', (tester) async {
    final fakes = await _pump(tester);
    await _tap(tester, 'privacy-business-ws-2');
    await _tap(tester, 'privacy-who-can-see');

    expect(_onPanel('Who can see my data in Atelier Nord'), findsOneWidget);
    expect(_onPanel('Nora Nord'), findsNWidgets(2), reason: 'who sees the finances, and who looked');
    expect(_onPanel('Nora Nord, 1 other person'), findsOneWidget, reason: 'somebody without a name is not left out');
    expect(_onPanel('Olga Open'), findsNothing);
    expect(_key('access-log-log-ws-2'), findsOneWidget);
    expect(_key('access-rule-negotiations'), findsNothing, reason: 'they are off in the business chosen');
    expect(fakes.server.asked, {'ws-2'}, reason: 'the open business is not asked');
    expect(fakes.app.read(currentWorkspaceProvider).value?.id, 'ws-1');
  });

  testWidgets('the row stands with the business, and begins with the open one', (tester) async {
    final fakes = await _pump(tester);
    expect(
      find.descendant(of: _key('privacy-section-business'), matching: _key('privacy-who-can-see')),
      findsOneWidget,
    );
    await _tap(tester, 'privacy-who-can-see');
    expect(_onPanel('Who can see my data in Test Space'), findsOneWidget);
    expect(_onPanel('Olga Open'), findsNWidgets(2), reason: 'the finances and the negotiations');
    expect(_key('access-log-log-ws-1'), findsNothing, reason: 'it keeps no log');
    expect(fakes.server.asked, isNot(contains('ws-2')));
  });

  testWidgets('a rule that cannot be read says so and is read again', (tester) async {
    final fakes = await _pump(tester);
    fakes.server.unanswered = Exception('no answer');
    await _tap(tester, 'privacy-business-ws-2');
    await _tap(tester, 'privacy-who-can-see');
    expect(_key('read-failure'), findsOneWidget);
    expect(_onPanel('nobody else'), findsNothing);

    fakes.server.unanswered = null;
    await tester.tap(find.descendant(of: _key('read-failure'), matching: find.text('Try again')));
    await tester.pumpAndSettle();
    expect(_key('read-failure'), findsNothing);
    expect(_onPanel('Nora Nord, 1 other person'), findsOneWidget);
  });

  testWidgets('names that cannot be read say so and are read again', (tester) async {
    final fakes = await _pump(tester);
    fakes.space.namesFail = true;
    await _tap(tester, 'privacy-business-ws-2');
    await _tap(tester, 'privacy-who-can-see');
    expect(_key('read-failure'), findsOneWidget);
    expect(_key('access-log-log-ws-2'), findsNothing, reason: 'a look by nobody is no answer');

    fakes.space.namesFail = false;
    await tester.tap(find.descendant(of: _key('read-failure'), matching: find.text('Try again')));
    await tester.pumpAndSettle();
    expect(_key('read-failure'), findsNothing);
    expect(_onPanel('Nora Nord'), findsNWidgets(2));
  });

  testWidgets('in a business the panel names it; on the page by itself it stays as it was', (tester) async {
    final fakes = await _pump(tester, path: '/business-privacy');
    await _tap(tester, 'privacy-who-can-see');
    expect(_onPanel('Who can see my data in Test Space'), findsOneWidget);
    expect(_onPanel('Olga Open'), findsNWidgets(2));
    Navigator.of(tester.element(_key('access-sheet'))).pop();
    await tester.pumpAndSettle();

    GoRouter.of(tester.element(_key('privacy-who-can-see'))).go('/privacy');
    await tester.pumpAndSettle();
    await _tap(tester, 'privacy-who-can-see');
    expect(_onPanel('Who can see this'), findsOneWidget);
    expect(_onPanel('Olga Open'), findsNWidgets(2));
    expect(fakes.server.asked, {'ws-1'});
  });

  for (final (width, scale, language, title) in const [
    (390.0, 1.3, 'de', 'Wer meine Daten in Atelier Nord sehen kann'),
    (1366.0, 1.0, 'en', 'Who can see my data in Atelier Nord'),
  ]) {
    testWidgets('at ${width.toInt()} wide, text times $scale, in $language the panel has room', (tester) async {
      tester.platformDispatcher
        ..localesTestValue = [Locale(language)]
        ..localeTestValue = Locale(language)
        ..textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await _pump(tester, size: Size(width, 844));
      await _tap(tester, 'privacy-business-ws-2');
      await _tap(tester, 'privacy-who-can-see');
      expect(_onPanel(title), findsOneWidget);
      final box = tester.getRect(_onPanel(title));
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(width));
      expect(tester.takeException(), isNull);
    });
  }

  /// An app whose open business is on another installation than the one the person is signed in to.
  ProviderContainer elsewhere({bool filming = false}) {
    final other = FakeWorkspaceRepository.withWorkspace(), home = _Space();
    other.memberNames['admin-ws-2'] = 'Somebody else';
    final open = home.workspaces.single;
    final container = ProviderContainer(
      overrides: [
        selectedWorkspaceHostProvider.overrideWith(_OtherHost.new),
        workspaceRepositoryProvider.overrideWithValue(other),
        workspaceListRepositoryProvider.overrideWithValue(home),
        currentWorkspaceProvider.overrideWith((ref) async => open),
        myWorkspacesProvider.overrideWith((ref) async => [open.copyWith(id: 'ws-2', name: 'Atelier Nord')]),
        recordingPrivacyProvider.overrideWithValue(filming),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('the names of a business that is not open come from the installation that holds it', () async {
    final names = elsewhere().listen(memberNamesOfProvider('ws-2').future, (_, _) {});
    expect((await names.read())['admin-ws-2'], 'Nora Nord');
  });

  test('while the app is being filmed its people are invented too', () async {
    final names = elsewhere(filming: true).listen(memberNamesOfProvider('ws-2').future, (_, _) {});
    expect((await names.read())['admin-ws-2'], isNot(anyOf(isNull, 'Nora Nord')));
  });
}
