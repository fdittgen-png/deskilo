// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person chose inside one workspace — the floor they browse, the plan
// spot they jumped to, the money period, a wizard in progress — is not
// carried into another workspace they switch to. The business chosen stays the
// session's until the person leaves it, loses it or signs out.
import 'dart:async';

import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/money/domain/money_face.dart';
import 'package:deskilo/features/money/providers/money_face_controller.dart';
import 'package:deskilo/features/money/providers/money_focus_controller.dart';
import 'package:deskilo/features/plan/providers/plan_focus_controller.dart';
import 'package:deskilo/features/reservations/providers/browsed_level.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/presentation/onboarding_handoff.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

class _Ws extends ActiveWorkspaceId {
  @override
  Future<String?> build() async => 'ws-a';
}

Workspace _business(String id) => Workspace(
      id: id,
      name: 'Business $id',
      countryCode: 'DE',
      currencyCode: 'EUR',
      timezone: 'Europe/Berlin',
      inviteCode: 'CODE$id',
    );

/// Three businesses; the saved default is ws-1. A profile row can be held
/// back, fail to be read, or refuse to be written.
class _Businesses extends FakeWorkspaceRepository {
  _Businesses() : super.withWorkspace() {
    workspaces.addAll([_business('ws-2'), _business('ws-3')]);
  }

  Completer<void>? profileGate;
  bool profileUnreadable = false;
  bool profileReadOnly = false;

  @override
  Future<String?> fetchDefaultWorkspaceId() async {
    await profileGate?.future;
    if (profileUnreadable) throw Exception('profile row not read');
    return super.fetchDefaultWorkspaceId();
  }

  @override
  Future<void> setDefaultWorkspaceId(String? workspaceId) async {
    if (profileReadOnly) throw Exception('profile row not written');
    return super.setDefaultWorkspaceId(workspaceId);
  }
}

/// A device memory whose write can be held back.
class _HeldMemory extends InMemoryActiveWorkspaceStore {
  final gate = Completer<void>();

  @override
  Future<void> write(String account, String? workspaceId) async {
    await gate.future;
    return super.write(account, workspaceId);
  }
}

/// The app's session as the shell keeps it: the sign-in, the list and the
/// active business are listened to for as long as it runs.
Future<ProviderContainer> _session(
  _Businesses repo, {
  FakeAuthRepository? auth,
  InMemoryActiveWorkspaceStore? memory,
}) async {
  final container = ProviderContainer(
    overrides: standardTestOverrides(
      workspace: repo,
      auth: auth ?? FakeAuthRepository.signedIn(),
      activeWorkspace: memory,
    ).cast(),
  );
  addTearDown(container.dispose);
  container
    ..listen(authStateProvider, (_, _) {})
    ..listen(myWorkspacesProvider, (_, _) {})
    ..listen(activeWorkspaceIdProvider, (_, _) {});
  await _settle(container);
  return container;
}

/// Lets every read under way answer.
Future<void> _settle(ProviderContainer container) async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
    await container.pump();
  }
}

/// What a change of the person's profile row refreshes.
Future<void> _profileRowChanged(ProviderContainer container) async {
  invalidationFor('profiles').providers.forEach(container.invalidate);
  await _settle(container);
}

String? _active(ProviderContainer container) =>
    container.read(activeWorkspaceIdProvider).value;

ActiveWorkspaceId _choose(ProviderContainer container) =>
    container.read(activeWorkspaceIdProvider.notifier);

void main() {
  test('a switch of workspace starts the session state over', () async {
    final container = ProviderContainer(
      overrides: [activeWorkspaceIdProvider.overrideWith(_Ws.new)],
    );
    addTearDown(container.dispose);
    await container.read(activeWorkspaceIdProvider.future);

    container.read(browsedLevelProvider.notifier).select('level-of-a');
    container.read(moneyFocusControllerProvider.notifier).setPeriod('2026-09');
    container.read(moneyFaceControllerProvider.notifier).show(MoneyFace.values.last);
    container.read(planFocusControllerProvider.notifier).setFocus(
        const PlanFocus(levelId: 'level-of-a', seatId: 'seat-of-a'));
    expect(container.read(browsedLevelProvider), 'level-of-a');

    container.read(activeWorkspaceIdProvider.notifier).activate('ws-b');
    await container.pump();

    expect(container.read(browsedLevelProvider), isNull);
    expect(container.read(moneyFocusControllerProvider), isNull);
    expect(container.read(moneyFaceControllerProvider), MoneyFace.statement);
    expect(container.read(planFocusControllerProvider), isNull);
  });

  // A creation and a join both end here; the profile row cannot be written,
  // so only the session's own choice can keep the business.
  for (final act in ['created', 'joined']) {
    testWidgets('a changed profile row keeps the business just $act',
        (tester) async {
      final repo = _Businesses()..profileReadOnly = true;
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Consumer(
            builder: (context, ref, _) {
              ref.watch(currentWorkspaceProvider);
              return TextButton(
                onPressed: () => runOnboardingAction(
                  context: context,
                  ref: ref,
                  action: () async {
                    repo.workspaces.add(_business('ws-new'));
                    return 'ws-new';
                  },
                ),
                child: const SizedBox(width: 40, height: 40),
              );
            },
          ),
        ),
        GoRoute(path: '/reserve', builder: (_, _) => const SizedBox()),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: standardTestOverrides(workspace: repo),
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pumpAndSettle();
      final container =
          ProviderScope.containerOf(tester.element(find.byType(TextButton)))
            ..listen(activeWorkspaceIdProvider, (_, _) {});
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
      expect(_active(container), 'ws-new');

      invalidationFor('profiles').providers.forEach(container.invalidate);
      await tester.pumpAndSettle();

      expect(repo.serverDefaultWorkspaceId, 'ws-1');
      expect(_active(container), 'ws-new');
    });
  }

  // A tapped notification and a conversation both end in activate.
  for (final way in ['a tapped notification', 'a conversation']) {
    test('a changed profile row keeps the business $way opened', () async {
      final repo = _Businesses();
      final container = await _session(repo);
      expect(_active(container), 'ws-1');

      _choose(container).activate('ws-2');
      await _profileRowChanged(container);

      expect(_active(container), 'ws-2');
      expect((await container.read(currentWorkspaceProvider.future))?.id, 'ws-2');
      expect(repo.serverDefaultWorkspaceId, 'ws-1',
          reason: 'for this session only');
    });
  }

  test('a changed profile row keeps a connected business', () async {
    const source = 'https://one.example';
    final repo = _Businesses();
    final container = await _session(repo);

    _choose(container).activateConnected('ws-elsewhere', source);
    await _profileRowChanged(container);
    // The list of this server never names it, however often it is read.
    container.invalidate(myWorkspacesProvider);
    await _settle(container);
    await _profileRowChanged(container);

    expect(_active(container), 'ws-elsewhere');
    expect(container.read(selectedWorkspaceHostProvider)?.source, source);
    expect(repo.serverDefaultWorkspaceId, 'ws-1');
  });

  test('a default saved on another device does not move this session',
      () async {
    final repo = _Businesses();
    final container = await _session(repo);

    // The start resolved ws-1; nobody chose anything here yet.
    repo.serverDefaultWorkspaceId = 'ws-3';
    await _profileRowChanged(container);
    expect(container.read(defaultWorkspaceIdProvider).value, 'ws-3');
    expect(_active(container), 'ws-1');

    await _choose(container).select('ws-2');
    repo.serverDefaultWorkspaceId = 'ws-3';
    await _profileRowChanged(container);
    expect(_active(container), 'ws-2');
  });

  test('another person starts with nothing of the first one chosen', () async {
    final auth = FakeAuthRepository.signedIn();
    final repo = _Businesses();
    final memory = InMemoryActiveWorkspaceStore();
    final container = await _session(repo, auth: auth, memory: memory);
    _choose(container).activate('ws-2');
    await _settle(container);

    await auth.signOut();
    await _settle(container);
    expect(_active(container), isNull);

    repo.serverDefaultWorkspaceId = 'ws-3';
    auth.signInAs('user-2');
    await _settle(container);
    expect(_active(container), 'ws-3');
    await _profileRowChanged(container);
    expect(_active(container), 'ws-3');
  });

  test('a business lent before a sign-out is not given to the next person',
      () async {
    final auth = FakeAuthRepository.signedIn();
    final repo = _Businesses();
    final container = await _session(repo, auth: auth);
    final active = _choose(container)..activate('ws-2');
    await auth.signOut();
    auth.signInAs('user-2');
    await _settle(container);

    active.giveBack('ws-3', account: 'user-1');
    await _settle(container);
    expect(_active(container), 'ws-1');

    active.giveBack('ws-3', account: 'user-2');
    await _settle(container);
    expect(_active(container), 'ws-3');
  });

  test('a choice still being saved at sign-out is not saved for the next person',
      () async {
    final auth = FakeAuthRepository.signedIn();
    final repo = _Businesses();
    final memory = _HeldMemory();
    final container = await _session(repo, auth: auth, memory: memory);

    final saving = _choose(container).select('ws-2');
    await auth.signOut();
    auth.signInAs('user-2');
    await _settle(container);
    memory.gate.complete();
    await saving;
    await _settle(container);

    expect(repo.serverDefaultWorkspaceId, 'ws-1');
    expect(_active(container), 'ws-1');
  });

  test('without a saved default the remembered business stays too', () async {
    final repo = _Businesses()..serverDefaultWorkspaceId = null;
    final memory = InMemoryActiveWorkspaceStore();
    await memory.write('user-1', 'ws-2');
    final container = await _session(repo, memory: memory);
    expect(_active(container), 'ws-2');

    repo.serverDefaultWorkspaceId = 'ws-3';
    await _profileRowChanged(container);
    expect(_active(container), 'ws-2');
  });

  test('a choice replaced before it is saved leaves the default to the next one',
      () async {
    final repo = _Businesses();
    final memory = _HeldMemory();
    final container = await _session(repo, memory: memory);

    final saving = _choose(container).select('ws-2');
    _choose(container).activate('ws-3');
    memory.gate.complete();
    await saving;
    await _settle(container);

    expect(_active(container), 'ws-3');
    expect(repo.serverDefaultWorkspaceId, 'ws-1');
  });

  test('a business the person lost gives way to the saved default', () async {
    final repo = _Businesses();
    final container = await _session(repo);
    _choose(container).activate('ws-2');
    await _settle(container);

    repo.workspaces.removeWhere((w) => w.id == 'ws-2');
    container.invalidate(myWorkspacesProvider);
    await _settle(container);
    expect(_active(container), 'ws-1');

    // Coming back to the list does not bring the old choice back.
    repo.workspaces.add(_business('ws-2'));
    container.invalidate(myWorkspacesProvider);
    await _settle(container);
    expect(_active(container), 'ws-1');
  });

  test('a choice made while the profile row is loading stands', () async {
    final repo = _Businesses()..profileGate = Completer<void>();
    final container = await _session(repo);
    expect(container.read(activeWorkspaceIdProvider).isLoading, isTrue);

    _choose(container).activate('ws-2');
    repo.profileGate!.complete();
    await _settle(container);
    expect(_active(container), 'ws-2');
  });

  test('a choice stands while the profile row cannot be read', () async {
    final repo = _Businesses();
    final container = await _session(repo);
    _choose(container).activate('ws-2');

    repo.profileUnreadable = true;
    await _profileRowChanged(container);
    expect(_active(container), 'ws-2');
  });
}
