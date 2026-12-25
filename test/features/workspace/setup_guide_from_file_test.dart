// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way from the setup guide to the page that brings records from a file: who sees it, that it counts as no step, and
// that Back leads to the guide, which is read again.
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_guide_screen.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _row = find.byKey(const ValueKey('setup-guide-from-file'));

/// A business whose first goal has two steps, one of them done.
final _status = SetupStatus.fromJson(const {
  'first_goal': {
    'goal': 'place_booking',
    'steps': ['basics', 'places'],
    'reached': false,
  },
  'steps': [
    {'step': 'basics', 'milestone': 'bookable', 'required': true, 'state': 'ready', 'route': '/workspace-settings'},
    {'step': 'places', 'milestone': 'bookable', 'required': true, 'state': 'needs_configuration', 'route': '/editor'},
  ],
  'milestones': [
    {'milestone': 'bookable', 'applies': true, 'required': 2, 'ready': 1, 'reached': false},
  ],
});

/// Opens the guide for whoever holds [held] in a business with [features].
Future<FakeLocalSetupRepository> _open(
  WidgetTester tester, {
  Set<WorkspacePermission>? held,
  Set<WorkspaceFeature>? features,
  Size size = const Size(390, 844),
}) async {
  final setup = FakeLocalSetupRepository(status: _status);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const SetupGuideScreen()),
      GoRoute(
        path: Routes.takeOn,
        builder: (_, state) => Scaffold(appBar: AppBar(), body: Text('opened ${state.uri}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    size: size,
    router: router,
    overrides: [
      ...standardTestOverrides(localSetup: setup),
      enabledFeaturesSyncProvider.overrideWithValue(features ?? WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(held ?? WorkspacePermission.values.toSet()),
    ],
  );
  await tester.pumpAndSettle();
  return setup;
}

/// What the guide says of the first goal's steps.
String? _count(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('setup-goal-count'))).data;

void main() {
  testWidgets('the owner finds the way above the two rows of the guide, and Back leads to the guide', (tester) async {
    final setup = await _open(tester);
    await tester.ensureVisible(_row);
    await tester.pumpAndSettle();
    expect(find.descendant(of: _row, matching: find.text(_en.setupGuideFromFile)), findsOneWidget);
    expect(find.descendant(of: _row, matching: find.text(_en.featureDataTakeOnTitle)), findsOneWidget);
    double top(String page) => tester.getTopLeft(find.byKey(ValueKey('setup-guide-$page'))).dy;
    expect(top('from-file'), lessThan(top('levels')));
    expect(top('levels'), lessThan(top('launch')));

    final before = setup.statusReads;
    await tester.tap(_row);
    await tester.pumpAndSettle();
    expect(find.text('opened ${Routes.takeOn}'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(SetupGuideScreen), findsOneWidget);
    expect(setup.statusReads, greaterThan(before), reason: 'what was brought may have changed a step');
  });

  testWidgets('who may bring nothing, and a business without the function, see no way and the same count', (
    tester,
  ) async {
    await _open(tester);
    final count = _count(tester);
    expect(find.descendant(of: _row, matching: find.byType(Checkbox)), findsNothing);
    expect(
      find.descendant(of: find.byKey(const ValueKey('setup-guide-next')), matching: find.text(_en.setupGuideFromFile)),
      findsNothing,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await _open(tester, held: const {});
    expect(_row, findsNothing);
    expect(_count(tester), count);

    await tester.pumpWidget(const SizedBox.shrink());
    await _open(tester, features: WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.dataTakeOn));
    expect(_row, findsNothing);
    expect(_count(tester), count);
  });

  testWidgets('the right for one kind is enough', (tester) async {
    await _open(tester, held: const {WorkspacePermission.manageStock});
    expect(_row, findsOneWidget);
  });
}
