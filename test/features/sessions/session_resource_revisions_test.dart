// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4801 -- a room or a practitioner is saved over the revision it was read at. Saved over an older one (another manager
// saved in between) it is refused as changed, nothing is written, and the sheet says so; the list is read again. Saved with
// no revision it is kept as before.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/sessions/application/session_resource_commands.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Future<void> _frames(WidgetTester tester, [int n = 10]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  InMemorySessionResources fresh() => InMemorySessionResources(offered: (_, _) async => true);

  group('the repository', () {
    test('a room moves its revision on at each change, and a change over an older one is refused as changed', () async {
      final repo = fresh();
      final room = await repo.saveRoom('ws-1', (name: 'Studio', kind: '', capacity: 10, place: null));
      expect(room.revision, 1);
      final kept = await repo.saveRoom('ws-1', (name: 'Studio', kind: '', capacity: 12, place: null), id: room.id, expectedRevision: 1);
      expect(kept.revision, 2);
      await expectLater(
        repo.saveRoom('ws-1', (name: 'Studio', kind: '', capacity: 3, place: null), id: room.id, expectedRevision: 1),
        throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dko05)),
      );
      expect((await repo.rooms('ws-1')).single.capacity, 12, reason: 'the other manager\'s change stays');
      expect((await repo.saveRoom('ws-1', (name: 'Studio', kind: '', capacity: 4, place: null), id: room.id)).revision, 3, reason: 'no revision: as before');
    });

    test('a practitioner the same way', () async {
      final repo = fresh();
      final ines = await repo.savePractitioner('ws-1', const PractitionerDraft(displayName: 'Inès'));
      await repo.savePractitioner('ws-1', const PractitionerDraft(displayName: 'Inès Morel'), id: ines.id, expectedRevision: 1);
      await expectLater(
        repo.savePractitioner('ws-1', const PractitionerDraft(displayName: 'Inès M.'), id: ines.id, expectedRevision: 1),
        throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dko05)),
      );
      expect((await repo.practitioners('ws-1')).single.displayName, 'Inès Morel');
    });
  });

  test('the commands name a change since it was read', () async {
    final repo = fresh();
    final commands = SessionResourceCommands(repo, const SystemClock());
    final room = await repo.saveRoom('ws-1', (name: 'Studio', kind: '', capacity: 10, place: null));
    await repo.saveRoom('ws-1', (name: 'Studio', kind: '', capacity: 11, place: null), id: room.id);
    final refused = await commands.saveRoom('ws-1', (name: 'Studio', kind: '', capacity: 9, place: null), id: room.id, expectedRevision: room.revision);
    expect(refused?.reason, SessionResourceProblem.changed);
  });

  testWidgets('a room changed meanwhile is not saved over: the sheet says so and the list shows the other change', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final money = DemoMoney();
    final resources = fresh();
    final room = await resources.saveRoom('ws-1', (name: 'Studio A', kind: '', capacity: 10, place: null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(money: money, sessionResources: resources),
          enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        ],
        child: const DeskiloApp(),
      ),
    );
    await _frames(tester, 20);
    unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/sessions/rooms'));
    await _frames(tester, 20);

    await tester.tap(find.byKey(ValueKey('session-room-open-${room.id}')));
    await _frames(tester);
    // another manager saves the room while this sheet is open
    await resources.saveRoom('ws-1', (name: 'Studio A', kind: '', capacity: 20, place: null), id: room.id);
    await tester.enterText(find.byKey(const ValueKey('session-room-capacity')), '14');
    await tester.ensureVisible(find.byKey(const ValueKey('session-room-save')));
    await tester.tap(find.byKey(const ValueKey('session-room-save')));
    await _frames(tester);
    expect(find.text(AppLocalizationsEn().sessionResourceChanged), findsOneWidget);
    expect((await resources.rooms('ws-1')).single.capacity, 20, reason: 'nothing was written over the other change');
  });
}
