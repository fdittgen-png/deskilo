// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Features opened for one function (the address names it): the page shows the
// switches with that function found, once, and says why one the country does
// not offer cannot be switched on. A name this version does not know is
// ignored.
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_process.dart';
import 'package:deskilo/features/workspace/presentation/screens/features_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Pumps Features at [width] opened for [asked].
Future<void> _pump(WidgetTester tester, WorkspaceFeature? asked, {double width = 390}) async {
  SharedPreferences.setMockInitialValues({});
  await pumpApp(
    tester,
    FeaturesScreen(asked: asked),
    overrides: standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
    size: Size(width, 900),
  );
  await tester.pumpAndSettle();
}

/// What the search field under [key] holds.
String _search(WidgetTester tester, String key) => tester
    .widget<EditableText>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)))
    .controller
    .text;

void main() {
  testWidgets('on a phone and at the desk the search holds the function', (tester) async {
    await _pump(tester, WorkspaceFeature.roleManagement);
    expect(_search(tester, 'features-search'), 'Role management');
    expect(find.byKey(const ValueKey('feature-roleManagement')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, WorkspaceFeature.roleManagement, width: 1440);
    expect(_search(tester, 'records-filter'), 'Role management');
  });

  testWidgets('asked for another function while it is open, the page turns to it', (tester) async {
    for (final (width, field) in [(390.0, 'features-search'), (1440.0, 'records-filter')]) {
      await _pump(tester, WorkspaceFeature.roleManagement, width: width);
      await _pump(tester, WorkspaceFeature.vatManagement, width: width);
      expect(_search(tester, field), 'VAT management', reason: '$width');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a function the country does not offer is listed with the reason', (tester) async {
    expect(notSelectableIn('DE', const {}), contains(WorkspaceFeature.mtdSubmission));
    await _pump(tester, WorkspaceFeature.mtdSubmission);
    final tile = tester.widget<SwitchListTile>(find.byKey(const ValueKey('feature-mtdSubmission')));
    expect(tile.onChanged, isNull);
    expect(find.textContaining('Available in'), findsOneWidget);
  });

  test('an address names a function; an unknown name is ignored', () {
    expect(FeaturesScreen.locationOf(WorkspaceFeature.vatManagement), '/features?feature=vatManagement');
    expect(FeaturesScreen.featureNamed('vatManagement'), WorkspaceFeature.vatManagement);
    expect(FeaturesScreen.featureNamed('nonsense'), isNull);
    expect(FeaturesScreen.featureNamed(null), isNull);
  });

  test('the switch that keeps a function off is its own, or the nearest it needs', () {
    const child = WorkspaceFeature.roleAssignment;
    const parent = WorkspaceFeature.roleManagement;
    expect(switchKeepingOff(const {parent}, child), child);
    expect(switchKeepingOff(const {child}, child), parent);
    expect(switchKeepingOff(const {child, parent}, child), child, reason: 'withheld for another reason');
  });
}
