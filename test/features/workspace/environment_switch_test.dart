// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The switch between a real and a test business, in the settings: an active co-owner has it as the owner does, and nobody
// has a switch whose press the server would refuse.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/launch_page.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/settings_sections.dart';
import '../../helpers/which_me.dart';

/// Opens the settings of the business for an active co-owner of it, who has the rights [may] there, or the usual ones.
Future<FakeWorkspaceRepository> _settingsOfACoOwner(
  WidgetTester tester, {
  required double width,
  List<String>? may,
}) async {
  final server = oneTestBusiness();
  server.myMember = server.myMember.copyWith(
    isOwner: false,
    coOwner: CoOwnerStatus.active,
  );
  if (may != null) {
    final business = server.workspaces.single;
    server.workspaces[0] = business.copyWith(
      rolePermissions: {...business.rolePermissions, 'co_owner': may},
    );
  }
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1600);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: server),
        oldMe(),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push('/settings'));
  await tester.pumpAndSettle();
  await showWorkspaceSettings(tester);
  return server;
}

void main() {
  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'at ${width.toInt()} an active co-owner declares the business real',
      (tester) async {
        final server = await _settingsOfACoOwner(tester, width: width);
        final toggle = find.byKey(
          const ValueKey('workspace-environment-switch'),
        );
        await tester.scrollUntilVisible(
          toggle,
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(toggle);
        await tester.pump();
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('workspace-environment-confirm-yes')),
        );
        await tester.pumpAndSettle();
        expect(server.workspaces.single.environment, 'prod');
        expect(tester.widget<Switch>(toggle).value, isTrue);
      },
    );
  }

  testWidgets(
    'a co-owner who may not configure the business has no switch: the server would refuse it',
    (tester) async {
      final server = await _settingsOfACoOwner(
        tester,
        width: 390,
        may: const ['workspaceSettings'],
      );
      expect(server.myMember.actsAsOwner, isTrue);
      expect(
        find.byKey(
          const ValueKey(
            'settings-workspace-sections-workspace-settings-title',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey('workspace-environment'),
          skipOffstage: false,
        ),
        findsNothing,
      );
    },
  );
}
