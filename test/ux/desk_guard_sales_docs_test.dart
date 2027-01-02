// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 2 -- the sales documents and the members, measured at 390 and 1440: the quotes' and orders' routes as the
// app composes them over seeded fakes (the walk's own fixtures hold no quote or order), the members through the app's
// builder (openWalkPage). A quote and an order beside their table at the desk with their action of the moment in
// the bar and no phone bar under them, the same record as its own page on a phone with the bottom bar; the editors
// as a long task whose summary stands beside the form at the desk and follows the fields on a phone, keeping what
// was typed across a resize; /members with one worded main action and its More, and each person as avatar, name and
// worded state. With SHEET=1 each case writes its sheet to build/sheets/<module>/.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/navigation/list_detail_route.dart';
import 'package:deskilo/core/time/calendar_days.dart';
import 'package:deskilo/core/ui/adaptive/long_task_page.dart';
import 'package:deskilo/core/ui/kit/bottom_action_bar.dart';
import 'package:deskilo/core/ui/kit/list_detail_scaffold.dart';
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quotes_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/sales_list_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/member_identity.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mock_providers.dart';
import '../helpers/pump_app.dart';
import 'desk_walk_kit.dart';
import 'experience_guards.dart';

const _desk = Size(1440, 900);
const _phone = Size(390, 844);

/// The records of the slice: path, the main action's key, the sheet's name.
const _records = [
  ('/money/quotes/quote-1', 'quote-record-answer', 'quote-open'),
  ('/money/orders/order-1', 'order-invoice', 'order-open'),
];

/// The editors: path, the notes field's key, the sheet's name.
const _editors = [
  ('/money/quotes/quote-2/edit', 'quote-notes', 'quote-edit'),
  ('/money/orders/order-2/edit', 'order-notes', 'order-edit'),
];

const _line = StandaloneLine(
  description: 'Consulting',
  quantity: '1.5',
  unitCode: 'hour',
  unitLabel: 'h',
  unEceCode: 'HUR',
  unitPrice: '80',
);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
);

/// The quotes' and orders' routes as the app composes them (a record a child of its list, its editor a page of its
/// own), over fakes holding a sent quote (quote-1), a draft (quote-2), a confirmed order (order-1) and a draft
/// (order-2); then [path] at [size].
Future<void> _openDocs(WidgetTester tester, String path, Size size) async {
  final today = DateTime(2026, 11, 21);
  final quotes = FakeCustomerQuoteRepository(clock: () => today);
  final orders = FakeCustomerOrderRepository(clock: () => today);
  final customers = FakeBillingCustomerRepository();
  final list = path.startsWith('/money/quotes') ? '/money/quotes' : '/money/orders';
  final router = GoRouter(
    // the list reads the workspace the fakes are seeded in
    initialLocation: list,
    routes: [
      GoRoute(
        path: '/money/quotes',
        builder: (_, _) => const CustomerQuotesScreen(),
        routes: [
          GoRoute(
            path: ':id',
            pageBuilder: (context, state) => recordPage(context, state, (id) => CustomerQuoteScreen(quoteId: id)),
          ),
        ],
      ),
      GoRoute(path: '/money/quotes/:id/edit', builder: (_, s) => CustomerQuoteEditorScreen(quoteId: s.pathParameters['id']!)),
      GoRoute(
        path: '/money/orders',
        builder: (_, _) => const CustomerOrdersScreen(),
        routes: [
          GoRoute(
            path: ':id',
            pageBuilder: (context, state) => recordPage(context, state, (id) => CustomerOrderScreen(orderId: id)),
          ),
        ],
      ),
      GoRoute(path: '/money/orders/:id/edit', builder: (_, s) => CustomerOrderEditorScreen(orderId: s.pathParameters['id']!)),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    size: size,
    overrides: [
      ...standardTestOverrides(),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      // these pages are reached with the customers' feature on
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
    ],
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final ws = container.read(currentWorkspaceProvider).value!.id;
  customers.seed(ws, _lumi);
  quotes
    ..seedSent(ws, subjectId: 'c-1', lines: const [_line], issuedOn: addCalendarDays(today, -5), validUntil: addCalendarDays(today, 25))
    ..seedDraft(ws, subjectId: 'c-1', lines: const [_line], issuedOn: today, validUntil: addCalendarDays(today, 30));
  orders
    ..seedConfirmed(ws, subjectId: 'c-1', lines: const [_line], orderedOn: today)
    ..seedDraft(ws, subjectId: 'c-1', lines: const [_line], orderedOn: today);
  container
    ..invalidate(customerQuotePagesProvider)
    ..invalidate(customerOrderPagesProvider)
    ..invalidate(billingCustomersProvider(ws));
  await tester.pumpAndSettle();
  router.go(path);
  await tester.pumpAndSettle();
}

Finder _inAppBar(Finder f) => find.descendant(of: find.byType(AppBar), matching: f);

void main() {
  setUpAll(() => loadSheetFonts(always: true));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (path, main, sheet) in _records) {
    testWidgets('$path at 1440: beside its table, the main action in the bar, no phone bar', (tester) async {
      final semantics = tester.ensureSemantics();
      await _openDocs(tester, path, _desk);
      final details = <String>[];
      expect(
        deskGuardProblems(
          tester,
          kind: PageKind.recordBesideTable,
          size: _desk,
          rowTypes: walkRowTypes,
          tableTypes: walkTableTypes,
          details: details,
        ),
        isEmpty,
        reason: details.join('\n'),
      );
      expect(find.byType(ListDetailScaffold), findsOneWidget);
      expect(find.byKey(const ValueKey('list-detail-pane')), findsOneWidget);
      expect(_inAppBar(find.byKey(ValueKey(main))), findsOneWidget, reason: 'the main action is worded in the bar');
      expect(find.byType(BottomActionBar), findsNothing, reason: 'no phone bar on the desk');
      await writeSheet(tester, sheet: 'money', name: '$sheet-1440');
      semantics.dispose();
    });

    testWidgets('$path at 390: its own page, the action of the moment in the bottom bar', (tester) async {
      final semantics = tester.ensureSemantics();
      await _openDocs(tester, path, _phone);
      final details = <String>[];
      expect(phoneProblems(tester, details), isEmpty, reason: details.join('\n'));
      expect(find.byKey(const ValueKey('list-detail-pane')), findsNothing);
      expect(find.descendant(of: find.byType(BottomActionBar), matching: find.byKey(ValueKey(main))), findsOneWidget);
      await writeSheet(tester, sheet: 'money', name: '$sheet-390');
      semantics.dispose();
    });
  }

  for (final (path, notes, sheet) in _editors) {
    testWidgets('$path: a long task, the summary beside it at 1440 and after the fields at 390; '
        'what was typed survives the resize', (tester) async {
      final semantics = tester.ensureSemantics();
      await _openDocs(tester, path, _desk);
      final details = <String>[];
      expect(
        deskGuardProblems(tester, kind: PageKind.task, size: _desk, details: details),
        isEmpty,
        reason: details.join('\n'),
      );
      expect(find.byType(LongTaskPage), findsOneWidget);
      expect(find.byKey(const ValueKey('long-task-summary')), findsOneWidget, reason: 'the summary beside the form');
      await writeSheet(tester, sheet: 'money', name: '$sheet-1440');
      final field = find.descendant(of: find.byKey(ValueKey(notes)), matching: find.byType(EditableText));
      await tester.ensureVisible(field);
      await tester.enterText(field, 'Deliver to the back door');
      await tester.pumpAndSettle();

      tester.view.physicalSize = _phone;
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('long-task-summary')), findsNothing, reason: 'the summary follows the fields');
      expect(find.text('Deliver to the back door', skipOffstage: false), findsOneWidget, reason: 'kept across the resize');
      expect(phoneProblems(tester, details), isEmpty, reason: details.join('\n'));
      await writeSheet(tester, sheet: 'money', name: '$sheet-390');

      tester.view.physicalSize = _desk;
      await tester.pumpAndSettle();
      expect(find.text('Deliver to the back door', skipOffstage: false), findsOneWidget, reason: 'and back');
      semantics.dispose();
    });
  }

  testWidgets('/members at 1440: one worded main action and More; avatar, name and worded state in one cell row', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await openWalkPage(tester, '/members', _desk);
    final details = <String>[];
    expect(
      deskGuardProblems(
        tester,
        kind: PageKind.records,
        size: _desk,
        rowTypes: walkRowTypes,
        tableTypes: walkTableTypes,
        details: details,
      ),
      isEmpty,
      reason: details.join('\n'),
    );
    expect(_inAppBar(find.byKey(const ValueKey('members-more'))), findsOneWidget);
    expect(_inAppBar(find.widgetWithText(FilledButton, 'Invite a member')), findsOneWidget);
    final cells = find.byWidgetPredicate(
      (w) => switch (w.key) {
        ValueKey<String>(:final value) => value.startsWith('member-identity-'),
        _ => false,
      },
    );
    expect(cells, findsWidgets);
    final cell = cells.first;
    final row = tester.getRect(cell);
    for (final part in [find.byType(CircleAvatar), find.byType(Text), find.byType(StatusChip)]) {
      final inCell = find.descendant(of: cell, matching: part).first;
      final r = tester.getRect(inCell);
      expect(r.top >= row.top - 0.5 && r.bottom <= row.bottom + 0.5, isTrue, reason: '$part in the cell row');
    }
    await writeSheet(tester, sheet: 'members', name: 'members-1440');
    semantics.dispose();
  });

  testWidgets('/members at 390: each card shows the avatar, the name and the worded state', (tester) async {
    final semantics = tester.ensureSemantics();
    await openWalkPage(tester, '/members', _phone);
    final details = <String>[];
    expect(phoneProblems(tester, details), isEmpty, reason: details.join('\n'));
    final card = find.ancestor(of: find.byType(MemberIdentityAvatar), matching: find.byType(ListTile)).first;
    expect(find.descendant(of: card, matching: find.byType(StatusChip)), findsOneWidget);
    expect(find.descendant(of: card, matching: find.byType(CircleAvatar)), findsOneWidget);
    await writeSheet(tester, sheet: 'members', name: 'members-390');
    semantics.dispose();
  });
}
