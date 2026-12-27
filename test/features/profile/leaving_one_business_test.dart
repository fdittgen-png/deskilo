// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Leaving one of several businesses and erasing one's data there: whoever leaves one that is not open stays signed in and
// where they were, and this device keeps nothing of the one they left. Leaving the open one, or the only one, ends the session.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/cache/cache_store.dart';
import 'package:deskilo/core/storage/device_store.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/projects/providers/time_draft_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_calendar_repository.dart';
import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';

/// A server that takes the person out of a business when it erases them there.
class _Eraser extends FakeCalendarRepository {
  _Eraser(this._space);

  final FakeWorkspaceRepository _space;

  @override
  Future<void> eraseMyMembership(String workspaceId) async {
    await super.eraseMyMembership(workspaceId);
    _space.workspaces.removeWhere((w) => w.id == workspaceId);
    _space.extraMyMemberships.removeWhere((m) => m.workspaceId == workspaceId);
  }
}

/// A timer the device cannot take out.
class _Stuck extends MemoryDeviceStore {
  _Stuck() : super('timer');

  @override
  Future<void> wipe() async => throw StateError('the key store does not answer');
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

Finder _key(String key) => find.byKey(ValueKey(key));

/// The app on the privacy page of Me, in `Test Space` (`ws-1`) and, with [both], in `Atelier Nord` (`ws-2`) too; `ws-1` is
/// open unless [noneOpen]. The device keeps a timer and copies of what was read for each of them.
Future<({_Eraser server, Map<String, DeviceStore> timers, CacheStore cache, ProviderContainer app})> _pump(
  WidgetTester tester, {
  bool both = true,
  bool noneOpen = false,
  bool stuck = false,
}) async {
  final space = FakeWorkspaceRepository.withWorkspace()..myMember = _member('ws-1');
  if (both) {
    space.workspaces.add(space.workspaces.single.copyWith(id: 'ws-2', name: 'Atelier Nord'));
    space.extraMyMemberships.add(_member('ws-2'));
  }
  final server = _Eraser(space);
  final timers = <String, DeviceStore>{
    'ws-1': MemoryDeviceStore('timer'),
    'ws-2': stuck ? _Stuck() : MemoryDeviceStore('timer'),
  };
  tester.view
    ..physicalSize = const Size(800, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: space,
          calendar: server,
          floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
        ),
        newMe(),
        timeDraftStoreProvider.overrideWith((ref, workspace) => timers[workspace] ?? MemoryDeviceStore()),
        if (noneOpen) currentWorkspaceProvider.overrideWith((ref) async => null),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final app = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  final cache = app.read(cacheStoreProvider);
  for (final id in ['ws-1', 'ws-2']) {
    for (final (key, payload) in <(String, Object?)>[
      ('levels:$id', [
        {'id': 'level-$id'},
      ]),
      ('plan:level-$id', {'id': 'level-$id'}),
      ('resv:$id:2026-12-01:2026-12-31', const <Object?>[]),
      ('settings:v1:$id', const <String, Object?>{}),
    ]) {
      await cache.put(key, payload, ttl: const Duration(hours: 1));
    }
  }
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/me/account/privacy');
  await tester.pumpAndSettle();
  return (server: server, timers: timers, cache: cache, app: app);
}

/// Which copies the device keeps of the business [id].
Future<List<String>> _copies(CacheStore cache, String id) async => [
  for (final key in ['levels:$id', 'plan:level-$id', 'resv:$id:2026-12-01:2026-12-31', 'settings:v1:$id'])
    if (await cache.get(key) != null) key,
];

/// Taps what carries [key], wherever on the page it stands.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Leaves the business the page is about, through its question.
Future<void> _leave(WidgetTester tester) async {
  await _tap(tester, 'privacy-erase');
  await tester.enterText(_key('privacy-erase-phrase'), 'ERASE');
  await tester.pump();
  await tester.tap(_key('privacy-erase-confirm'));
  await tester.pumpAndSettle();
}

/// The words of the row that leaves the business.
Finder _onRow(String words) => find.descendant(of: _key('privacy-erase'), matching: find.text(words));

void main() {
  testWidgets('leaving one that is not open: signed in, the open one open, nothing of the other on the device', (tester) async {
    final fakes = await _pump(tester);
    await _tap(tester, 'privacy-business-ws-2');
    await _leave(tester);

    expect(fakes.server.erased, isTrue);
    expect(fakes.app.read(authRepositoryProvider).currentUserId, isNotNull);
    expect(fakes.app.read(currentWorkspaceProvider).value?.id, 'ws-1');
    expect(find.textContaining('Your data in Atelier Nord is erased.'), findsOneWidget);
    expect(_onRow('Leave Test Space and erase my data'), findsOneWidget, reason: 'the page is about the one that is left');
    expect(_key('privacy-business-ws-2'), findsNothing);
    expect((await fakes.app.read(myWorkspacesProvider.future)).map((w) => w.id), ['ws-1']);

    expect(await fakes.timers['ws-2']!.read(), isNull);
    expect(await fakes.timers['ws-1']!.read(), 'timer');
    expect(await _copies(fakes.cache, 'ws-2'), isEmpty);
    expect(await _copies(fakes.cache, 'ws-1'), hasLength(4), reason: 'nothing of another business goes');
  });

  testWidgets('leaving one while none is open and another remains: signed in, on the page', (tester) async {
    final fakes = await _pump(tester, noneOpen: true);
    await _tap(tester, 'privacy-business-ws-2');
    await _leave(tester);
    expect(fakes.app.read(authRepositoryProvider).currentUserId, isNotNull);
    expect(_onRow('Leave Test Space and erase my data'), findsOneWidget);
  });

  testWidgets('leaving the open one ends the session, with everything the device kept for the person', (tester) async {
    final fakes = await _pump(tester);
    await _leave(tester);
    expect(fakes.server.erased, isTrue);
    expect(fakes.app.read(authRepositoryProvider).currentUserId, isNull);
    expect(_key('privacy-erase'), findsNothing);
    expect(await fakes.timers['ws-1']!.read(), isNull);
    expect(await _copies(fakes.cache, 'ws-1'), isEmpty);
  });

  testWidgets('leaving the only one ends the session', (tester) async {
    final fakes = await _pump(tester, both: false);
    await _leave(tester);
    expect(fakes.server.erased, isTrue);
    expect(fakes.app.read(authRepositoryProvider).currentUserId, isNull);
    expect(_key('privacy-erase'), findsNothing);
  });

  testWidgets('a server that refuses takes nothing from the device and nobody off a list', (tester) async {
    final fakes = await _pump(tester);
    fakes.server.eraseFailure = Exception('refused');
    await _tap(tester, 'privacy-business-ws-2');
    await _leave(tester);
    expect(_onRow('Leave Atelier Nord and erase my data'), findsOneWidget);
    expect(fakes.app.read(authRepositoryProvider).currentUserId, isNotNull);
    expect(await fakes.timers['ws-2']!.read(), 'timer');
    expect(await _copies(fakes.cache, 'ws-2'), hasLength(4));
  });

  testWidgets('a timer the device cannot take out holds up neither the copies nor the person', (tester) async {
    final fakes = await _pump(tester, stuck: true);
    await _tap(tester, 'privacy-business-ws-2');
    await _leave(tester);
    expect(_onRow('Leave Test Space and erase my data'), findsOneWidget);
    expect(await _copies(fakes.cache, 'ws-2'), isEmpty);
  });
}
