// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1864 C — the Features screen pump, moved out of `test/features/workspace/features_screen_test.dart`:
// the accessibility matrix, the locale walk and the other suites that
// reuse it import this helper instead of a whole test file.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../mock_providers.dart';
import '../navigation.dart' show pageScrollable;
import '../settings_sections.dart';
import '../shell_bar.dart';

Future<FakeWorkspaceRepository> pumpSettings(
  WidgetTester tester, {
  Map<String, dynamic> featureFlags = const {},
}) async {
  final workspace =
      FakeWorkspaceRepository.withWorkspace(featureFlags: featureFlags);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(workspace: workspace),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tapShellBarControl(tester, 'shell-settings-button');
  await tester.pumpAndSettle();
  await showWorkspaceSettings(tester);
  return workspace;
}

/// A surface tall enough to build a tile for every feature: the lazy list drops what is below the surface. A tile with its
/// notes takes about 170 pixels, so the height follows the registry and a new feature needs no edit here.
Size get everyFeatureSurface => Size(800, featureManifest.length * 200);

/// Opens the Features screen from the settings, on its list of switches unless [switches] is false.
Future<FakeWorkspaceRepository> pumpFeatures(
  WidgetTester tester, {
  Map<String, dynamic> featureFlags = const {},
  // The responsive matrix asks for a narrow surface; every other caller gets one that holds the whole list.
  Size? size,
  // #1327 — the screen opens on the process overview. Every caller of
  // this helper pins the switches, so it opens that view unless asked
  // not to.
  bool switches = true,
}) async {
  tester.view.physicalSize = size ?? everyFeatureSurface;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // #3619 — at the desk the features open on a records table, which reads
  // its column choice from the device's preferences.
  SharedPreferences.setMockInitialValues({});
  final workspace =
      await pumpSettings(tester, featureFlags: featureFlags);
  // #1246 — by icon, not by the English label.
  // #1339 — and bring it on stage first. The tile is far down a lazy
  // list, so on a short viewport it is simply not built and the tap
  // finds nothing. Tall viewports hid that for as long as this helper
  // has existed.
  if (!await revealInSettings(tester, find.byIcon(Icons.toggle_on_outlined))) {
    await tester.scrollUntilVisible(
      find.byIcon(Icons.toggle_on_outlined),
      200,
      scrollable: pageScrollable(),
    );
  }
  await tester.ensureVisible(find.byIcon(Icons.toggle_on_outlined));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.toggle_on_outlined));
  await tester.pumpAndSettle();
  // #3619 — the desk opens on the table, a phone on the overview: the
  // view asked for is chosen either way.
  await tester.tap(
    find.byKey(ValueKey('features-view-${switches ? 'switches' : 'processes'}')),
  );
  await tester.pumpAndSettle();
  return workspace;
}

SwitchListTile switchTitled(WidgetTester tester, String title) =>
    tester.widget<SwitchListTile>(
      find.ancestor(
        of: find.text(title),
        matching: find.byType(SwitchListTile),
      ),
    );

/// #2519 — every shipped feature is beta, and switching a beta feature ON
/// asks for consent first (#1851): accept it when it is asked, do nothing
/// when it is not. A switch OFF never asks.
Future<void> acceptOptInIfAsked(WidgetTester tester) async {
  await tester.pumpAndSettle();
  // #4876 -- switching off what others need asks first; the opt-in asks
  // when switching on. Either is answered yes.
  for (final key in ['feature-switch-off-confirm', 'feature-opt-in-confirm']) {
    final confirm = find.byKey(ValueKey(key));
    if (confirm.evaluate().isEmpty) continue;
    await tester.tap(confirm);
    await tester.pumpAndSettle();
  }
}
