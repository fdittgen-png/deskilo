// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's desk and somebody whom the business only invoiced so far: Hanna Weiss is not among the clients, the search of
// the booking finds her by name, and once she has a place in a class or a pass she is listed as any client. A company
// attends nothing and is not found, and whoever books for nobody finds no customer of the invoices. On a phone and on a
// wide window.
import 'package:deskilo/core/demo/data/demo_money.dart' show demoStudioMassageId;
import 'package:deskilo/core/demo/demo_clock.dart' show demoSeedNow;
import 'package:deskilo/core/demo/demo_space_ids.dart' show demoFirstSpaceId;
import 'package:deskilo/core/demo/seed/demo_class_bookings.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart' show myPermissionsProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_classes.dart';
import '../../helpers/demo_practice_owner_walk.dart';

const _hanna = 'demo-customer-weiss';

/// A class of next week with places left.
final _nextWeek = demoClassId(demoYogaFlowId, 5);

Finder _key(String k) => find.byKey(ValueKey(k));

/// Lets reads answer and transitions end; a page that waits may never settle by itself.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

/// Brings [finder] into view and taps it.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()}: the search finds her, and the booking lists her among the clients', (
      tester,
    ) async {
      final (_, container, router) = await openDemoSpaceAsOwner(tester, space: 'pezenas', size: size);
      final options = await container.read(clientBookingPortProvider).options(demoFirstSpaceId);
      final service = options.classes.singleWhere((c) => c.dates.any((d) => d.sessionId == _nextWeek));

      router.go('/sessions/customers');
      await _settle(tester);
      expect(find.byType(TextField), findsWidgets, reason: 'the clients are read');
      expect(find.text('Hanna Weiss'), findsNothing, reason: 'invoiced only so far');

      if (size.width < 600) await _tap(tester, _key('customers-more'));
      await _tap(tester, _key('customers-new-client'));
      if (_key('client-date-$_nextWeek').evaluate().isEmpty) await _tap(tester, _key('client-service-${service.name}'));
      await _tap(tester, _key('client-date-$_nextWeek'));
      final search = find.widgetWithText(TextField, "Client's name");
      await tester.enterText(search, 'lumi');
      await tester.pump(const Duration(milliseconds: 400));
      await _settle(tester);
      expect(_key('client-none'), findsOneWidget, reason: 'a company attends nothing');
      await tester.enterText(search, 'weiss');
      await tester.pump(const Duration(milliseconds: 400));
      await _settle(tester);
      await _tap(tester, _key('client-$_hanna'));
      await _tap(tester, _key('add-client-submit'));
      expect(tester.takeException(), isNull);

      router.go('/sessions/customers');
      await _settle(tester);
      await tester.enterText(find.byType(TextField).first, 'weiss');
      await _settle(tester);
      expect(find.text('Hanna Weiss'), findsWidgets, reason: 'a client from the first booking on');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an appointment lists her too, once, without a visit', (tester) async {
    final (_, container, _) = await openDemoSpaceAsOwner(tester, space: 'pezenas', size: const Size(1440, 900));
    final clients = container.read(sessionClientsPortProvider);
    final hanna = (await clients.find(demoFirstSpaceId, 'weiss')).single;
    final free = [
      for (var day = 2; day < 9; day++)
        ...await container
            .read(appointmentPortProvider)
            .freeTimes(
              demoFirstSpaceId,
              serviceId: demoStudioMassageId,
              day: demoSeedNow.add(Duration(days: day)),
            ),
    ].first;
    await clients.bookForClient(
      demoFirstSpaceId,
      requestId: 'r-hanna',
      serviceId: demoStudioMassageId,
      practitionerId: free.practitionerId,
      startsAt: free.startsAt,
      client: ExistingClient(hanna),
    );
    final listed = await container.read(deskCustomersPortProvider).read(demoFirstSpaceId);
    final row = listed.customers.singleWhere((c) => c.name == 'Hanna Weiss');
    expect(row.memberId, _hanna);
    expect(row.lastVisit, isNull);
    expect(row.holdings, isEmpty);
  });

  testWidgets('a pass sold to her lists her with the pass', (tester) async {
    final (_, container, _) = await openDemoSpaceAsOwner(tester, space: 'pezenas', size: const Size(1440, 900));
    Future<List<DeskCustomer>> listed() async => [
      for (final c in (await container.read(deskCustomersPortProvider).read(demoFirstSpaceId)).customers)
        if (c.memberId == _hanna) c,
    ];
    expect(await listed(), isEmpty, reason: 'invoiced only so far');
    final products = await container.read(sessionProductRepositoryProvider).products(demoFirstSpaceId);
    final pass = products.firstWhere((p) => p.kind == SessionProductKind.sessionPass);
    await container
        .read(deskTasksPortProvider)
        .sell(demoFirstSpaceId, requestId: 's-hanna', holderId: _hanna, productId: pass.id);
    expect((await listed()).single.holdings?.map((h) => h.name), [pass.name]);
  });

  for (final (persona, found) in const [('admin', 1), ('member', 0)]) {
    testWidgets('the $persona finds $found: the right to see the directory finds no customer', (tester) async {
      final (_, container, _) = await openDemoSpaceAsOwner(
        tester,
        space: 'pezenas',
        size: const Size(1440, 900),
        persona: persona,
      );
      expect(container.read(myPermissionsProvider), contains(WorkspacePermission.viewDirectory));
      expect(await container.read(sessionClientsPortProvider).find(demoFirstSpaceId, 'weiss'), hasLength(found));
    });
  }
}
