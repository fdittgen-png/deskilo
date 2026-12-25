// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the service sheet says how a service is offered as a session only while the sessions are on: a class, an
// appointment or a course, with its usual capacity; one offered without a duration is refused under the duration field and
// nothing is stored; one with it is saved with its session facts. #3641 -- the business kind's way comes first: a studio
// lists a class first, a practice and a salon an appointment, another kind the product's order.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/widgets/service_room_kind_field.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show allServicesProvider;
import 'package:deskilo/features/money/providers/service_room_kinds_provider.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/my_business_kind_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Future<DemoMoney> _pump(WidgetTester tester,
    {required bool sessions, String? kind, double width = 800, List<Override> extra = const [], bool open = true, bool retry = true}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  await tester.pumpWidget(
    ProviderScope(
      // a read that fails stays failed until Try again, when a test asks so
      retry: retry ? null : (_, _) => null,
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
        ...extra,
      ],
      child: const DeskiloApp(),
    ),
  );
  await _settle(tester);
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/services'));
  await _settle(tester);
  if (!open) return money;
  await tester.tap(find.byKey(const ValueKey('services-new')));
  await _settle(tester);
  return money;
}

/// Lets the page, a menu or a dialog come to rest.
Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle();

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

Future<void> _offerAsClass(WidgetTester tester) async {
  await _tap(tester, _key('services-offered-as'));
  await tester.tap(find.text('A class').last);
  await _settle(tester);
}

/// The ways of offering, top to bottom, as the open menu lists them.
Future<List<String>> _menuOrder(WidgetTester tester) async {
  await _tap(tester, _key('services-offered-as'));
  const labels = ['A class', 'An appointment', 'A course'];
  final ys = {for (final l in labels) l: tester.getTopLeft(find.text(l).last).dy};
  await tester.tapAt(Offset.zero);
  await _settle(tester);
  return labels.toList()..sort((a, b) => ys[a]!.compareTo(ys[b]!));
}

/// The kinds of rooms as the sheet reads them.
Override _rooms({List<String> listed = const ['Pool', 'Studio'], Set<String> inUse = const {'Studio'}}) =>
    serviceRoomKindsProvider.overrideWith((ref, ws) async => (listed: listed, inUse: inUse));

/// Chooses [name] in the open choice [field].
Future<void> _pick(WidgetTester tester, String field, String name) async {
  await _tap(tester, _key(field));
  await tester.tap(find.text(name).last);
  await _settle(tester);
}

/// Types a new name through the last choice of [field].
Future<void> _new(WidgetTester tester, String field, String name) async {
  await _tap(tester, _key(field));
  await tester.tap(_key('$field-new').last);
  await _settle(tester);
  await tester.enterText(_key('ask-text-field'), name);
  await tester.pump();
  await tester.tap(_key('ask-text-save'));
  await _settle(tester);
}

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('a new class of a studio is preset, takes its room from the list and says when none has it, at ${width.toInt()} px',
        (tester) async {
      final money = await _pump(tester, sessions: true, kind: 'studio', width: width, extra: [_rooms()]);
      expect(find.text('A class'), findsOneWidget, reason: 'a studio offers classes');
      expect(find.text('Any room'), findsOneWidget);
      expect(_key('service-room-kind-unmet'), findsNothing);
      await tester.enterText(_key('services-name'), 'Aqua');
      await tester.enterText(_key('services-price'), '15');
      await tester.enterText(_key('services-duration'), '60');
      await _pick(tester, 'services-room-kind', 'Pool');
      expect(find.text('No room of this kind yet.'), findsOneWidget);
      expect(tester.getSize(_key('service-room-kind-choose')).height, greaterThanOrEqualTo(44));
      await _tap(tester, _key('service-room-kind-choose'));
      expect(find.byType(ServiceRoomKindDialog), findsOneWidget);
      await tester.tap(_key('service-room-kind-choice-Studio'));
      await _settle(tester);
      expect(_key('service-room-kind-unmet'), findsNothing);
      await _new(tester, 'services-level', 'Beginners');
      expect(tester.takeException(), isNull);
      await _tap(tester, _key('services-save'));
      final aqua = money.services.singleWhere((s) => s.name == 'Aqua');
      expect((aqua.session.offeredAs, aqua.session.roomKind, aqua.session.level), (ServiceOffer.klass, 'Studio', 'Beginners'));
    });
  }

  testWidgets('an appointment without a room of its kind says that it cannot be booked, one given online says nothing',
      (tester) async {
    await _pump(tester, sessions: true, kind: 'salon', extra: [_rooms()]);
    expect(find.text('An appointment'), findsOneWidget, reason: 'a salon offers appointments');
    await _new(tester, 'services-room-kind', 'Cabin');
    expect(find.text('No room of this kind: this appointment cannot be booked.'), findsOneWidget);
    await _tap(tester, _key('services-online'));
    expect(_key('service-room-kind-unmet'), findsNothing);
  });

  testWidgets('a business whose kind proposes nothing starts with no session, and a choice is never proposed over',
      (tester) async {
    await _pump(tester, sessions: true);
    expect(find.text('Not a session'), findsOneWidget);
  });

  testWidgets('kinds that could not be read are said with Try again', (tester) async {
    var fail = true;
    await _pump(tester, sessions: true, kind: 'studio', extra: [
      serviceRoomKindsProvider.overrideWith((ref, ws) async =>
          fail ? throw StateError('unreachable') : (listed: const ['Studio'], inUse: const {'Studio'})),
    ], retry: false);
    expect(_key('services-room-kind'), findsNothing);
    fail = false;
    await _tap(tester, _key('services-room-kinds-retry'));
    expect(_key('services-room-kind'), findsOneWidget);
  });

  testWidgets('the list says which service lacks a room, and its button opens the sheet; opening changes nothing', (tester) async {
    for (final width in [390.0, 1440.0]) {
      final money = await _pump(tester, sessions: true, kind: 'studio', width: width, extra: [_rooms()], open: false);
      final made = await money.commercialTerms.createService('ws-1', name: 'Aqua', priceCents: 1500,
          details: const ServiceDetails(durationMinutes: 60));
      await money.commercialTerms.updateService(made.id,
          const ServiceChange(session: ServiceSessionFacts(offeredAs: ServiceOffer.course, roomKind: 'Pool', level: 'open')));
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).invalidate(allServicesProvider);
      await _settle(tester);
      expect(find.text('No room of this kind yet.'), findsOneWidget);
      await _tap(tester, _key('service-room-kind-choose'));
      final before = money.services.singleWhere((s) => s.name == 'Aqua').session;
      await _tap(tester, _key('services-save'));
      final after = money.services.singleWhere((s) => s.name == 'Aqua').session;
      expect((after.offeredAs, after.roomKind, after.level), (before.offeredAs, before.roomKind, before.level));
      await tester.pumpWidget(const SizedBox());
    }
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
