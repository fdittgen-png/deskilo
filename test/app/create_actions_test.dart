// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person may create, the one list the search and the menu "New" of the Overview read: which lines a business of
// each kind offers its owner, which a person with one right or with none, and that each of them opens its own form from
// the search. A line is found by the everyday words of its thing too, and the menu shows its last line on a phone.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/create_actions.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/business_kind_repository.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/purchase_order_page.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/search/presentation/search_palette.dart';
import 'package:deskilo/features/search/providers/search_providers.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/domain/stock_queries.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/business_kind_proposal.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/demo_money.dart';
import '../helpers/mock_providers.dart';
import '../helpers/pump_app.dart';

/// Every line, in the order the search and the menu show them.
const _all = [
  'new-invoice',
  'new-quote',
  'new-order',
  'new-purchase',
  'new-purchase-order',
  'new-recurring-cost',
  'new-customer',
  'new-supplier',
  'new-item',
  'new-project',
  'member-time',
  'invite',
];

/// Every right a person may hold.
final _everyRight = WorkspacePermission.values.toSet();

/// The functions that work in a French business that was set up as [kind] and changed nothing.
Set<WorkspaceFeature> _functionsOf(String kind) {
  final proposal = proposalFor(profile: demoKindProfile(kind), raw: const {}, country: 'FR');
  return effectiveFeatures({
    for (final f in WorkspaceFeature.values)
      if (proposal.flags[f.dbKey] ?? false) f,
  }, country: 'FR');
}

/// The ids offered to a person with the rights [rights] in a business with the functions [functions].
Future<List<String>> _offered(
  WidgetTester tester, {
  required Set<WorkspaceFeature> functions,
  required Set<WorkspacePermission> rights,
}) async {
  var ids = const <String>[];
  await pumpApp(
    tester,
    Consumer(
      builder: (context, ref, _) {
        ids = [for (final a in createActions(context, ref, appRef: ref)) a.id];
        return const SizedBox.shrink();
      },
    ),
    overrides: [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
      enabledFeaturesSyncProvider.overrideWithValue(functions),
      myPermissionsProvider.overrideWithValue(rights),
    ],
  );
  await tester.pumpAndSettle();
  return ids;
}

/// A stock without an item; nothing else is read here.
class _NoItems extends Fake implements StockQueries {
  @override
  Future<List<StockItem>> items(String workspaceId) async => const [];

  /// One service may start being kept in stock, so the page asks which way to add an item.
  @override
  Future<List<StockItem>> unstocked(String workspaceId) async => const [
    StockItem(id: 's-1', name: 'Linen apron', unit: 'piece'),
  ];
}

/// The widget with the value key [key].
Finder _k(String key) => find.byKey(ValueKey(key));

/// The app at [size], every function on, for a person with every right.
Future<ProviderContainer> _app(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final on = {...WorkspaceFeature.values}..remove(WorkspaceFeature.recordingPrivacy);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          money: DemoMoney(),
          workspace: FakeWorkspaceRepository.withWorkspace(
            featureFlags: {for (final f in WorkspaceFeature.values) f.name: on.contains(f)},
          ),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(on),
        myPermissionsProvider.overrideWithValue(_everyRight),
        attentionProvider.overrideWith((ref) async => const []),
        searchScopeProvider.overrideWithValue((account: 'u1', server: 'https://dev', workspace: 'ws-1')),
        billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
        supplierRepositoryProvider.overrideWithValue(FakeSupplierRepository()),
        stockQueriesProvider.overrideWithValue(_NoItems()),
        projectCommandProvider.overrideWithValue(
          (w, op, data) async => op != 'projects' ? const {} : const {'projects': <Object>[], 'entries': <Object>[]},
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
}

/// Taps [finder] and waits for what it opens.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Goes to [address] and waits for its page.
Future<void> _go(WidgetTester tester, ProviderContainer app, String address) async {
  app.read(routerProvider).go(address);
  await tester.pumpAndSettle();
}

/// Opens the search, types [text] and opens the action [id].
Future<void> _start(WidgetTester tester, String text, String id) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
  await tester.enterText(_k('search-field'), text);
  await tester.pump(searchDebounce);
  await tester.pumpAndSettle();
  await _tap(tester, _k('search-result-action:$id'));
}

void main() {
  const byKind = {
    'shop': [
      'new-invoice',
      'new-purchase',
      'new-purchase-order',
      'new-customer',
      'new-supplier',
      'new-item',
      'new-project',
      'invite',
    ],
    'studio': ['new-invoice', 'new-purchase', 'new-customer', 'new-supplier', 'new-project', 'invite'],
    'freelancer': ['new-invoice', 'new-quote', 'new-purchase', 'new-customer', 'new-supplier', 'new-project', 'invite'],
    'coworking': ['new-invoice', 'new-purchase', 'new-customer', 'new-supplier', 'new-project', 'invite'],
  };
  for (final MapEntry(key: kind, value: ids) in byKind.entries) {
    testWidgets('the owner of a $kind is offered what its functions make', (tester) async {
      expect(await _offered(tester, functions: _functionsOf(kind), rights: _everyRight), ids);
    });
  }

  testWidgets('with every function the owner is offered all twelve, in one order', (tester) async {
    expect(await _offered(tester, functions: WorkspaceFeature.values.toSet(), rights: _everyRight), _all);
  });

  testWidgets('who only issues invoices starts what is sold, nothing that is bought or kept', (tester) async {
    final ids = await _offered(
      tester,
      functions: WorkspaceFeature.values.toSet(),
      rights: const {WorkspacePermission.issueInvoices},
    );
    expect(ids, ['new-invoice', 'new-quote', 'new-order', 'new-project']);
  });

  testWidgets('whoever buys starts a new supplier, with either function that has suppliers and not without both', (tester) async {
    for (final (functions, offered) in const [
      ({WorkspaceFeature.purchases}, true),
      ({WorkspaceFeature.supplyExpenses}, true),
      (<WorkspaceFeature>{}, false),
    ]) {
      final ids = await _offered(tester, functions: functions, rights: const {WorkspacePermission.managePurchases});
      expect(ids.contains('new-supplier'), offered, reason: '$functions');
    }
    final without = await _offered(tester, functions: const {WorkspaceFeature.purchases}, rights: const {WorkspacePermission.viewFinances});
    expect(without, isNot(contains('new-supplier')), reason: 'the right is missing');
  });

  testWidgets('who holds no right is offered nothing', (tester) async {
    expect(await _offered(tester, functions: WorkspaceFeature.values.toSet(), rights: const {}), isEmpty);
  });

  testWidgets('each of the seven opens its own form from the search', (tester) async {
    final app = await _app(tester, const Size(1440, 900));
    // what a person types, the line it finds and the form that opens; half of them by an everyday word
    final seven = <(String, String, Finder)>[
      ('new quote', 'new-quote', find.byType(CustomerQuoteEditorScreen)),
      ('new order', 'new-order', find.byType(CustomerOrderEditorScreen)),
      ('new purchase order', 'new-purchase-order', find.byType(PurchaseOrderPage)),
      ('new client', 'new-customer', _k('billing-customer-capacity')),
      ('vendor', 'new-supplier', _k('supplier-number')),
      ('new product', 'new-item', _k('stock-item-add-dialog')),
      ('new project', 'new-project', _k('project-editor-save')),
    ];
    for (final (text, id, form) in seven) {
      await _go(tester, app, Routes.workspaceOverview);
      expect(form, findsNothing, reason: id);
      await _start(tester, text, id);
      expect(form, findsOneWidget, reason: id);
      // the sheets and dialogs are closed before the next one is started
      while (form.evaluate().isNotEmpty && Navigator.of(tester.element(form), rootNavigator: true).canPop()) {
        Navigator.of(tester.element(form), rootNavigator: true).pop();
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('a supplier saved from the search opens at its own address', (tester) async {
    final app = await _app(tester, const Size(1440, 900));
    await _start(tester, 'new supplier', 'new-supplier');
    await tester.enterText(_k('supplier-name'), 'Papeterie du Port');
    await tester.ensureVisible(_k('supplier-save'));
    await _tap(tester, _k('supplier-save'));
    final made = (app.read(supplierRepositoryProvider) as FakeSupplierRepository).suppliers.single;
    expect(app.read(routerProvider).routeInformationProvider.value.uri.path, '/money/suppliers/${made.id}');
  });

  testWidgets('the form of a new project opens once, and a project page without the word opens none', (tester) async {
    final app = await _app(tester, const Size(1440, 900));
    await _start(tester, 'new project', 'new-project');
    expect(_k('project-editor-save'), findsOneWidget);
    Navigator.of(tester.element(_k('project-editor-save'))).pop();
    await tester.pumpAndSettle();
    expect(_k('project-editor-save'), findsNothing);
    await _tap(tester, _k('projects-refresh'));
    expect(_k('project-editor-save'), findsNothing, reason: 'the book was read again, the form stays closed');
    await _go(tester, app, Routes.moneyProjects);
    expect(_k('project-editor-save'), findsNothing);
  });

  testWidgets('on a phone the menu New scrolls to its last line', (tester) async {
    final app = await _app(tester, const Size(390, 560));
    await _go(tester, app, Routes.workspaceOverview);
    await _tap(tester, _k('overview-new'));
    for (final id in _all) {
      expect(_k('overview-new-$id'), findsOneWidget, reason: id);
    }
    await tester.ensureVisible(_k('overview-new-invite'));
    await tester.pumpAndSettle();
    expect(tester.getRect(_k('overview-new-invite')).bottom, lessThanOrEqualTo(560));
    await _tap(tester, _k('overview-new-invite'));
    expect(_k('overview-new-invite'), findsNothing, reason: 'the line was reached and closed the menu');
  });
}
