// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The switch "Bookable as a whole" while the function that books whole places is switched off: it says so beside itself,
// with the way to switch it on.
import 'package:deskilo/features/editor/presentation/widgets/space_properties_sheet.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/features_screen.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/record_row_action.dart';
import '../../helpers/screens/level_canvas.dart' show cellCenter, pumpCanvas, seedOffice;

/// The words of the function that is off.
final _off = find.textContaining('level reservations is switched off');

/// Opens the properties of a room, already bookable as a whole when [bookable], for a person with [rights].
Future<void> _openSheet(
  WidgetTester tester, {
  required bool functionOn,
  Set<WorkspacePermission> rights = const {WorkspacePermission.manageConfiguration},
  bool bookable = true,
  Size size = const Size(800, 1000),
  double textScale = 1,
}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showSpacePropertiesSheet(
            context,
            title: 'Office',
            nameLabel: 'Name',
            name: 'Main room',
            bookable: bookable,
            priceCents: 0,
            keyPrefix: 'office',
          ),
          child: const Text('open'),
        ),
      ),
    ),
    size: size,
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {'levelBooking': functionOn})),
      myPermissionsProvider.overrideWithValue(rights),
    ],
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the switch says that the function is off, and leads to it and back', (tester) async {
    await pumpCanvas(
      tester,
      seed: seedOffice,
      workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: const {'levelBooking': false}),
    );
    for (var tap = 0; tap < 2; tap++) {
      await tester.tapAt(cellCenter(tester, 10, 10));
      await tester.pumpAndSettle();
    }
    expect(_off, findsNothing, reason: 'the room is not bookable as a whole');
    await tester.tap(find.byKey(const ValueKey('office-bookable-switch')));
    await tester.pumpAndSettle();
    expect(_off, findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('switched-off-switch-on')));
    await tester.pumpAndSettle();
    expect(find.byType(FeaturesScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('office-price-field')), findsOneWidget, reason: 'what was changed is still there');
  });

  testWidgets('the switch of a whole floor says it as well, on a phone with text twice as large', (tester) async {
    final plans = await pumpCanvas(
      tester,
      workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: const {'levelBooking': false}),
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    tester.view
      ..physicalSize = const Size(360, 800)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tapRowAction(tester, 'editor-level', 'booking', plans.levels.single.id);
    await tester.pumpAndSettle();
    expect(_off, findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('level-bookable-switch')));
    await tester.tap(find.byKey(const ValueKey('level-bookable-switch')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_off, findsOneWidget);
  });

  testWidgets('with the function on the switch says nothing more', (tester) async {
    await _openSheet(tester, functionOn: true);
    expect(find.byKey(const ValueKey('office-price-field')), findsOneWidget);
    expect(_off, findsNothing);
  });

  testWidgets('a person who may not switch functions reads whom to ask', (tester) async {
    await _openSheet(tester, functionOn: false, rights: const {});
    expect(find.textContaining('Ask the owner.'), findsOneWidget);
    expect(find.byKey(const ValueKey('switched-off-switch-on')), findsNothing);
  });

  for (final width in const [360.0, 1440.0]) {
    testWidgets('the words fit a page of ${width.toInt()} px with text twice as large', (tester) async {
      await _openSheet(tester, functionOn: false, size: Size(width, 800), textScale: 2);
      expect(tester.takeException(), isNull);
      expect(_off, findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('space-properties-sheet-save-office')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('space-properties-sheet-save-office')).hitTestable(), findsOneWidget);
    });
  }
}
