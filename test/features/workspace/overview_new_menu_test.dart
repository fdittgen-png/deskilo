// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- the Overview's one main action, "New": at the desk the bar's worded
// action, on a phone the bottom bar's; its menu lists what this person may
// create, a new booking only where places are booked, and nothing at all for a
// person who may create nothing.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/ui/kit/bottom_action_bar.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

const _new = ValueKey('overview-new');

Future<ProviderContainer> _overview(
  WidgetTester tester,
  double width, {
  Set<WorkspaceFeature>? features,
  Set<WorkspacePermission>? rights,
}) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
        enabledFeaturesSyncProvider.overrideWithValue(features ?? WorkspaceFeature.values.toSet()),
        myPermissionsProvider.overrideWithValue(rights ?? WorkspacePermission.values.toSet()),
        attentionProvider.overrideWith((ref) async => const []),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  container.read(routerProvider).go(Routes.workspaceOverview);
  await tester.pumpAndSettle();
  return container;
}

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  const lines = [
    ValueKey('overview-new-new-booking'),
    ValueKey('overview-new-new-invoice'),
    ValueKey('overview-new-new-purchase'),
    ValueKey('overview-new-invite'),
  ];

  testWidgets("at the desk New is the bar's worded action and its menu lists what may be created", (tester) async {
    await _overview(tester, 1440);
    expect(find.descendant(of: find.byType(AppBar), matching: find.byKey(_new)), findsOneWidget);
    expect(find.byType(BottomActionBar), findsNothing);
    expect(find.text(en.overviewNew), findsOneWidget);
    await tester.tap(find.byKey(_new));
    await tester.pumpAndSettle();
    for (final line in lines) {
      expect(find.byKey(line), findsOneWidget, reason: '$line');
    }
    expect(find.text(en.overviewNewBooking), findsOneWidget);
  });

  testWidgets('on a phone New stands in the bottom bar and opens the same menu', (tester) async {
    await _overview(tester, 390);
    expect(find.descendant(of: find.byType(BottomActionBar), matching: find.byKey(_new)), findsOneWidget);
    await tester.tap(find.byKey(_new));
    await tester.pumpAndSettle();
    for (final line in lines) {
      expect(find.byKey(line), findsOneWidget, reason: '$line');
    }
  });

  testWidgets('a new booking opens Reserve', (tester) async {
    final container = await _overview(tester, 1440);
    await tester.tap(find.byKey(_new));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(lines.first));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(container.read(routerProvider).routeInformationProvider.value.uri.path, Routes.reserve);
  });

  testWidgets('a business without places offers no new booking', (tester) async {
    await _overview(tester, 1440, features: WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.placeBooking));
    await tester.tap(find.byKey(_new));
    await tester.pumpAndSettle();
    expect(find.byKey(lines.first), findsNothing);
    expect(find.byKey(lines[1]), findsOneWidget);
  });

  testWidgets('a person who may create nothing has no New, at the desk or on a phone', (tester) async {
    await _overview(tester, 1440, rights: const {});
    expect(find.byKey(_new), findsNothing);
    await _overview(tester, 390, rights: const {});
    expect(find.byKey(_new), findsNothing);
    expect(find.byType(BottomActionBar), findsNothing);
  });
}
