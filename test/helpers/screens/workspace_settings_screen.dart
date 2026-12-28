// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Shared pump/fixtures that used to live in workspace_settings_screen_test.dart and were borrowed by
// importing that test file (#2601). Moved verbatim.

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/members/domain/whatsapp_group.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../demo_money.dart';
import '../fake_floor_plan_repository.dart';
import '../go_route.dart';
import '../mock_providers.dart';
import '../section_jump.dart';
import '../settings_sections.dart';
import '../shell_bar.dart';
import '../workspace_settings_groups.dart';

Future<FakeWorkspaceRepository> pumpWorkspaceSettings(
  WidgetTester tester, {
  FileSaver? saver,
  FakeFloorPlanRepository? floorPlan,
  FakeWorkspaceRepository? repository,
  DemoMoney? money,
  FakeDirectoryRepository? directory,
  bool settle = true,
  bool expand = true,
  String section = 'general',
  bool reports = false,
  Size size = const Size(800, 4600),
  Locale? deviceLocale,
  WhatsappGroupRepository? whatsappGroups,
  bool byRoute = false,
}) async {
  // The settings form grew past the default 800px test viewport (#155,
  // three more payment fields in #192, the WhatsApp-group section in
  // #231); a taller view keeps every field + Save built without
  // scrolling.
  // 0049 added the invitation-template section — grow again.
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  // #3617 — the reports are a records table at the desk, and a records
  // table reads its saved columns from the device's preferences.
  if (reports) SharedPreferences.setMockInitialValues({});
  final workspace = repository ?? FakeWorkspaceRepository.withWorkspace();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: workspace,
          floorPlan: floorPlan,
          money: money,
          directory: directory,
          deviceLocale: deviceLocale,
          whatsappGroups: whatsappGroups,
        ),
        if (saver != null) fileSaverProvider.overrideWithValue(saver),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  if (byRoute) {
    // #4038 — by its route, so the screen is the same in every language.
    await goToRoute(tester, reports ? '/reports' : '/workspace-settings');
  } else {
    await tapShellBarControl(tester, 'shell-settings-button');
    await tester.pumpAndSettle();
    await showWorkspaceSettings(tester);
    await revealInSettings(tester, find.text('Workspace'));
    await tester.ensureVisible(find.text('Workspace'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Workspace'));
  }
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // #1563 — a read still in flight leaves a spinner on screen, and a
    // spinner never settles.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
  if (reports) {
    if (!byRoute) {
      await tapSection(tester, 'workspace-section-payments');
      await tester.pumpAndSettle();
      final reportsLink = find.descendant(
        of: find.byKey(const Key('workspaceSettingsReports')),
        matching: find.text('Reports'),
      );
      await tester.ensureVisible(reportsLink);
      await tester.pumpAndSettle();
      await tester.tap(reportsLink);
      await tester.pumpAndSettle();
    }
    final documents = find.byKey(const ValueKey('workspace-section-documents'));
    if (documents.evaluate().isEmpty) {
      // #3617 — at the desk the reports are a table, and the document tools
      // sit under it: open them, so the same content is measured.
      final tools = find.byKey(const ValueKey('reports-tools'));
      await tester.ensureVisible(tools);
      await tester.pumpAndSettle();
      await tester.tap(tools);
      await tester.pumpAndSettle();
    } else {
      await tester.ensureVisible(documents);
      await tester.pumpAndSettle();
      await tester.tap(documents);
      await tester.pumpAndSettle();
      expect(documents.hitTestable(), findsOneWidget);
    }
  } else {
    expect(find.byType(WorkspaceSettingsScreen), findsOneWidget);
    if (expand) await openWorkspaceSettingsGroups(tester, ids: [section]);
  }
  return workspace;
}
