// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the business sets up to hire its rooms out: a room opens its own rate card for whoever prices it, and a
// practitioner's record names the customer their rooms are invoiced to, changed in a sheet. In a panel of 220 px the card
// reads whole in German and French, where its button is longest.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/space_rental/rate_card_task.dart';
import 'package:deskilo/app/space_rental/room_rate_card.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/space_rental_repository.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/space_rental_providers.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_resources.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_room_hire.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_room_reservations.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/presentation/widgets/session_room_hire_customer_card.dart';
import 'package:deskilo/features/sessions/providers/session_room_hire_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// A business that hires its rooms out, with the customers its practitioners are linked to in [links].
InMemorySessionRoomHire _hire(RoomHireStore links) => InMemorySessionRoomHire(
  reservations: InMemorySessionRoomReservations(
    rooms: (_) async => const [],
    caller: (_) => (manages: true, reserves: false, practitionerId: null),
    now: () => kTestNow,
    wall: (at) => at.toUtc(),
  ),
  store: links,
  caller: (_) => (manages: true, reserves: false, practitionerId: null),
  finance: (_) => true,
  lines: (_) async => const [],
  rules: (_) => null,
  now: () => kTestNow,
);

BillingParty _customer(String id, String company) =>
    BillingParty(subjectId: id, revision: 1, draft: BillingPartyDraft(company: company));

FakeBillingCustomerRepository _customers() => FakeBillingCustomerRepository()
  ..seed('ws-1', _customer('c-yoga', 'Yoga Brandt'))
  ..seed('ws-1', _customer('c-atelier', 'Atelier Lumi'));

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

const _owner = {WorkspacePermission.manageServices, WorkspacePermission.viewFinances, WorkspacePermission.issueInvoices};

/// The page [route] of the business for whoever holds [permissions].
Future<void> _pump(WidgetTester tester, Size size, String route, {Set<WorkspacePermission> permissions = _owner}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      ...standardTestOverrides(
        sessionResources: InMemorySessionResources(
          offered: (_, _) async => true,
          rooms: const {'ws-1': [SessionRoom(id: 't', name: 'Treatment room', kind: 'Treatment')]},
          practitioners: const {'ws-1': [SessionPractitioner(id: 'emil', displayName: 'Emil Brandt')]},
        ),
      ),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(permissions),
      openRoomRateCardFromApp,
      spaceRentalRepositoryProvider.overrideWithValue(FakeSpaceRentalRepository()),
    ],
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route));
  await tester.pumpAndSettle();
}

/// The card alone, [width] wide, in [locale].
Future<void> _card(WidgetTester tester, RoomHireStore links, {double width = 220, String locale = 'en'}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      ...standardTestOverrides(sessionRoomReservations: _hire(links)),
      billingCustomerRepositoryProvider.overrideWithValue(_customers()),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(_owner),
    ],
    child: MaterialApp(
      locale: Locale(locale),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: const SessionRoomHireCustomerCard(workspaceId: 'ws-1', practitionerId: 'emil', name: 'Emil Brandt'),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('a room opens its rate card at ${size.width.toInt()}', (tester) async {
      await _pump(tester, size, Routes.sessionRooms);
      final app = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
      expect(app.read(openRoomRateCardProvider), openRoomRateCard);
      await _tap(tester, _key('session-room-rates-t'));
      expect(find.byType(RateCardTask), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('who does not see the finances is offered no prices and no customer', (tester) async {
    await _pump(tester, const Size(390, 844), Routes.sessionRooms, permissions: {WorkspacePermission.manageServices});
    expect(_key('session-room-open-t'), findsOneWidget);
    expect(_key('session-room-rates-t'), findsNothing);
  });

  testWidgets('a practitioner is linked to a customer, and unlinked', (tester) async {
    final links = RoomHireStore();
    await _card(tester, links, width: 600);
    expect(find.textContaining('No customer yet'), findsOneWidget);
    await _tap(tester, _key('room-hire-customer-choose'));
    await _tap(tester, _key('room-hire-customer-field'));
    expect(tester.getTopLeft(find.text('Atelier Lumi').last).dy, lessThan(tester.getTopLeft(find.text('Yoga Brandt').last).dy),
        reason: 'by name');
    await tester.tap(find.text('Yoga Brandt').last);
    await tester.pumpAndSettle();
    await _tap(tester, _key('room-hire-customer-save'));
    expect(links.customers, {'emil': 'c-yoga'});
    expect(tester.widget<Text>(_key('room-hire-customer-state')).data, 'Yoga Brandt');

    await _tap(tester, _key('room-hire-customer-choose'));
    await _tap(tester, _key('room-hire-customer-field'));
    await tester.tap(find.text('Nobody').last);
    await tester.pumpAndSettle();
    await _tap(tester, _key('room-hire-customer-save'));
    expect(links.customers, isEmpty);
  });

  testWidgets('a customer no longer used is offered only while it is the one held', (tester) async {
    await _card(tester, RoomHireStore(), width: 600);
    const card = SessionRoomHireCustomerCard(workspaceId: 'ws-1', practitionerId: 'emil', name: 'Emil Brandt');
    final all = [
      const BillingParty(subjectId: 'c-old', revision: 1, draft: BillingPartyDraft(company: 'Old Loft'), archived: true),
      _customer('c-yoga', 'Yoga Brandt'),
    ];
    for (final held in ['c-old', null]) {
      final context = tester.element(find.byType(SessionRoomHireCustomerCard));
      unawaited(SessionRoomHireCustomerCard.choose(context, card, all, held));
      await tester.pumpAndSettle();
      await _tap(tester, _key('room-hire-customer-field'));
      expect(find.text('Old Loft'), held == null ? findsNothing : findsWidgets);
      expect(find.text('Yoga Brandt'), findsWidgets);
      Navigator.of(tester.element(find.text('Yoga Brandt').last)).pop();
      await tester.pumpAndSettle();
      Navigator.of(tester.element(_key('room-hire-customer-save'))).pop();
      await tester.pumpAndSettle();
    }
  });

  for (final locale in ['de', 'fr']) {
    testWidgets('in 220 px the card reads whole in $locale', (tester) async {
      await _card(tester, RoomHireStore(), locale: locale);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(_key('room-hire-customer-choose')).width, greaterThan(150));
    });
  }
}
