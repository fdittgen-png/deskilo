// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #917 — the strip that says a workspace is not real, and the one
// control that can take it away.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/presentation/demo_workspace.dart';
import 'package:deskilo/core/theme/status_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/settings_sections.dart';
import '../../helpers/which_me.dart';

Future<FakeWorkspaceRepository> _pump(
  WidgetTester tester, {
  String environment = 'dev',
  bool owner = true,
  String pairId = '',
  double width = 800,
}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] =
      workspace.workspaces[0].copyWith(environment: environment, pairId: pairId);
  if (!owner) {
    workspace.myMember = workspace.myMember.copyWith(isOwner: false);
  }
  await tester.binding.setSurfaceSize(Size(width, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...standardTestOverrides(workspace: workspace), oldMe()],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return workspace;
}

/// Opens the settings of the business and brings [what] onto the screen.
Future<void> _settingsAt(WidgetTester tester, Finder what) async {
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push('/settings'));
  await tester.pumpAndSettle();
  await showWorkspaceSettings(tester);
  await tester.scrollUntilVisible(what, 120, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(what);
  await tester.pump();
}

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at ${width.toInt()} the test side of a pair says what it holds, with real names at first', (tester) async {
      await _pump(tester, pairId: 'pair-1', width: width);
      final names = find.byKey(const ValueKey('test-side-invented-names'));
      await _settingsAt(tester, names);
      final holds = find.byKey(const ValueKey('test-side-holds'));
      expect(holds, findsOneWidget);
      expect(find.descendant(of: holds, matching: find.textContaining('No customers, no suppliers')), findsOneWidget);
      expect(tester.widget<SwitchListTile>(names).value, isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('invented names are switched on for this side, and off again', (tester) async {
    final workspace = await _pump(tester, pairId: 'pair-1');
    final names = find.byKey(const ValueKey('test-side-invented-names'));
    await _settingsAt(tester, names);
    for (final on in [true, false]) {
      await tester.tap(names);
      await tester.pumpAndSettle();
      expect(workspace.workspaces[0].featureFlags['recordingPrivacy'], on);
      expect(tester.widget<SwitchListTile>(names).value, on);
    }
  });

  testWidgets('a live side says none of it', (tester) async {
    await _pump(tester, environment: 'prod', pairId: 'pair-1');
    await _settingsAt(tester, find.byKey(const ValueKey('workspace-environment')));
    expect(find.byKey(const ValueKey('test-side-holds')), findsNothing);
    expect(find.byKey(const ValueKey('test-side-invented-names')), findsNothing);
    final kind = find.byKey(const ValueKey('workspace-environment'));
    expect(find.descendant(of: kind, matching: find.text('The invoices leaving it are owed')), findsOneWidget);
    expect(find.descendant(of: kind, matching: find.textContaining('Real')), findsNothing);
  });

  testWidgets('a development workspace carries the strip', (tester) async {
    await _pump(tester);
    expect(find.byKey(const ValueKey('development-banner')), findsOneWidget);
  });

  testWidgets('a production workspace states that actions are real', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, environment: 'prod');
    expect(find.byKey(const ValueKey('development-banner')), findsNothing);
    expect(find.byKey(const ValueKey('production-banner')), findsOneWidget);
    expect(find.textContaining('Real bookings and invoices'), findsOneWidget);
    expect(tester.getSemantics(find.textContaining('Real bookings and invoices'))
        .getSemanticsData().label, contains('Real bookings and invoices'));
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/settings'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('production-banner')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('Demo never claims synthetic actions are real', (tester) async {
    await tester.pumpWidget(const ProviderScope(
      child: DemoWorkspace(child: DeskiloApp())));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('production-banner')), findsNothing);
    expect(find.byKey(const ValueKey('development-banner')), findsNothing);
  });

  testWidgets('the strip follows the route: it is above the navigator, so '
      'a pushed screen cannot escape it', (tester) async {
    await _pump(tester);
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/settings'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('development-banner')), findsOneWidget);
  });

  testWidgets('the OWNER declares the space production, through a '
      'confirmation that says what stops happening', (tester) async {
    final workspace = await _pump(tester);
    await _settingsAt(tester, find.byKey(const ValueKey('workspace-environment-switch')));
    await tester.tap(find.byKey(const ValueKey('workspace-environment-switch')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('workspace-environment-confirm')),
        findsOneWidget);
    await tester
        .tap(find.byKey(const ValueKey('workspace-environment-confirm-yes')));
    await tester.pumpAndSettle();

    expect(workspace.lastEnvironment, 'prod');
  });

  testWidgets('#917 — the switcher paints each space its environment '
      'colour: orange for development, green for real', (tester) async {
    await _pump(tester);
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/profiles'));
    await tester.pumpAndSettle();
    final avatar = tester.widget<CircleAvatar>(
      find.byKey(const ValueKey('profile-env-ws-1')),
    );
    expect(avatar.backgroundColor, AppEnvironmentColors.development,
        reason: 'a development space is orange');
  });

  testWidgets('a plain member never sees the control — only an owner may '
      'take the development mark off the documents', (tester) async {
    await _pump(tester, owner: false);
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/settings'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('workspace-environment')), findsNothing);
    expect(find.byKey(const ValueKey('development-banner')), findsOneWidget,
        reason: 'they still see WHERE they are');
  });
}
