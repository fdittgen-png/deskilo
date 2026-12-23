// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Owners, and only owners, add, rename, reorder, delete and price levels
// in the editor. #4795: the levels are a records table; a row's actions
// are its menu at the desk, its card's buttons on a phone.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/room_rental_repository.dart';
import 'package:deskilo/features/money/domain/room_level_kind.dart';
import 'package:deskilo/features/money/domain/room_rental.dart';
import 'package:deskilo/features/money/providers/room_rental_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/navigation.dart';
import '../../helpers/record_row_action.dart';

Future<FakeFloorPlanRepository> pumpAsOwner(
  WidgetTester tester, {
  FakeFloorPlanRepository? plans,
  List<Override> also = const [],
}) async {
  plans ??= FakeFloorPlanRepository();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...standardTestOverrides(floorPlan: plans), ...also],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await switchToPlanTab(tester);
  return plans;
}

Future<void> pumpAsWorker(WidgetTester tester) async {
  final workspace = FakeWorkspaceRepository.withWorkspace()
    ..myMember = const Member(
      id: 'member-2',
      workspaceId: 'ws-1',
      userId: 'user-1',
      isAdmin: false,
      isOwner: false,
      status: MemberStatus.active,
    );
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(workspace: workspace),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await switchToPlanTab(tester);
}

void main() {
  testWidgets('owner sees the editor icon on the Plan tab and opens it',
      (tester) async {
    await pumpAsOwner(tester);

    final editorIcon = find.byIcon(Icons.design_services_outlined);
    expect(editorIcon, findsOneWidget);

    await tester.tap(editorIcon);
    await tester.pumpAndSettle();
    expect(find.text('Workspace editor'), findsOneWidget);
    expect(
      find.text('No levels yet. Add the first floor of your workspace.'),
      findsOneWidget,
    );
  });

  testWidgets('worker does not get the editor affordance', (tester) async {
    await pumpAsWorker(tester);

    expect(find.byIcon(Icons.design_services_outlined), findsNothing);
  });

  testWidgets('owner adds a level from the page bar', (tester) async {
    final plans = await pumpAsOwner(tester);
    await tester.tap(find.byIcon(Icons.design_services_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add level'));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Ground floor');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(plans.levels, hasLength(1));
    expect(plans.levels.single.name, 'Ground floor');
    expect(find.text('Ground floor'), findsOneWidget);
  });

  testWidgets('owner renames a level', (tester) async {
    final seeded = FakeFloorPlanRepository();
    await seeded.createLevel('ws-1', 'Old name', 0);
    final plans = await pumpAsOwner(tester, plans: seeded);
    await tester.tap(find.byIcon(Icons.design_services_outlined));
    await tester.pumpAndSettle();

    await tapRowAction(tester, 'editor-level', 'rename', plans.levels.single.id);
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'First floor');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(plans.levels.single.name, 'First floor');
  });

  testWidgets('owner deletes a level after confirmation', (tester) async {
    final seeded = FakeFloorPlanRepository();
    await seeded.createLevel('ws-1', 'Doomed floor', 0);
    final plans = await pumpAsOwner(tester, plans: seeded);
    await tester.tap(find.byIcon(Icons.design_services_outlined));
    await tester.pumpAndSettle();

    await tapRowAction(tester, 'editor-level', 'delete', plans.levels.single.id);
    await tester.tap(find.byKey(const ValueKey('editor-delete-confirm')));
    await tester.pumpAndSettle();

    expect(plans.levels, isEmpty);
    expect(find.text('Doomed floor'), findsNothing);
  });

  testWidgets('the form of a floor says whether it is rented from someone else, saved with the rest', (tester) async {
    final seeded = FakeFloorPlanRepository();
    await seeded.createLevel('ws-1', 'Ground floor', 0);
    final level = seeded.levels.single.id;
    final rooms = FakeRoomRentalRepository(levels: [RoomLevel(id: level, name: 'Ground floor', kind: LevelKind.own)]);
    await pumpAsOwner(
      tester,
      plans: seeded,
      also: [
        roomRentalRepositoryProvider.overrideWithValue(rooms),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      ],
    );
    await tester.tap(find.byIcon(Icons.design_services_outlined));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tapRowAction(tester, 'editor-level', 'booking', level);
    await tester.tap(find.byKey(const ValueKey('level-rented-switch')));
    await tester.pump();
    expect(rooms.levels.single.kind, LevelKind.own);
    await tester.tap(find.byKey(const ValueKey('level-booking-save')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(rooms.levels.single.kind, LevelKind.external);
    expect(find.byKey(const ValueKey('level-booking-save')), findsNothing);
  });

  testWidgets(
      'owner marks a level bookable as a whole with a half-day price '
      '(0050)', (tester) async {
    final seeded = FakeFloorPlanRepository();
    await seeded.createLevel('ws-1', 'Ground floor', 0);
    final plans = await pumpAsOwner(tester, plans: seeded);
    await tester.tap(find.byIcon(Icons.design_services_outlined));
    await tester.pumpAndSettle();

    await tapRowAction(tester, 'editor-level', 'booking', plans.levels.single.id);

    await tester.tap(find.byKey(const ValueKey('level-bookable-switch')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('level-price-field')),
      '25',
    );
    await tester.tap(find.byKey(const ValueKey('level-booking-save')));
    await tester.pumpAndSettle();

    expect(plans.levels.single.bookableAsWhole, isTrue);
    expect(plans.levels.single.priceCents, 2500);
  });

  // #4795 — the order is moved one place at a time from the row's actions
  // (it was a drag before, #667). #2010: each move is one command carrying
  // the order it was made from.
  group('level order', () {
    Future<FakeFloorPlanRepository> seedThreeLevels(WidgetTester tester) async {
      final seeded = FakeFloorPlanRepository();
      await seeded.createLevel('ws-1', 'Ground', 0);
      await seeded.createLevel('ws-1', 'First', 1);
      await seeded.createLevel('ws-1', 'Second', 2);
      final plans = await pumpAsOwner(tester, plans: seeded);
      await tester.tap(find.byIcon(Icons.design_services_outlined));
      await tester.pumpAndSettle();
      return plans;
    }

    /// Names in persisted sortOrder — what the user actually sees.
    List<String> order(FakeFloorPlanRepository plans) {
      final sorted = [...plans.levels]
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      return sorted.map((l) => l.name).toList();
    }

    String idOf(FakeFloorPlanRepository plans, String name) =>
        plans.levels.firstWhere((l) => l.name == name).id;

    testWidgets('the first level moved down twice lands last', (tester) async {
      final plans = await seedThreeLevels(tester);
      await tapRowAction(tester, 'editor-level', 'down', idOf(plans, 'Ground'));
      expect(order(plans), ['First', 'Ground', 'Second']);
      await tapRowAction(tester, 'editor-level', 'down', idOf(plans, 'Ground'));
      expect(order(plans), ['First', 'Second', 'Ground']);
      expect(await rowOffers(tester, 'editor-level', 'down', idOf(plans, 'Ground')), isFalse,
          reason: 'the last level has no way further down');
    });

    testWidgets('#2010 — a move is ONE command carrying the order it was '
        'made from', (tester) async {
      final plans = await seedThreeLevels(tester);
      await tapRowAction(tester, 'editor-level', 'up', idOf(plans, 'Second'));
      expect(plans.reorderCalls, 1);
      expect(order(plans), ['Ground', 'Second', 'First']);
      expect(find.textContaining('Nothing was saved'), findsNothing);
    });

    testWidgets('#2010 — levels moved meanwhile: nothing is saved, the '
        'member is told, and the list shows the current order',
        (tester) async {
      final plans = await seedThreeLevels(tester);
      // Another editor saved First/Ground/Second after this list was read.
      for (final (name, i) in [('First', 0), ('Ground', 1), ('Second', 2)]) {
        final idx = plans.levels.indexWhere((l) => l.name == name);
        plans.levels[idx] = plans.levels[idx].copyWith(sortOrder: i);
      }
      await tapRowAction(tester, 'editor-level', 'up', idOf(plans, 'Second'));
      expect(plans.reorderCalls, 1);
      expect(order(plans), ['First', 'Ground', 'Second'],
          reason: 'the stale save changed nothing');
      expect(find.textContaining('Nothing was saved'), findsOneWidget);
    });
  });
}
