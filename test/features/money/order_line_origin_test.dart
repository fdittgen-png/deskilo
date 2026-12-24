// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The quote line each order line came from, as the issuer sees it: the order's JSON gives the origins by line
// identity, the editor's line row and the order's page name the quote and the quote's own line number in the line's
// facts area, and renumbering or moving the lines (by the business's step) never moves a link to another line.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_missing_text.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/open_line.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

StandaloneLine _line(String description, String id, String no) =>
    StandaloneLine(
      description: description,
      quantity: '2',
      unitCode: 'piece',
      unitLabel: 'pc',
      unEceCode: 'C62',
      unitPrice: '10',
      lineId: id,
      lineNo: no,
    );

/// The accepted quote QUO-0009: three lines numbered 0010, 0020 and 0030.
final DemoQuoteForOrder _quote = (
  subjectId: 'c-1',
  reference: 'QUO-0009',
  revision: 1,
  lines: [
    _line('Aprons', 'q-1', '0010'),
    _line('Mugs', 'q-2', '0020'),
    _line('Tea towels', 'q-3', '0030'),
  ],
  customerReference: '',
  notes: '',
  termsProfileId: null,
  wantedOn: null,
);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(
    company: 'Atelier Lumi',
    city: 'Pezenas',
    countryCode: 'FR',
  ),
);

/// Opens [screen], then makes order-1 from the accepted quote QUO-0009 and lets the screen read it.
Future<({FakeCustomerOrderRepository orders, String workspaceId})> _open(
  WidgetTester tester,
  Widget screen,
) async {
  // tall enough for three lines with their day fields and the actions under them
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final orders = FakeCustomerOrderRepository(
    clock: () => DateTime(2026, 11, 21),
  )..quoteOf = (_, _) => _quote;
  final customers = FakeBillingCustomerRepository();
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => screen)],
    ),
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      // these pages are reached with the customers' feature on
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.issueInvoices,
        WorkspacePermission.viewFinances,
      }),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(
    tester.element(find.byType(Scaffold).first),
  );
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  customers.seed(workspaceId, _lumi);
  expect((await orders.fromQuote(workspaceId, 'quote-9')).orderId, 'order-1');
  container
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(
      customerOrderProvider((workspaceId: workspaceId, orderId: 'order-1')),
    );
  await _settle(tester);
  return (orders: orders, workspaceId: workspaceId);
}

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The text of line [index]'s origin fact in the editor.
String _fact(WidgetTester tester, int index) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(ValueKey('order-line-$index-from-quote')),
        matching: find.byType(Text),
      ),
    )
    .data!;

/// The number field of line [index] of the editor.
String _number(WidgetTester tester, int index) => tester
    .widget<TextField>(
      find.descendant(
        of: find.byKey(ValueKey('order-line-$index-no')),
        matching: find.byType(TextField),
      ),
    )
    .controller!
    .text;

void main() {
  test('the origins are read by line identity; a kind this app does not know, and a server before them, give none', () {
    final read = lineOriginsOf(
      JsonReader.of({
        'line_origins': {
          'l-1': {
            'kind': 'quote',
            'id': 'q',
            'revision': 2,
            'line_id': 'ql-1',
            'quote_reference': 'QUO-1',
            'quote_line_no': '0020',
            'inferred': true,
          },
          'l-2': {
            'kind': 'contract',
            'id': 'c',
            'revision': 1,
            'line_id': 'cl-1',
          },
        },
      }),
    );
    expect(read.keys, ['l-1']);
    final origin = read['l-1']!;
    expect(
      (
        origin.quoteId,
        origin.revision,
        origin.quoteLineId,
        origin.quoteReference,
        origin.quoteLineNo,
        origin.inferred,
      ),
      ('q', 2, 'ql-1', 'QUO-1', '0020', true),
    );
    expect(lineOriginsOf(JsonReader.of(<String, Object?>{})), isEmpty);
  });

  test('a refused origin is said in words, never as its key', () {
    expect(
      salesDocumentMissingList(_en, ['line_2_origin']),
      _en.standaloneInvoiceMissingLine('2', _en.lineOriginKept),
    );
  });

  testWidgets(
    'each line of the editor names its quote line; Renumber and a move leave every link on its line',
    (tester) async {
      final setup = await _open(
        tester,
        const CustomerOrderEditorScreen(orderId: 'order-1'),
      );
      expect(
        [for (var i = 0; i < 3; i++) _number(tester, i)],
        ['0010', '0020', '0030'],
      );
      for (final (i, no) in ['0010', '0020', '0030'].indexed) {
        await openLine(tester, i);
        expect(_fact(tester, i), _en.lineFromQuote('QUO-0009', no));
      }
      // the first line moves down: it takes the second place and a number between its neighbours, and its link goes along
      await tester.ensureVisible(
        find.byKey(const ValueKey('order-line-0-down')),
      );
      await tester.tap(find.byKey(const ValueKey('order-line-0-down')));
      await _settle(tester);
      expect(
        [for (var i = 0; i < 3; i++) _number(tester, i)],
        ['0020', '0025', '0030'],
      );
      final moved = [
        for (final no in ['0020', '0010', '0030'])
          _en.lineFromQuote('QUO-0009', no),
      ];
      expect([for (var i = 0; i < 3; i++) _fact(tester, i)], moved);
      // Renumber: every line back to the business's step, in the order shown; the quote's numbers stay the quote's
      await tester.ensureVisible(find.byKey(const ValueKey('order-renumber')));
      await tester.tap(find.byKey(const ValueKey('order-renumber')));
      await _settle(tester);
      expect(
        [for (var i = 0; i < 3; i++) _number(tester, i)],
        ['0010', '0020', '0030'],
      );
      expect([for (var i = 0; i < 3; i++) _fact(tester, i)], moved);
      // saved, each link stays on its line, and the editor shows what the server answered
      await tester.ensureVisible(
        find.byKey(const ValueKey('order-save-draft')),
      );
      await tester.tap(find.byKey(const ValueKey('order-save-draft')));
      await _settle(tester);
      expect(find.text(_en.quoteDraftSaved), findsOneWidget);
      final draft = (await setup.orders.orderById(
        setup.workspaceId,
        'order-1',
      )).draft!;
      expect(
        [
          for (final l in draft.lines)
            (l.description, l.lineNo, draft.lineOrigins[l.lineId]?.quoteLineId),
        ],
        [
          ('Mugs', '0010', 'q-2'),
          ('Aprons', '0020', 'q-1'),
          ('Tea towels', '0030', 'q-3'),
        ],
      );
      expect([for (var i = 0; i < 3; i++) _fact(tester, i)], moved);
    },
  );

  testWidgets("the order's page names the quote line of each line", (
    tester,
  ) async {
    await _open(tester, const CustomerOrderScreen(orderId: 'order-1'));
    expect(
      find.byKey(const ValueKey('order-line-0-from-quote')),
      findsOneWidget,
    );
    expect(find.text(_en.lineFromQuote('QUO-0009', '0030')), findsOneWidget);
  });
}
