// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4096 — `/money/cash` at the desk forwards, by design (#3926), to the first
// Cash door the person may open: the status page while the space shows it,
// otherwise the purchases. Nobody is refused: an administrator lands on a
// page of theirs, and they are told why it is not the page they asked for. A
// phone keeps the cash page and says nothing. The router's golden records the
// forwarding as a `@desk` line.
import 'dart:async';

import 'package:deskilo/app/entry_resumption.dart';
import 'package:deskilo/core/demo/data/auth_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/ui/open_modal.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/router_paths.dart';

/// The app of an administrator in a window of [size], with the status page on
/// or off.
Future<({GoRouter router, BuildContext context})> _admin(
  WidgetTester tester, {
  required Size size,
  bool status = true,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {
      WorkspaceFeature.workspaceStatus.dbKey: status,
      WorkspaceFeature.purchases.dbKey: true,
    },
  );
  repo.myMember = repo.myMember.copyWith(isAdmin: true, isOwner: false);
  return bootRouter(
    tester,
    auth: FakeAuthRepository.signedIn(),
    workspace: repo,
  );
}

/// Where the cash page's address leads an administrator.
Future<String> _cashAsAdmin(
  WidgetTester tester, {
  required Size size,
  required bool status,
}) async => resolveRoute(
  await _admin(tester, size: size, status: status),
  '/money/cash',
);

/// The cash page opened on a tablet held upright.
Future<GoRouter> _openCash(WidgetTester tester) async {
  final app = await _admin(tester, size: const Size(800, 1280));
  app.router.go('/money/cash');
  await tester.pumpAndSettle();
  return app.router;
}

/// Turns the tablet: its window is now wide enough for the desk.
Future<void> _turn(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  await tester.pumpAndSettle();
}

/// The address of the page on top.
String _on(GoRouter router) =>
    router.routerDelegate.currentConfiguration.last.matchedLocation;

void main() {
  testWidgets('at the desk an administrator lands on the status page', (
    tester,
  ) async {
    expect(
      await _cashAsAdmin(tester, size: const Size(1440, 900), status: true),
      '/money/status',
    );
  });

  testWidgets('with the status page off, on the purchases', (tester) async {
    expect(
      await _cashAsAdmin(tester, size: const Size(1440, 900), status: false),
      '/money/purchases',
    );
  });

  testWidgets('on a phone the cash page opens', (tester) async {
    expect(
      await _cashAsAdmin(tester, size: const Size(390, 844), status: true),
      '/money/cash',
    );
  });

  group('who asks for the cash page', () {
    const said = 'In a wide window Cash has no page of its own: the menu lists what it holds.';

    for (final width in const [1280.0, 1440.0]) {
      testWidgets('at ${width.toInt()} is told why they are elsewhere, on that page only', (tester) async {
        final app = await _admin(tester, size: Size(width, 900));
        app.router.go('/money/cash');
        await tester.pumpAndSettle();
        expect(_on(app.router), '/money/status');
        expect(find.text(said), findsOneWidget);
        expect(tester.takeException(), isNull);
        app.router.go('/money/purchases');
        await tester.pumpAndSettle();
        expect(find.text(said), findsNothing);
      });
    }

    for (final width in const [390.0, 820.0]) {
      testWidgets('at ${width.toInt()} has it, and is told nothing', (tester) async {
        final app = await _admin(tester, size: Size(width, 900));
        app.router.go('/money/cash');
        await tester.pumpAndSettle();
        expect(_on(app.router), '/money/cash');
        expect(find.byType(SnackBar), findsNothing);
      });
    }
  });

  group('a cash page that is open when the tablet is turned', () {
    testWidgets('stays, and so does the form over it', (tester) async {
      final router = await _openCash(tester);
      unawaited(
        showAppDialog<void>(
          context: router.routerDelegate.navigatorKey.currentContext!,
          builder: (_) => const AlertDialog(title: Text('open form')),
        ),
      );
      await tester.pumpAndSettle();
      await _turn(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('open form'), findsOneWidget);
      expect(_on(router), '/money/cash');
    });

    testWidgets('still hears the answer of a page opened from it', (
      tester,
    ) async {
      final router = await _openCash(tester);
      String? answer;
      unawaited(
        router
            .push<String>('/money/purchases')
            .then((given) => answer = given),
      );
      await tester.pumpAndSettle();
      await _turn(tester);
      expect(_on(router), '/money/purchases');
      router.pop('done');
      await tester.pumpAndSettle();
      expect(answer, 'done');
      expect(_on(router), '/money/cash');
    });

    testWidgets('stays when the router asks again', (tester) async {
      final router = await _openCash(tester);
      await _turn(tester);
      reaskRedirect(router);
      await tester.pumpAndSettle();
      expect(_on(router), '/money/cash');
    });
  });
}
