// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the service sheet says how a service is offered as a session only while the sessions are on: a class, an
// appointment or a course, with its usual capacity; one offered without a duration is refused under the duration field and
// nothing is stored; one with it is saved with its session facts. #3641 -- the business kind's way comes first: a studio
// lists a class first, a practice and a salon an appointment, another kind the product's order.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/widgets/service_session_fields.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/my_business_kind_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Future<DemoMoney> _pump(WidgetTester tester, {required bool sessions, String? kind}) async {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money),
        enabledFeaturesSyncProvider.overrideWithValue({
          for (final f in WorkspaceFeature.values)
            if (sessions || f != WorkspaceFeature.sessions) f,
        }),
        if (kind != null)
          myBusinessKindsProvider.overrideWith(
            (ref) async => {(await ref.watch(currentWorkspaceProvider.future))!.id: kind},
          ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/services'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('services-new')));
  await tester.pumpAndSettle();
  return money;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _offerAsClass(WidgetTester tester) async {
  await _tap(tester, _key('services-offered-as'));
  await tester.tap(find.text('A class').last);
  await tester.pumpAndSettle();
}

/// The ways of offering, top to bottom, as the open menu lists them.
Future<List<String>> _menuOrder(WidgetTester tester) async {
  await _tap(tester, _key('services-offered-as'));
  const labels = ['A class', 'An appointment', 'A course'];
  final ys = {for (final l in labels) l: tester.getTopLeft(find.text(l).last).dy};
  await tester.tapAt(Offset.zero);
  await tester.pumpAndSettle();
  return labels.toList()..sort((a, b) => ys[a]!.compareTo(ys[b]!));
}

void main() {
  test('a studio proposes a class first, a practice and a salon an appointment, another kind none', () {
    expect(firstOfferOf('studio'), ServiceOffer.klass);
    expect(firstOfferOf('practice'), ServiceOffer.appointment);
    expect(firstOfferOf('salon'), ServiceOffer.appointment);
    expect(firstOfferOf('coworking'), isNull);
    expect(firstOfferOf('a-kind-of-tomorrow'), isNull);
    expect(firstOfferOf(null), isNull);
    expect(offerChoices(null), [ServiceOffer.klass, ServiceOffer.appointment, ServiceOffer.course]);
    expect(offerChoices(ServiceOffer.appointment), [ServiceOffer.appointment, ServiceOffer.klass, ServiceOffer.course]);
    expect(offerChoices(ServiceOffer.unknown), [ServiceOffer.klass, ServiceOffer.appointment, ServiceOffer.course]);
  });

  testWidgets('a practice lists an appointment first', (tester) async {
    await _pump(tester, sessions: true, kind: 'practice');
    expect(await _menuOrder(tester), ['An appointment', 'A class', 'A course']);
  });

  testWidgets('a studio lists a class first', (tester) async {
    await _pump(tester, sessions: true, kind: 'studio');
    expect(await _menuOrder(tester), ['A class', 'An appointment', 'A course']);
  });

  testWidgets('without the sessions, the sheet says nothing of them', (tester) async {
    await _pump(tester, sessions: false);
    expect(_key('services-offered-as'), findsNothing);
  });

  testWidgets('a class without a duration is refused under the duration, and nothing is stored', (tester) async {
    final money = await _pump(tester, sessions: true);
    final before = money.services.length;
    await tester.enterText(_key('services-name'), 'Yoga');
    await tester.enterText(_key('services-price'), '15');
    await _offerAsClass(tester);
    await _tap(tester, _key('services-save'));
    expect(money.services, hasLength(before));
    expect(find.text('A service offered as a session has a duration.'), findsOneWidget);
  });

  testWidgets('a class with its duration is saved with its usual capacity', (tester) async {
    final money = await _pump(tester, sessions: true);
    await tester.enterText(_key('services-name'), 'Yoga');
    await tester.enterText(_key('services-price'), '15');
    await tester.enterText(_key('services-duration'), '60');
    await _offerAsClass(tester);
    await tester.enterText(_key('services-usual-capacity'), '12');
    await _tap(tester, _key('services-save'));
    final yoga = money.services.singleWhere((s) => s.name == 'Yoga');
    expect(yoga.session.offeredAs, ServiceOffer.klass);
    expect(yoga.session.usualCapacity, 12);
    expect(yoga.session.delivery, ServiceDelivery.onSite);
  });
}
