// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The project a purchase order is for: chosen, changed and taken off on the form; a closed project kept by the order that
// names it; who may not read the projects, a server that keeps none, a book that could not be read; what the server
// refuses, said at its field; and the project named on the order's page.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/navigation/list_detail_route.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/domain/order_project_choice.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/supplier_billed.dart';
import 'package:deskilo/features/money/presentation/screens/purchase_order_page.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_project.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_record.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_refusals.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_billed_provider.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _en = AppLocalizationsEn();
final _today = DateTime(2026, 12, 26);
const _sizes = {'phone': Size(390, 1800), 'desk': Size(1440, 1800)};
const _line = PurchaseOrderLineDraft(description: 'Beans', quantity: 2, unitPriceCents: 1000);
const _projects = [
  OrderProjectChoice(id: 'p-1', title: 'Website', starts: '2026-11-01'),
  OrderProjectChoice(id: 'p-2', title: 'Shop', starts: '2026-11-01'),
  OrderProjectChoice(id: 'p-3', title: 'Old fair', starts: '2025-11-01', closed: true),
];
const _both = {WorkspacePermission.managePurchases, WorkspacePermission.issueInvoices};

/// The one item of the catalogue: a line that names another is refused.
const _beans = ServiceItem(id: 'beans', workspaceId: 'ws-1', name: 'Beans', priceCents: 900, active: true);

/// The orders of the Demo, which remember what was sent and may refuse the next save.
class _Orders extends FakePurchaseOrderRepository {
  _Orders(FakeSupplierRepository suppliers)
    : super(suppliers: () => suppliers.suppliers, services: () => const [_beans], now: () => _today) {
    projectClosed = (_, id) => _projects.where((p) => p.id == id).firstOrNull?.closed;
  }

  final sent = <PurchaseOrderDraft>[];
  Exception? refusal;

  @override
  Future<PurchaseOrder> save(String workspaceId, String requestId, PurchaseOrderDraft draft) async {
    sent.add(draft);
    if (refusal case final refused?) throw refused;
    return super.save(workspaceId, requestId, draft);
  }
}

/// Opens [at] over the orders it answers, one of them a draft for [stored] when that is given.
Future<_Orders> _open(
  WidgetTester tester,
  String at, {
  String size = 'phone',
  String? stored,
  Set<WorkspacePermission> permissions = _both,
  int? schema = purchaseOrderProjectSince,
  Future<List<OrderProjectChoice>> Function()? read,
}) async {
  tester.view
    ..physicalSize = _sizes[size]!
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final suppliers = FakeSupplierRepository();
  await suppliers.save('ws', const SupplierDraft(name: 'Metro', countryCode: 'FR'));
  // the project of a stored order may have been closed since
  final orders = _Orders(suppliers)..projectClosed = (_, _) => false;
  final supplierId = suppliers.suppliers.single.id;
  await orders.save('ws', 'old', PurchaseOrderDraft(supplierId: supplierId, lines: const [_line], project: stored == null ? null : (id: stored)));
  orders
    ..projectClosed = ((_, id) => _projects.where((p) => p.id == id).firstOrNull?.closed)
    ..sent.clear();
  final router = GoRouter(
    initialLocation: at.replaceAll('SUPPLIER', supplierId),
    routes: [
      GoRoute(path: '/money/projects/:id', builder: (_, s) => Text('project-${s.pathParameters['id']}')),
      GoRoute(
        path: '/money/purchase-orders',
        // on a large window the list draws the open order, the order's page nothing
        builder: (_, _) => OpenRecord(
          listPath: '/money/purchase-orders/order',
          builder: (context, id) => id == null || !recordBesideList(context) ? const Text('orders') : PurchaseOrderRecord(orderId: id),
        ),
        routes: [
          GoRoute(
            path: 'new',
            builder: (_, s) => PurchaseOrderPage(
              supplierId: s.uri.queryParameters[supplierQuery],
              projectId: s.uri.queryParameters[projectQuery],
            ),
          ),
          GoRoute(path: 'order/:id', pageBuilder: (c, s) => recordPage(c, s, (id) => PurchaseOrderRecord(orderId: id))),
          GoRoute(path: ':id/edit', builder: (_, s) => PurchaseOrderPage(orderId: s.pathParameters['id'])),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        currentWorkspaceProvider.overrideWith(
          (ref) async => const Workspace(
            id: 'ws',
            name: 'Kessler',
            countryCode: 'FR',
            currencyCode: 'EUR',
            timezone: 'Europe/Paris',
            inviteCode: 'x',
          ),
        ),
        orderServerSchemaProvider.overrideWithValue(schema),
        myMemberProvider.overrideWith((ref) async => null),
        myPermissionsProvider.overrideWithValue(permissions),
        enabledFeaturesSyncProvider.overrideWithValue(const {
          WorkspaceFeature.purchases,
          WorkspaceFeature.purchaseOrders,
          WorkspaceFeature.standaloneInvoicing,
        }),
        purchaseRepositoryProvider.overrideWithValue(FakePurchaseRepository()),
        supplierRepositoryProvider.overrideWithValue(suppliers),
        purchaseOrderRepositoryProvider.overrideWithValue(orders),
        businessDayProvider.overrideWithValue(_today),
        supplierBilledProvider.overrideWith((ref, key) async => SupplierBilled.none),
        servicesProvider.overrideWith((ref) async => const []),
        vatRatesProvider.overrideWith((ref) async => const []),
        pickableUnitsProvider.overrideWith((ref, workspaceId) => const [LineUnit(code: 'piece')]),
        orderProjectChoicesProvider.overrideWith((ref, workspaceId) => read == null ? Future.value(_projects) : read()),
      ],
      child: MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await _settle(tester);
  return orders;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Presses the widget [key].
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key).last);
  await tester.pump();
  await tester.tap(_key(key).last);
  await _settle(tester);
}

/// Chooses the project [id] ('none': no project) in the field.
Future<void> _choose(WidgetTester tester, String id) async {
  await _tap(tester, 'purchase-order-project');
  await _tap(tester, 'purchase-order-project-$id');
}

/// Whether [text] stands inside the project field.
Finder _inField(String text) => find.descendant(of: _key('purchase-order-project'), matching: find.text(text));

const _edit = '/money/purchase-orders/demo-order-1/edit';
const _page = '/money/purchase-orders/order/demo-order-1';

/// The refusal of [field] for [reason] as the server words it.
PostgrestException _refused(String? field, String reason, [String code = DkCode.dkg11]) =>
    PostgrestException(message: 'refused', code: code, details: jsonEncode({'field': ?field, 'reason': reason}));

void main() {
  for (final size in _sizes.keys) {
    group('on a $size', () {
      testWidgets('a draft gets a project; a closed one is not offered', (tester) async {
        final orders = await _open(tester, _edit, size: size);
        await _tap(tester, 'purchase-order-project');
        expect(_key('purchase-order-project-p-2'), findsWidgets);
        expect(_key('purchase-order-project-p-3'), findsNothing);
        await _tap(tester, 'purchase-order-project-p-2');
        await _tap(tester, 'purchase-order-save');
        expect(orders.sent.single.toPayload()['project_id'], 'p-2');
        expect(orders.orders.single.projectId, 'p-2');
        expect(tester.takeException(), isNull);
      });

      testWidgets('a draft changes its project and loses it', (tester) async {
        final orders = await _open(tester, _edit, size: size, stored: 'p-1');
        expect(_inField('Website'), findsOneWidget);
        await _choose(tester, 'p-2');
        expect(_inField('Shop'), findsOneWidget);
        await _choose(tester, 'none');
        await _tap(tester, 'purchase-order-save');
        expect(orders.sent.single.toPayload(), containsPair('project_id', null));
        expect(orders.orders.single.projectId, isNull);
      });

      testWidgets('the closed project of an order stays shown and is kept on saving', (tester) async {
        final orders = await _open(tester, _edit, size: size, stored: 'p-3');
        expect(_inField('Old fair'), findsOneWidget);
        expect(find.text(_en.purchaseOrderProjectClosed), findsOneWidget);
        await _tap(tester, 'purchase-order-save');
        expect(orders.sent.single.toPayload().containsKey('project_id'), isFalse, reason: 'nobody changed it');
        expect(orders.orders.single.projectId, 'p-3');
      });

      testWidgets('the page of an order names its project, and leads to it', (tester) async {
        await _open(tester, _page, size: size, stored: 'p-1');
        expect(find.text(_en.orderProjectLine('Website')), findsOneWidget);
        await tester.tap(find.text(_en.orderProjectLine('Website')));
        await _settle(tester);
        expect(find.text('project-p-1'), findsOneWidget);
      });
    });
  }

  testWidgets('who may not read the projects sees no field, keeps the project, and reads no link', (tester) async {
    const only = {WorkspacePermission.managePurchases};
    final orders = await _open(tester, _edit, stored: 'p-1', permissions: only);
    expect(_key('purchase-order-project'), findsNothing);
    await _tap(tester, 'purchase-order-save');
    expect(orders.sent.single.toPayload().containsKey('project_id'), isFalse);
    expect(orders.orders.single.projectId, 'p-1');
    await tester.pumpWidget(const SizedBox());
    await _open(tester, _page, stored: 'p-1', permissions: only);
    expect(find.text(_en.purchaseOrderProjectHidden), findsOneWidget);
    expect(find.textContaining('Website'), findsNothing);
    expect(find.ancestor(of: find.text(_en.purchaseOrderProjectHidden), matching: find.byType(TextButton)), findsNothing);
  });

  for (final schema in [purchaseOrderProjectSince - 1, null]) {
    testWidgets('a server of schema $schema is asked for no project', (tester) async {
      final orders = await _open(tester, '/money/purchase-orders/new?supplier=SUPPLIER&project=p-1', schema: schema);
      expect(_key('purchase-order-supplier'), findsOneWidget);
      expect(_key('purchase-order-project'), findsNothing);
      await tester.enterText(_key('purchase-order-desc-0'), 'Paper');
      await tester.enterText(_key('purchase-order-qty-0'), '1');
      await tester.enterText(_key('purchase-order-price-0'), '5.00');
      await _tap(tester, 'purchase-order-save');
      for (final d in orders.sent) {
        expect(d.toPayload().containsKey('project_id'), isFalse);
      }
    });
  }

  testWidgets('a new order opened for a project has it filled in, and it can be taken off', (tester) async {
    await _open(tester, '/money/purchase-orders/new?project=p-1');
    expect(_inField('Website'), findsOneWidget);
    await _choose(tester, 'none');
    expect(_inField(_en.orderProjectNotFor), findsOneWidget);
  });

  testWidgets('a project book that could not be read is said and read again', (tester) async {
    var fails = true;
    await _open(tester, _edit, read: () async => fails ? throw Exception('down') : _projects);
    expect(_key('purchase-order-projects-retry'), findsOneWidget);
    fails = false;
    await _tap(tester, 'purchase-order-projects-retry');
    expect(_key('purchase-order-projects-retry'), findsNothing);
    await _choose(tester, 'p-2');
    expect(_inField('Shop'), findsOneWidget);
  });

  testWidgets('a project closed meanwhile is said at its field; another one is saved', (tester) async {
    final orders = await _open(tester, _edit);
    await _choose(tester, 'p-2');
    orders.refusal = _refused('project_id', 'closed');
    await _tap(tester, 'purchase-order-save');
    expect(_inField(_en.projectsClosedNow), findsOneWidget);
    orders.refusal = null;
    await _choose(tester, 'p-1');
    await _tap(tester, 'purchase-order-save');
    expect(orders.orders.single.projectId, 'p-1');
  });

  testWidgets('an order that is no draft any more says that it changed meanwhile', (tester) async {
    final orders = await _open(tester, _edit);
    orders.refusal = _refused(null, 'not_draft', DkCode.dkg32);
    await _tap(tester, 'purchase-order-save');
    expect(find.text(_en.refusalChangedMeanwhile), findsOneWidget);
  });

  test('each refusal is said at the field the server names', () {
    String? at(String key, String field, String reason) => purchaseOrderRefusedFields(_en, _refused(field, reason))[key];
    expect(at('project', 'project_id', 'unknown'), _en.projectsGone);
    expect(at('project', 'project_id', 'project_book'), _en.refusalPermission);
    expect(at('supplier', 'supplier_id', 'unknown'), _en.purchaseOrderNeedsSupplier);
    expect(at('email', 'recipient_email', 'invalid'), _en.purchaseOrderBadEmail);
    expect(at('item-1', 'lines[1].service_id', 'unknown'), _en.masterDataUnlisted);
    expect(at('desc-0', 'lines[0].description', 'missing'), _en.purchaseOrderNeedsDescription);
    expect(at('qty-2', 'lines[2].quantity', 'invalid'), _en.purchaseOrderNeedsQuantity);
    expect(at('price-0', 'lines[0].unit_price_cents', 'missing'), _en.purchaseOrderNeedsPrice);
    expect(at('unit-0', 'lines[0].unit', 'unit_unknown'), _en.masterDataUnlisted);
    expect(at('vat-0', 'lines[0].vat_rate_id', 'vat_rate_unknown'), _en.masterDataUnlisted);
    expect(purchaseOrderRefusedFields(_en, _refused('lines', 'count')), isEmpty);
    expect(purchaseOrderRefusedFields(_en, Exception('offline')), isEmpty);
  });

  group('the Demo refuses as the server does', () {
    late FakePurchaseOrderRepository orders;
    late String supplier;
    setUp(() async {
      final suppliers = FakeSupplierRepository();
      await suppliers.save('ws', const SupplierDraft(name: 'Metro', countryCode: 'FR'));
      supplier = suppliers.suppliers.single.id;
      orders = _Orders(suppliers);
      await orders.save('ws', 'old', PurchaseOrderDraft(supplierId: supplier, lines: const [_line], project: (id: 'p-1')));
    });

    /// The code and the details the Demo refuses the draft with; null when it takes it.
    Future<String?> answer({
      String? to,
      String email = '',
      List<PurchaseOrderLineDraft> lines = const [_line],
      ({String? id})? project,
      String? orderId,
      String request = 'r',
    }) async {
      final draft = PurchaseOrderDraft(
        orderId: orderId,
        expectedRevision: orderId == null ? 0 : 1,
        supplierId: to ?? supplier,
        recipientEmail: email,
        lines: lines,
        project: project,
      );
      try {
        await orders.save('ws', request, draft);
      } on PostgrestException catch (e) {
        return '${e.code} ${jsonDecode('${e.details}')}';
      }
      return null;
    }

    String refuses(String field, String reason, [String code = DkCode.dkg11]) => '$code {field: $field, reason: $reason}';

    test('a project', () async {
      expect(await answer(project: (id: 'p-9')), refuses('project_id', 'unknown'));
      expect(await answer(project: (id: 'p-3')), refuses('project_id', 'closed'));
      orders.readsProjects = () => false;
      expect(await answer(project: (id: 'p-2')), refuses('project_id', 'project_book', DkCode.dkn01));
      expect(await answer(orderId: 'demo-order-1', project: (id: null)), refuses('project_id', 'project_book', DkCode.dkn01));
      expect(orders.orders.single.projectId, 'p-1');
      expect(await answer(orderId: 'demo-order-1', project: (id: 'p-1')), isNull, reason: 'the project it has');
    });

    test('the entries of the order', () async {
      expect(await answer(request: ''), refuses('request_id', 'missing'));
      expect(await answer(to: 'x'), refuses('supplier_id', 'unknown'));
      expect(await answer(email: 'nobody'), refuses('recipient_email', 'invalid'));
      expect(await answer(lines: const []), refuses('lines', 'count'));
      expect(await answer(orderId: 'gone'), refuses('order_id', 'unknown'));
    });

    test('the entries of a line, and an order that was sent', () async {
      Future<String?> second(PurchaseOrderLineDraft l) => answer(lines: [_line, l]);
      expect(
        await second(const PurchaseOrderLineDraft(serviceId: 'gone', quantity: 1, unitPriceCents: 1)),
        refuses('lines[1].service_id', 'unknown'),
      );
      expect(await second(const PurchaseOrderLineDraft(quantity: 1, unitPriceCents: 1)), refuses('lines[1].description', 'missing'));
      expect(
        await second(const PurchaseOrderLineDraft(description: 'a', quantity: 0, unitPriceCents: 1)),
        refuses('lines[1].quantity', 'invalid'),
      );
      expect(
        await second(const PurchaseOrderLineDraft(description: 'a', quantity: 1, unitPriceCents: -1)),
        refuses('lines[1].unit_price_cents', 'missing'),
      );
      await orders.markSent('ws', 'demo-order-1', 1, 's');
      expect(await answer(orderId: 'demo-order-1'), '${DkCode.dkg32} {reason: not_draft, state: sent}');
    });
  });
}
