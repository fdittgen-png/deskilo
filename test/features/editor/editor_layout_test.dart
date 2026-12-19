// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 -- the levels of the editor as a records page: a table at the desk (the row's actions in its menu), cards on
// a phone (the actions as the card's buttons); a list that could not be read is said with its "Try again", and a
// rename that failed is said and done on the next try.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/record_row_action.dart';

/// Levels whose read fails while [failLevels] and whose first [failRenames] renames fail.
class _FlakyPlans extends FakeFloorPlanRepository {
  bool failLevels = false;
  int failRenames = 0;

  @override
  Future<List<Level>> fetchLevels(String workspaceId) async {
    if (failLevels) throw StateError('the levels could not be read');
    return super.fetchLevels(workspaceId);
  }

  @override
  Future<void> renameLevel(String levelId, String name) async {
    if (failRenames > 0) {
      failRenames--;
      throw StateError('the rename was refused');
    }
    return super.renameLevel(levelId, name);
  }
}

Future<(_FlakyPlans, String)> _open(WidgetTester tester, Size size, {bool failLevels = false}) async {
  final plans = _FlakyPlans();
  final ground = await plans.createLevel('ws-1', 'Ground', 0);
  await plans.createLevel('ws-1', 'First', 1);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    // no automatic retry: the failed read stays failed until Try again
    retry: (_, _) => null,
    overrides: standardTestOverrides(floorPlan: plans),
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  // The levels fail from here on: the home before it is not this page's.
  final home = tester.element(find.byType(Scaffold).first);
  if (failLevels) {
    plans.failLevels = true;
    ProviderScope.containerOf(home).invalidate(levelsProvider);
  }
  unawaited(GoRouter.of(home).push('/editor'));
  if (failLevels) {
    // The page under it says its own failure, which never settles: the push is given its time.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  } else {
    await tester.pumpAndSettle();
  }
  return (plans, ground.id);
}

void main() {
  testWidgets('at the desk the levels are a table whose rows carry their menu', (tester) async {
    final (_, ground) = await _open(tester, const Size(1440, 900));
    expect(find.byKey(ValueKey('records-row-$ground')), findsOneWidget);
    expect(find.byKey(ValueKey('editor-level-rename-$ground')), findsNothing, reason: 'no phone card at the desk');
    expect(find.byKey(const ValueKey('editor-add-level')), findsOneWidget);
    expect(await rowOffers(tester, 'editor-level', 'up', ground), isFalse, reason: 'the first level has no way up');
    expect(await rowOffers(tester, 'editor-level', 'down', ground), isTrue);
  });

  testWidgets('on a phone each level is a card with its actions as buttons', (tester) async {
    final (_, ground) = await _open(tester, const Size(390, 844));
    expect(find.byKey(ValueKey('editor-level-rename-$ground')), findsOneWidget);
    expect(find.byKey(ValueKey('editor-level-booking-$ground')), findsOneWidget);
    expect(find.byKey(ValueKey('editor-level-up-$ground')), findsNothing);
  });

  testWidgets('levels that could not be read are said with a Try again that reads them', (tester) async {
    final (plans, ground) = await _open(tester, const Size(1440, 900), failLevels: true);
    expect(find.byKey(const ValueKey('records-failed')), findsOneWidget);
    expect(find.byKey(const ValueKey('editor-no-levels')), findsNothing, reason: 'a failed read is never an empty list');
    plans.failLevels = false;
    await tester.tap(find.byKey(const ValueKey('records-retry')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(ValueKey('records-row-$ground')), findsOneWidget);
  });

  testWidgets('a rename that failed is said, changes nothing, and goes through on the next try', (tester) async {
    final (plans, ground) = await _open(tester, const Size(1440, 900));
    plans.failRenames = 1;
    for (var attempt = 0; attempt < 2; attempt++) {
      await tapRowAction(tester, 'editor-level', 'rename', ground);
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Lobby');
      await tester.tap(find.byKey(const ValueKey('editor-rename-save')));
      await tester.pumpAndSettle();
      if (attempt == 0) {
        expect(find.text('Not saved. Try again.'), findsOneWidget);
        expect(plans.levels.firstWhere((l) => l.id == ground).name, 'Ground');
        ScaffoldMessenger.of(tester.element(find.byKey(const ValueKey('editor-add-level')))).removeCurrentSnackBar();
        await tester.pump();
      }
    }
    expect(plans.levels.firstWhere((l) => l.id == ground).name, 'Lobby');
    expect(find.text('Lobby'), findsOneWidget);
  });
}
