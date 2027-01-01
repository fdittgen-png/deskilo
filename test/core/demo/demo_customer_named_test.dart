// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invoice of the Demo says who it is for and is written in one language. Its buyer is the customer of the business's own
// list, a company by the name of the company, on the list of invoices, in the head of the invoice and on its paper; and the
// line that takes a deposit off is in the language of the other words of that paper.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

/// Invoices the order of the reference business that has a paid deposit; answers its invoice.
Future<Invoice> _invoiceTheOrder(
  ProviderContainer container,
  DemoFixture fixture,
) async {
  final orders = container.read(customerOrderRepositoryProvider);
  final order = (await orders.orders(demoFirstSpaceId)).orders
      .singleWhere((o) => o.payment.deposits?.standing.isNotEmpty ?? false);
  final prepared = await orders.prepareInvoice(
    demoFirstSpaceId,
    order.id,
    serviceDate: fixture.seededAt,
    dueOn: fixture.seededAt,
  );
  final made = await orders.invoice(
    demoFirstSpaceId,
    order.id,
    draftRevision: prepared.draftRevision,
    requestId: 'the-order',
  );
  return fixture
      .space(DemoSpaceKey.home)
      .money
      .invoices
      .singleWhere((i) => i.id == made.invoiceId);
}

/// A fixed number of frames: the Demo keeps timers and streams alive.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('every invoice a business starts with names its buyer, as its own list of customers does', () {
    final fixture = DemoFixture.build();
    for (final key in DemoSpaceKey.values) {
      final customers = {
        for (final c in fixture.stores.at(key).billingCustomers.of(key.id))
          c.subjectId: c.displayName,
      };
      for (final invoice in fixture.space(key).money.invoices) {
        expect(
          invoice.memberName.trim(),
          isNotEmpty,
          reason: '${key.name} ${invoice.number}',
        );
        if (customers[invoice.memberId] case final name?) {
          // a list may write a family name in capitals
          expect(
            invoice.memberName.toLowerCase(),
            name.toLowerCase(),
            reason: '${key.name} ${invoice.number}',
          );
        }
      }
    }
  });

  test('an order invoiced in the visit is for the company, and its paper is in French throughout', () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);
    final invoice = await _invoiceTheOrder(container, fixture);
    expect(
      (invoice.memberName, invoice.memberAddress.isNotEmpty),
      ('Atelier Lumi', true),
    );
    expect(invoice.documentLanguage, 'fr');
    final paper = invoiceReportData(
      const ReportStrings(),
      invoice,
      proforma: false,
      copy: false,
      reference: ActiveTaxReference.current,
      workspace: fixture.workspaces.workspaces.firstWhere(
        (w) => w.id == demoFirstSpaceId,
      ),
    );
    expect('$paper', contains('Atelier Lumi'));
    expect('$paper', contains("Moins facture d'acompte n° "));
    expect('$paper', isNot(contains('Less deposit invoice')));
  });

  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'the list and the head of that invoice name the company at ${width.toInt()} dp',
      (tester) async {
        tester.view.physicalSize = Size(width, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final journey = DemoJourney.start();
        addTearDown(journey.dispose);
        journey.root
            .read(pendingDemoLinkProvider.notifier)
            .hold(
              const DemoLink(
                persona: DemoPersona.owner,
                workspaceId: demoFirstSpaceId,
                to: '/money/orders',
              ),
            );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: journey.root,
            child: const DeskiloRoot(),
          ),
        );
        await demoOpened(tester);
        final app = ProviderScope.containerOf(
          tester.element(find.byType(DeskiloApp)),
        );
        final invoice = await _invoiceTheOrder(app, journey.fixture);
        // the sheet that invoices an order has the lists read again; the repository alone does not
        app.invalidate(invoicesProvider);
        app.read(routerProvider).go('/invoices/${invoice.id}');
        await _frames(tester);
        expect(find.textContaining(invoice.number), findsWidgets);
        expect(
          find.textContaining('Atelier Lumi'),
          findsWidgets,
          reason: 'the head of the invoice',
        );
        app.read(routerProvider).go('/invoices');
        await _frames(tester);
        // the page opens on the customers; the numbers stand in the list of the invoices
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('invoicing-view')),
            matching: find.text('Invoices'),
          ),
        );
        await _frames(tester);
        expect(find.textContaining(invoice.number), findsWidgets);
        expect(
          find.textContaining('Atelier Lumi'),
          findsWidgets,
          reason: 'the list',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
