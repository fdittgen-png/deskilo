// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Going live ends where it says. In the whole app, behind the real router: a business of its own is declared real by its
// owner or co-owner, nobody else, once and only after the question, and its sample data goes first. In a pair the person
// goes over to the real side and stands on the deployment there, or on its check page while the deployment is switched
// off. Whoever finds no way reads why, and no button.
import 'dart:async';

import 'package:deskilo/app/demo_workspace_clock.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/workspace_roles_repository.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/sample_data.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/domain/workspace_role.dart';
import 'package:deskilo/features/workspace/presentation/screens/deployment_screen.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_launch_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/launch_page.dart';
import '../../helpers/mock_providers.dart';

/// A server that keeps count of what is declared, and can refuse it or keep the answer waiting.
class _Server extends FakeWorkspaceRepository {
  _Server(List<Workspace> workspaces) : super(workspaces: workspaces);

  Object? refuses;

  /// What is heard in the place of an answer, after the business was declared.
  Object? lostAnswer;
  Completer<void>? answers;
  int declared = 0;

  @override
  Future<void> setWorkspaceEnvironment(
    String workspaceId,
    WorkspaceEnvironment environment,
  ) async {
    declared++;
    await answers?.future;
    if (refuses case final error?) return Future.error(error);
    await super.setWorkspaceEnvironment(workspaceId, environment);
    if (lostAnswer case final error?) return Future.error(error);
  }
}

_Server _one({String environment = 'dev'}) => _Server([
  FakeWorkspaceRepository.withWorkspace().workspaces.single.copyWith(
    environment: environment,
  ),
]);

/// A test business and its real side; the person owns both, and Deployment is on there or not.
_Server _pair({required bool deployments, String otherSide = 'prod'}) {
  final test = _one().workspaces.single.copyWith(
    pairId: 'pair-1',
    name: 'Try-out',
  );
  final real = test.copyWith(
    id: 'ws-real',
    name: 'Corner shop',
    environment: otherSide,
    featureFlags: {
      ...test.featureFlags,
      'environmentPairs': true,
      'deployments': deployments,
    },
  );
  final server = _Server([test, real]);
  server.extraMyMemberships.add(
    server.myMember.copyWith(id: 'm-real', workspaceId: real.id),
  );
  return server;
}

/// The administrator of a business whose owner lets administrators configure it.
void _asAdministrator(_Server server) {
  server.myMember = server.myMember.copyWith(isOwner: false, isAdmin: true);
  for (final (i, w) in server.workspaces.indexed) {
    server.workspaces[i] = w.copyWith(
      rolePermissions: {
        ...w.rolePermissions,
        'admin': ['manageConfiguration', 'workspaceSettings'],
      },
    );
  }
}

final _goLive = find.byKey(const ValueKey('setup-launch-go-live'));
final _sentence = find.textContaining;

Future<void> _press(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.pumpAndSettle();
  await tester.tap(what);
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 1280.0]) {
    group('at ${width.toInt()}', () {
      final size = Size(width, 1600);

      testWidgets('one business: its owner confirms, and it is live', (
        tester,
      ) async {
        final server = _one();
        await openLaunchPage(tester, workspaces: server, size: size);
        await _press(tester, _goLive);
        expect(find.text('Declare this workspace real?'), findsOneWidget);
        await _press(tester, find.text('Declare it real'));
        expect(server.workspaces.single.environment, 'prod');
        expect(find.text('This business is live.'), findsOneWidget);
        expect(placeOf(tester), '/setup/launch');
        expect(_goLive, findsNothing);
      });

      testWidgets(
        'one business, somebody else: one line says that only its owner can do it',
        (tester) async {
          final server = _one();
          _asAdministrator(server);
          await openLaunchPage(tester, workspaces: server, size: size);
          expect(
            find.text(
              'Only the owner or a co-owner of this business can take it live.',
            ),
            findsOneWidget,
          );
          expect(_goLive, findsNothing);
        },
      );

      testWidgets(
        'a pair with Deployment on there: the person ends on the deployment of the real side',
        (tester) async {
          final server = _pair(deployments: true);
          await openLaunchPage(tester, workspaces: server, size: size);
          await _press(tester, _goLive);
          expect(find.text('Go live?'), findsOneWidget);
          await _press(tester, find.text('Continue to the deployment'));
          expect(placeOf(tester), '/deployment');
          expect(find.byType(DeploymentScreen), findsOneWidget);
          expect(find.text('Pull from Test…'), findsOneWidget);
          expect(server.declared, 0);
        },
      );

      testWidgets(
        'a pair with Deployment off there: the check page of the real side switches it on and opens it',
        (tester) async {
          final server = _pair(deployments: false);
          await openLaunchPage(tester, workspaces: server, size: size);
          await _press(tester, _goLive);
          await _press(tester, find.text('Continue to the deployment'));
          expect(placeOf(tester), '/setup/launch');
          expect(find.byType(SetupLaunchScreen), findsOneWidget);
          expect(find.text('This business is live.'), findsOneWidget);
          final deployment = find.byKey(
            const ValueKey('setup-launch-deployment'),
          );
          expect(
            tester.widget<ButtonStyleButton>(deployment).onPressed,
            isNull,
          );
          expect(
            find.text('Needs Deployments, which is switched off.'),
            findsOneWidget,
          );

          await _press(
            tester,
            find.byKey(const ValueKey('feature-needed-switch-on-deployments')),
          );
          await _press(tester, deployment);
          expect(placeOf(tester), '/deployment');
          expect(find.text('Pull from Test…'), findsOneWidget);
        },
      );

      testWidgets(
        'sample data goes first: the page says so with the way to clear it, and only then asks',
        (tester) async {
          final server = _one();
          final samples = SampleDataOnServer(
            batch: const SampleDataBatch(
              id: 'b-1',
              counts: {'members': 3, 'reservations': 12, 'ledger_entries': 2},
            ),
          );
          await openLaunchPage(
            tester,
            workspaces: server,
            sampleData: samples,
            size: size,
          );
          // At the desk the list of the guide beside the page has the same card.
          Finder here(Finder what) => find.descendant(
            of: find.byType(SetupLaunchScreen),
            matching: what,
          );
          final clear = here(find.text('Clear sample data'));
          expect(here(_sentence('still holds sample data')), findsOneWidget);
          expect(_goLive, findsNothing);
          samples.keepsIt = true;
          await _press(tester, clear);
          await _press(tester, find.byKey(const ValueKey('sample-data-clear-confirm')));
          expect(here(_sentence('Not cleared')), findsOneWidget);
          expect(_goLive, findsNothing);

          samples.keepsIt = false;
          await _press(tester, clear);
          await _press(tester, find.byKey(const ValueKey('sample-data-clear-confirm')));
          expect(here(_sentence('still holds sample data')), findsNothing);
          await _press(tester, _goLive);
          await _press(tester, find.text('Declare it real'));
          expect(find.text('This business is live.'), findsOneWidget);
        },
      );
    });
  }

  testWidgets(
    'a pair: leaving the question changes neither business nor page',
    (tester) async {
      final server = _pair(deployments: true);
      await openLaunchPage(tester, workspaces: server);
      await _press(tester, _goLive);
      await _press(
        tester,
        find.byKey(const ValueKey('setup-launch-confirm-no')),
      );
      expect(placeOf(tester), '/setup/launch');
      expect(_goLive, findsOneWidget);
      expect(server.serverDefaultWorkspaceId, 'ws-1');
    },
  );

  testWidgets(
    'a pair whose real side the person does not belong to: the reason, no button',
    (tester) async {
      final server = _pair(deployments: true);
      server.workspaces.removeLast();
      server.extraMyMemberships.clear();
      await openLaunchPage(tester, workspaces: server);
      expect(
        _sentence('has a real side that is not open to you'),
        findsOneWidget,
      );
      expect(_goLive, findsNothing);
    },
  );

  testWidgets(
    'a pair where the person may not deploy to the real side: the right that is missing, no button',
    (tester) async {
      final server = _pair(deployments: true);
      server.extraMyMemberships.first = server.extraMyMemberships.first
          .copyWith(isOwner: false, isAdmin: true);
      await openLaunchPage(tester, workspaces: server);
      expect(
        _sentence('needs the "Deploy to the real side" permission'),
        findsOneWidget,
      );
      expect(_goLive, findsNothing);
    },
  );

  testWidgets(
    'the right to deploy there may come from a role the real side made itself',
    (tester) async {
      final server = _pair(deployments: true);
      final real = server.workspaces.last;
      server.workspaces.last = real.copyWith(
        featureFlags: {...real.featureFlags, 'customRoles': true},
      );
      server.extraMyMemberships.first = server.extraMyMemberships.first
          .copyWith(isOwner: false);
      final roles = FakeWorkspaceRoles()
        ..roles.add(
          const WorkspaceRole(
            id: 'r-1',
            key: 'launcher',
            names: {'en': 'Launcher'},
            permissions: {
              WorkspacePermission.deployToProd,
              WorkspacePermission.deployToDev,
            },
          ),
        )
        ..assignments['r-1'] = ['m-real'];
      await openLaunchPage(tester, workspaces: server, roles: roles);
      await _press(tester, _goLive);
      await _press(tester, find.text('Continue to the deployment'));
      expect(placeOf(tester), '/deployment');
      expect(find.text('Pull from Test…'), findsOneWidget);
    },
  );

  testWidgets(
    'the real side says to who may not deploy there which right is missing',
    (tester) async {
      final server = _pair(deployments: false);
      _asAdministrator(server);
      server.workspaces.setAll(0, server.workspaces.reversed.toList());
      server.myMember = server.myMember.copyWith(workspaceId: 'ws-real');
      server.extraMyMemberships.clear();
      await openLaunchPage(tester, workspaces: server);
      expect(find.text('This business is live.'), findsOneWidget);
      expect(
        _sentence('needs the "Deploy to the real side" permission'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('setup-launch-deployment')),
        findsNothing,
      );
    },
  );

  testWidgets('two sides that are both tests: the open one is declared real', (
    tester,
  ) async {
    final server = _pair(deployments: true, otherSide: 'dev');
    await openLaunchPage(tester, workspaces: server);
    await _press(tester, _goLive);
    await _press(tester, find.text('Declare it real'));
    expect(server.workspaces.first.environment, 'prod');
    expect(find.text('This business is live.'), findsOneWidget);
  });

  testWidgets(
    'a business that had a chosen date stays a test: the sentence of the refusal, no button',
    (tester) async {
      final clocks = DemoWorkspaceClockRepository(now: () => kTestNow);
      await clocks.choose(
        'ws-1',
        kTestNow.add(const Duration(days: 1)),
        revision: 0,
      );
      await clocks.reset('ws-1', revision: 1);
      await openLaunchPage(tester, workspaces: _one(), clocks: clocks);
      expect(
        find.text(
          'This business had a chosen date and stays a test business. Begin for real in a new one.',
        ),
        findsOneWidget,
      );
      expect(_goLive, findsNothing);
    },
  );

  testWidgets('an active co-owner has the button of the owner', (tester) async {
    final server = _one();
    server.myMember = server.myMember.copyWith(
      isOwner: false,
      isAdmin: false,
      coOwner: CoOwnerStatus.active,
    );
    await openLaunchPage(tester, workspaces: server);
    await _press(tester, _goLive);
    await _press(tester, find.text('Declare it real'));
    expect(find.text('This business is live.'), findsOneWidget);
  });

  testWidgets(
    'a second press while the first is on its way declares nothing twice',
    (tester) async {
      final server = _one()..answers = Completer();
      await openLaunchPage(tester, workspaces: server);
      await _press(tester, _goLive);
      await tester.tap(find.text('Declare it real'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(_goLive, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Declare this workspace real?'), findsNothing);
      server.answers!.complete();
      await tester.pumpAndSettle();
      expect(server.declared, 1);
      expect(find.text('This business is live.'), findsOneWidget);
    },
  );

  for (final (said, error) in <(String, Object)>[
    (
      'You do not have the permission for this.',
      const PostgrestException(message: 'only owners may', code: DkCode.dkn01),
    ),
    ('Not saved. Try again.', StateError('no answer that could be read')),
    (
      'stays a test business',
      const PostgrestException(
        message: 'no',
        code: DkCode.dkt02,
        details: '{"reason": "stays_test"}',
      ),
    ),
    (
      'still holds sample data',
      const PostgrestException(
        message: 'clear the sample data before declaring this space production',
        code: PgCode.objectNotInPrerequisiteState,
      ),
    ),
  ]) {
    testWidgets('refused ($said): it is told, and the page stays as it was', (
      tester,
    ) async {
      final server = _one()..refuses = error;
      await openLaunchPage(tester, workspaces: server);
      await _press(tester, _goLive);
      await tester.tap(find.text('Declare it real'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));
      expect(
        find.descendant(of: find.byType(SnackBar), matching: _sentence(said)),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(server.workspaces.single.environment, 'dev');
      expect(placeOf(tester), '/setup/launch');
      expect(find.text('This business is live.'), findsNothing);
      expect(tester.widget<ButtonStyleButton>(_goLive).onPressed, isNotNull);
    });
  }

  for (final lost in [
    ClientException('Connection closed before full header was received'),
    const FormatException('Unexpected end of input'),
  ]) {
    testWidgets(
      'declared, but the answer is lost (${lost.runtimeType}): nobody is told that nothing was saved, and the page says what '
      'the business is now',
      (tester) async {
        final server = _one()..lostAnswer = lost;
        await openLaunchPage(tester, workspaces: server);
        await _press(tester, _goLive);
        await tester.tap(find.text('Declare it real'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 750));
        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: _sentence('We do not know whether it was saved'),
          ),
          findsOneWidget,
        );
        expect(_sentence('nothing was sent'), findsNothing);
        expect(_sentence('Not saved'), findsNothing);
        await tester.pumpAndSettle();
        expect(server.declared, 1);
        expect(find.text('This business is live.'), findsOneWidget);
        expect(_goLive, findsNothing);
      },
    );
  }

  testWidgets(
    'cleared, but whether anything is left cannot be read: the button stands there, and the server decides',
    (tester) async {
      final server = _one();
      await openLaunchPage(
        tester,
        workspaces: server,
        sampleData: SampleDataOnServer(
          batch: const SampleDataBatch(id: 'b-1', counts: {'members': 3}),
        )..unreadOnceCleared = true,
      );
      await _press(tester, find.text('Clear sample data').last);
      await _press(tester, find.byKey(const ValueKey('sample-data-clear-confirm')));
      expect(_sentence('still holds sample data'), findsNothing);
      await _press(tester, _goLive);
      await _press(tester, find.text('Declare it real'));
      expect(find.text('This business is live.'), findsOneWidget);
    },
  );

  testWidgets(
    'a real side without the setup guide: the person is told about the deployment, not about the guide',
    (tester) async {
      final server = _pair(deployments: false);
      final real = server.workspaces[1];
      server.workspaces[1] = real.copyWith(
        featureFlags: {...real.featureFlags, 'setupGuide': false},
      );
      await openLaunchPage(tester, workspaces: server);
      await _press(tester, _goLive);
      await _press(tester, find.text('Continue to the deployment'));
      expect(_sentence('Deployments is switched off'), findsOneWidget);
      expect(_sentence('Setup guide is switched off'), findsNothing);
    },
  );

  testWidgets(
    'whether there is sample data cannot be read: the server is asked, and decides',
    (tester) async {
      final server = _one();
      await openLaunchPage(
        tester,
        workspaces: server,
        sampleData: SampleDataOnServer()..unread = true,
      );
      await _press(tester, _goLive);
      await _press(tester, find.text('Declare it real'));
      expect(find.text('This business is live.'), findsOneWidget);
    },
  );
}
