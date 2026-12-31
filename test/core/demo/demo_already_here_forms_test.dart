// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Each of the five forms that ask who is here already finds somebody in the Demo's first business, with what a visitor can
// type from its lists: the form of a new customer, member, client at the desk, teacher and supplier.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/desk_appointments/book_for_client_page.dart';
import 'package:deskilo/core/demo/data/demo_money.dart' show demoStudioMassageId;
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/already_here_port.dart';
import '../../helpers/demo_journey.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// The customer of the Demo whose e-mail address stands in the list of customers.
const _hanna = 'demo-customer-weiss';

/// The Demo as its owner sees it, opened at [location], and the container its pages read.
Future<ProviderContainer> _open(WidgetTester tester, String location) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/reserve'}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go(location);
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
}

/// How many customers the business has.
Future<int> _customers(ProviderContainer demo) async =>
    (await demo.read(billingCustomerRepositoryProvider).fetch(demoFirstSpaceId)).length;

void main() {
  testWidgets('a new customer: the e-mail address of Hanna Weiss finds her, and taking her makes no second one', (tester) async {
    final demo = await _open(tester, Routes.moneyCustomers);
    final before = await _customers(demo);
    await pressKey(tester, 'billing-customer-add');
    await leaveField(tester, 'billing-customer-email', 'hanna.weiss@example.test');
    expect(find.text('Probably the same'), findsOneWidget);
    expect(find.textContaining('Hanna WEISS is here already: customer'), findsOneWidget);
    await pressKey(tester, 'already-here-take-$_hanna');
    expect(_key('billing-customer-save'), findsNothing);
    expect(await _customers(demo), before);
  });

  testWidgets('a new member: the same address finds the customer, and taking her opens her record', (tester) async {
    await _open(tester, Routes.membersManaged);
    await leaveField(tester, 'personal-info-email', 'hanna.weiss@example.test');
    expect(find.text('Probably the same'), findsOneWidget);
    await pressKey(tester, 'already-here-take-$_hanna');
    expect(_key('personal-info-email'), findsNothing);
    expect(find.textContaining('Hanna WEISS'), findsWidgets);
  });

  testWidgets('a new client at the desk: the name alone is said, and she can be taken', (tester) async {
    await _open(tester, '${Routes.sessionAppointmentForClient}?${BookForClientPage.serviceQuery}=$demoStudioMassageId');
    await pressKey(tester, 'client-new');
    await tester.enterText(find.widgetWithText(TextField, 'First name'), 'Hanna');
    await tester.enterText(find.widgetWithText(TextField, 'Last name'), 'Weiss');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.textContaining('Hanna WEISS is here already'), findsOneWidget);
    expect(_key('already-here-other-$_hanna'), findsNothing);
    await pressKey(tester, 'already-here-take-$_hanna');
    expect(find.text('Client: Hanna WEISS'), findsOneWidget);
  });

  testWidgets('a new teacher: the name of Tom Vidal finds him, and taking him opens his own sheet', (tester) async {
    final demo = await _open(tester, Routes.sessionPractitioners);
    final tom = (await demo.read(sessionResourceRepositoryProvider).practitioners(demoFirstSpaceId))
        .singleWhere((t) => t.displayName == 'Tom Vidal');
    await pressKey(tester, 'session-practitioner-add');
    await leaveField(tester, 'session-practitioner-name', 'Tom Vidal');
    expect(find.text('Tom Vidal is here already: teaches here'), findsOneWidget);
    await pressKey(tester, 'already-here-take-${tom.id}');
    expect(find.text(tom.publicLines), findsWidgets);
    expect(_key('already-here-${tom.id}'), findsNothing);
  });

  testWidgets('a new supplier: the VAT number of the landlord finds them, and taking them makes no second one', (tester) async {
    final demo = await _open(tester, Routes.moneySuppliers);
    Future<int> suppliers() async => (await demo.read(supplierRepositoryProvider).fetchSuppliers(demoFirstSpaceId)).length;
    final before = await suppliers();
    await pressKey(tester, 'supplier-add');
    await leaveField(tester, 'supplier-tax-id', 'FR40303265045');
    expect(find.text('Probably the same'), findsOneWidget);
    expect(find.text('SCI Les Remparts is here already: supplier'), findsOneWidget);
    await pressKey(tester, 'already-here-take-demo-supplier-landlord');
    expect(find.text('gestion@remparts.example'), findsOneWidget);
    expect(await suppliers(), before);
  });
}
