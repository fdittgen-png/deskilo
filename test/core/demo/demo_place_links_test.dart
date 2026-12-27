// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places of the Demo's reference business, through the real app: the cupboard of the yoga studio is a storage place that
// stands there, the list says it, and its editor opens with it. The plan knows which of its seats are meeting rooms, and a class
// room may be one of those and no chair.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_stock_ids.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/core/places/plan_places_provider.dart';
import 'package:deskilo/features/sessions/providers/session_resource_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_journey.dart';
import '../../helpers/screens/stock_items_app.dart';

/// The Demo's reference business, opened by its owner at [width] px.
Future<ProviderContainer> _open(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/stock'}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
}

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at $width px the list says that the cupboard stands in the studio, and its editor too', (tester) async {
      final container = await _open(tester, width);
      final cupboard = (await container.read(stockConfigCommandsProvider).places(demoFirstSpaceId)).singleWhere(
        (p) => p.id == DemoStockPlace.cupboard,
      );
      expect(cupboard.ownStanding?.place, (kind: 'office', id: DemoSpace.studio));
      container.read(routerProvider).go('/stock/places');
      await settleStock(tester);
      final row = find.byKey(const ValueKey('stock-place-${DemoStockPlace.cupboard}'));
      expect(find.textContaining(cupboard.standing!.path), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(row);
      await tester.tap(row);
      await settleStock(tester);
      final field = find.byKey(const ValueKey('stock-place-stands'));
      expect(find.descendant(of: field, matching: find.textContaining(cupboard.standing!.names.last)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a class room may be a meeting room of the plan, and no chair', (tester) async {
    final container = await _open(tester, 1440);
    final plan = await container.read(planPlacesProvider.future);
    final seats = plan.all.where((p) => p.kind == PlaceKind.seat);
    final meeting = seats.firstWhere((p) => p.isMeetingRoom);
    final chair = seats.firstWhere((p) => !p.isMeetingRoom);
    final rooms = container.read(sessionResourceRepositoryProvider);
    final saved = await rooms.saveRoom(demoFirstSpaceId, (name: 'Meeting', kind: '', capacity: 4, place: meeting.ref));
    expect(saved.place, meeting.ref);
    await expectLater(
      rooms.saveRoom(demoFirstSpaceId, (name: 'Chair', kind: '', capacity: 1, place: chair.ref)),
      throwsA(isA<PostgrestException>().having((e) => (e.code, e.details), 'refusal', (DkCode.dko01, 'place_seat'))),
    );
  });
}
