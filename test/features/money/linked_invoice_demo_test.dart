// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invoice of a linked business in the Demo, from the seller to the buyer's draft: the one that waits at the practice
// when the visitor comes, and those the visitor sends from Kessler Conseil. And back: what the practice refuses is read at the
// seller's invoice.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/linked_invoice_delivery.dart';
import 'package:deskilo/features/money/providers/linked_invoice_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';
import 'purchase_bill_form_kit.dart';

/// Lets a page of the Demo read and draw, without waiting for its endless animations.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// Opens [journey]'s visit in the business [space] on What needs you, as [persona], and answers the app's container.
Future<ProviderContainer> _visit(WidgetTester tester, DemoJourney journey, String space, DemoPersona persona) async {
  await tester.pumpWidget(const SizedBox.shrink());
  journey.root.read(demoSessionControllerProvider.notifier).viewAs(persona);
  journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': space}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  container.read(routerProvider).go('/attention');
  await _settle(tester);
  return container;
}

/// A visit in a window [width] wide.
DemoJourney _journey(WidgetTester tester, double width, DemoPersona persona) {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start(persona: persona);
  addTearDown(journey.dispose);
  return journey;
}

/// The first of [wanted], further down the page where it is not on the screen yet.
Future<Finder> _reach(WidgetTester tester, Finder wanted) async {
  for (var i = 0; i < 20 && wanted.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -200));
    await tester.pump();
  }
  expect(wanted, findsWidgets, reason: find.byType(Text).evaluate().map((e) => (e.widget as Text).data).join(' | '));
  await tester.ensureVisible(wanted.first);
  await tester.pump();
  return wanted.first;
}

/// Taps the line about the invoice [number].
Future<void> _open(WidgetTester tester, String number) async {
  await tester.tap(await _reach(tester, find.textContaining(number)));
  await _settle(tester);
}

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('what the practice refuses, its supplier reads at the invoice in the same visit at $width px', (tester) async {
      final journey = _journey(tester, width, DemoPersona.owner);
      final buyer = await _visit(tester, journey, 'practice', DemoPersona.owner);
      buyer.read(routerProvider).go('/einvoice-config');
      await _settle(tester);
      // the note that What needs you is switched off here stays until it is closed, over the last line of the inbox
      tester.stateList<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).forEach((m) => m.removeCurrentSnackBar());
      await _settle(tester);
      // the invoice that came again says from which one it differs
      expect(await _reach(tester, find.textContaining('but due on')), findsOneWidget);
      await tester.tap(await _reach(tester, find.byKey(const ValueKey('inbox-reject-demo-linked-kessler-a3'))));
      await _settle(tester);
      expect(find.byKey(const ValueKey('inbox-reject-supplier-reads')), findsOneWidget);
      await tester.enterText(
        find.descendant(of: find.byKey(const ValueKey('inbox-reject-reason')), matching: find.byType(EditableText)),
        'The workshop was cancelled',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('inbox-reject-confirm')));
      await _settle(tester);

      final seller = await _visit(tester, journey, 'freelancer', DemoPersona.member);
      for (final (id, reason) in [('kessler-a3', 'The workshop was cancelled'), ('kessler-a5', 'We agreed on 30 days')]) {
        seller.read(routerProvider).go('/invoices/$id');
        await _settle(tester);
        final told = await _reach(tester, find.byKey(const ValueKey('linked-invoice-refused-reason')));
        expect(tester.widget<Text>(told).data, startsWith(reason));
      }
    });

    testWidgets('the invoice that waits at the practice is a draft after two taps at $width px', (tester) async {
      final journey = _journey(tester, width, DemoPersona.owner);
      final container = await _visit(tester, journey, 'practice', DemoPersona.owner);
      expect(container.read(currentWorkspaceProvider).value?.id, demoPracticeSpaceId);
      await _open(tester, 'KC-2026-0003');
      expect(find.text('New account. Ask Kessler Conseil before you pay.'), findsOneWidget);
      expect(find.textContaining('FR76'), findsOneWidget);
      await tester.ensureVisible(billField('purchase-save'));
      await tester.tap(billField('purchase-save'));
      await _settle(tester);
      final purchases = journey.fixture.stores.at(DemoSpaceKey.practice).buying.purchases;
      final draft = purchases.held.single;
      expect((draft.summary.reference, draft.summary.grossCents, draft.supplierName), ('KC-2026-0003', 10800, 'Kessler Conseil'));
      expect((draft.lines.single.description, draft.lines.single.taxCents), ('Workshop preparation', 1800));
      expect(container.read(routerProvider).state.uri.path, '/money/purchases/doc/${draft.summary.id}');
      expect(billField('linked-invoice-new-account'), findsOneWidget, reason: 'whoever approves reads it too');
    });

    for (final (space, customer) in [('practice', 'kessler-customer-lindner'), ('pezenas', 'kessler-customer-atelier')]) {
      testWidgets('what the visitor sends as Kessler Conseil is at $space in the same visit at $width px', (tester) async {
        final journey = _journey(tester, width, DemoPersona.member);
        final seller = await _visit(tester, journey, 'freelancer', DemoPersona.member);
        final money = journey.fixture.space(DemoSpaceKey.freelancer).money;
        final issued = money.invoices.firstWhere((i) => i.number == 'KC-2026-0003');
        money.invoices.add(issued.copyWith(id: 'kessler-new', number: 'KC-2026-0009', memberId: customer));
        expect(
          (await seller.read(linkedInvoiceRepositoryProvider).deliver('kessler-new', 'request')).state,
          LinkedDeliveryState.delivered,
        );

        await _visit(tester, journey, space, DemoPersona.owner);
        container() => ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
        container().read(routerProvider).go('/money/purchases');
        await _settle(tester);
        await _open(tester, 'KC-2026-0009');
        expect(billField('purchase-save'), findsOneWidget);
        expect(find.textContaining('108.00'), findsWidgets);

        // the seller still reads that it was sent
        final again = await _visit(tester, journey, 'freelancer', DemoPersona.member);
        expect(await again.read(linkedInvoiceRepositoryProvider).deliveriesOf(demoFreelancerSpaceId), contains('kessler-new'));
      });
    }
  }
}
