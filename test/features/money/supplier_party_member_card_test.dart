// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3855 / #4690: on a supplier's record, the member it also is: named when linked, unlinked over the link seen,
// linked through a pick that puts the member of the supplier's name first; a link changed meanwhile is said in words.
// Without the billing customers right nothing is offered. On the member's record, the supplier they also are.
// A billing customer is offered and named by its billed name; an e-mail address is no reason to suggest one. On the
// billing customer's record, at 390 and 1440: the supplier it also is with what is owed to it, a line per currency;
// without the right to read suppliers no trace of it and no read; a change of workspace takes it away.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/navigation/list_detail_route.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/supplier_balance.dart';
import 'package:deskilo/features/money/domain/supplier_party_link.dart';
import 'package:deskilo/features/money/domain/supplier_payables_page.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/screens/suppliers_desk.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_party_member_card.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_balance_provider.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _supplier = Supplier(
  id: 's-mats',
  number: '8',
  name: 'Bruno Kessler',
  contact: 'Bruno Kessler',
);

const _atelier = BillingParty(
  subjectId: 'c-atelier',
  revision: 1,
  draft: BillingPartyDraft(company: 'Atelier Lumi', email: 'hello@lumi.example'),
);

Future<FakeSupplierRepository> _pump(
  WidgetTester tester, {
  bool billing = true,
  String? linkedTo,
  Widget? child,
  Supplier supplier = _supplier,
  List<BillingParty> customers = const [],
  Set<WorkspacePermission> rights = const {WorkspacePermission.managePurchases},
  double? width,
  Locale? locale,
}) async {
  final repo = FakeSupplierRepository()..suppliers.add(supplier);
  final billed = FakeBillingCustomerRepository();
  for (final c in customers) {
    billed.seed('ws-1', c);
  }
  if (linkedTo != null) repo.partyMembers[_supplier.id] = linkedTo;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        supplierRepositoryProvider.overrideWithValue(repo),
        billingCustomerRepositoryProvider.overrideWithValue(billed),
        myPermissionsProvider.overrideWithValue(rights),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.supplyExpenses}),
        memberNamesProvider.overrideWith(
          (ref) async => const {
            'm-ada': 'Ada Lindqvist',
            'm-bruno': 'Bruno Kessler',
          },
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: Scaffold(
          // the record scrolls, as on its page
          body: SingleChildScrollView(
            child: SizedBox(
              width: width,
              child:
                  child ??
                  SupplierPartyMemberCard(
                    workspaceId: 'ws-1',
                    supplier: supplier,
                    mayLink: billing,
                    mayReadCustomers: billing,
                  ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return repo;
}

/// What the business owes, as the server sums it: the same whoever is linked.
class _Balances implements SupplierBalanceRepository {
  int reads = 0;

  @override
  Future<List<SupplierBalance>> fetchBalances(String workspaceId) async {
    reads++;
    return const [
      SupplierBalance(supplierId: 's-lumi', currency: 'CHF', remainingCents: 5000, heldCents: 0),
      SupplierBalance(supplierId: 's-lumi', currency: 'EUR', remainingCents: 20000, heldCents: 0),
      SupplierBalance(supplierId: 's-mats', currency: 'EUR', remainingCents: 99900, heldCents: 0),
    ];
  }

  @override
  Future<SupplierPayablesPage> fetchPayables(String workspaceId, String supplierId, {SupplierPayablesCursor? after}) async =>
      const SupplierPayablesPage(rows: [], next: null);
}

/// The suppliers with a count of the reads of their links.
class _Suppliers extends FakeSupplierRepository {
  int linkReads = 0;

  @override
  Future<List<SupplierPartyMember>> fetchPartyMembers(String workspaceId) {
    linkReads++;
    return super.fetchPartyMembers(workspaceId);
  }
}

const _both = {WorkspacePermission.managePurchases, WorkspacePermission.manageBillingCustomers};

typedef _Record = ({_Suppliers suppliers, _Balances balances, GoRouter router, ProviderContainer container});

/// The billing customers' page at [width] with Atelier Lumi's record open, read with [rights]; [linked] makes the
/// supplier of that name the same person. The supplier's page is routed as the app routes it.
Future<_Record> _openCustomer(
  WidgetTester tester,
  double width,
  Set<WorkspacePermission> rights, {
  bool linked = true,
}) async {
  final suppliers = _Suppliers()
    ..suppliers.addAll(const [
      _supplier,
      Supplier(id: 's-lumi', number: '9', name: 'Atelier Lumi', contact: 'hello@lumi.example'),
    ]);
  if (linked) suppliers.partyMembers['s-lumi'] = _atelier.subjectId;
  final balances = _Balances();
  final customers = FakeBillingCustomerRepository()..seed('ws-1', _atelier);
  final workspaces = FakeWorkspaceRepository.withWorkspace();
  workspaces.workspaces.add(
    const Workspace(
      id: 'ws-2',
      name: 'Second space',
      countryCode: 'DE',
      currencyCode: 'EUR',
      timezone: 'Europe/Berlin',
      inviteCode: 'OTHERCODE2',
    ),
  );
  final router = GoRouter(
    initialLocation: '/money/customers',
    routes: [
      GoRoute(path: '/money/customers', builder: (_, _) => const BillingCustomersScreen()),
      GoRoute(
        path: '/money/suppliers',
        builder: (_, _) => const Scaffold(body: Text('the suppliers\' list')),
        routes: [
          GoRoute(
            path: ':id',
            pageBuilder: (context, state) => recordPage(
              context,
              state,
              (id) => SupplierRecord(
                workspaceId: 'ws-1',
                supplierId: id,
                held: {for (final p in rights) p.wireName},
              ),
            ),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: Size(width, 1600),
    overrides: [
      ...standardTestOverrides(workspace: workspaces),
      supplierRepositoryProvider.overrideWithValue(suppliers),
      supplierBalanceRepositoryProvider.overrideWithValue(balances),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      myPermissionsProvider.overrideWithValue(rights),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.supplyExpenses, WorkspaceFeature.purchases}),
    ],
  );
  await _settle(tester);
  await tester.tap(_key('billing-customer-row-c-atelier'));
  await _settle(tester);
  expect(_key('billing-customer-record-c-atelier'), findsOneWidget);
  final container = ProviderScope.containerOf(tester.element(find.byType(BillingCustomersScreen)));
  return (suppliers: suppliers, balances: balances, router: router, container: container);
}

/// Frames enough for a read and a transition (bounded: no settling loop).
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Every word on screen that would tell of a supplier.
Finder get _supplierTrace => find.textContaining(RegExp('supplier', caseSensitive: false), skipOffstage: false);

Finder _key(String k) => find.byKey(ValueKey(k));

void main() {
  test('the second right a link needs is the catalogue\'s', () {
    expect(billingCustomersManagePermission, WorkspacePermission.manageBillingCustomers.wireName);
  });

  testWidgets(
    'a linked supplier names the member it is, and is unlinked over the link seen',
    (tester) async {
      final repo = await _pump(tester, linkedTo: 'm-bruno');
      expect(find.text('Also a member: Bruno Kessler'), findsOneWidget);
      expect(find.textContaining('moves no money'), findsOneWidget);
      await tester.tap(_key('supplier-party-unlink'));
      await tester.pump();
      await tester.pump();
      expect(repo.partyMembers, isEmpty);
      expect(_key('supplier-party-link'), findsOneWidget);
    },
  );

  testWidgets(
    'an unlinked supplier is linked through a pick that puts the member of its name first',
    (tester) async {
      final repo = await _pump(tester);
      await tester.tap(_key('supplier-party-link'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final bruno = tester.getTopLeft(_key('supplier-party-pick-m-bruno')).dy;
      final ada = tester.getTopLeft(_key('supplier-party-pick-m-ada')).dy;
      expect(
        bruno,
        lessThan(ada),
        reason: 'the member of the supplier\'s name comes first',
      );
      expect(find.text('Same name as the supplier'), findsOneWidget);
      await tester.tap(_key('supplier-party-pick-m-bruno'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(repo.partyMembers[_supplier.id], 'm-bruno');
    },
  );

  testWidgets('a link changed meanwhile is said, and read again', (
    tester,
  ) async {
    final repo = await _pump(tester, linkedTo: 'm-bruno');
    repo.partyMembers[_supplier.id] =
        'm-ada'; // someone else changed it after the read
    await tester.tap(_key('supplier-party-unlink'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('changed this link meanwhile'), findsOneWidget);
    expect(repo.partyMembers[_supplier.id], 'm-ada');
  });

  testWidgets('without both rights nothing is offered', (
    tester,
  ) async {
    await _pump(tester, billing: false);
    expect(_key('supplier-party-link'), findsNothing);
    expect(_key('supplier-party-none'), findsNothing);
  });

  testWidgets('a member\'s record shows the supplier they also are', (
    tester,
  ) async {
    await _pump(
      tester,
      linkedTo: 'm-bruno',
      child: const SupplierRoleTile(workspaceId: 'ws-1', memberId: 'm-bruno'),
    );
    expect(find.text('Also a supplier: Bruno Kessler'), findsOneWidget);
  });

  testWidgets('a supplier that is a billing customer names it by its billed name', (tester) async {
    await _pump(tester, linkedTo: 'c-atelier', customers: [_atelier]);
    expect(find.text('Also a billing customer: Atelier Lumi'), findsOneWidget);
  });

  testWidgets('who may not read the billing customers sees nothing of the link to one', (tester) async {
    await _pump(tester, linkedTo: 'c-atelier', customers: [_atelier], billing: false);
    expect(_key('supplier-party-member'), findsNothing);
    expect(find.textContaining('customer'), findsNothing);
  });

  testWidgets('the pick offers the billing customers too, the one of the supplier\'s name first; the tap links', (tester) async {
    final repo = await _pump(
      tester,
      supplier: const Supplier(id: 's-mats', number: '8', name: 'Atelier Lumi'),
      customers: const [
        _atelier,
        BillingParty(subjectId: 'c-gone', revision: 1, draft: BillingPartyDraft(company: 'Archived SA'), archived: true),
        BillingParty(subjectId: 'c-once', revision: 1, draft: BillingPartyDraft(company: 'Met once'), oneTime: true),
      ],
    );
    await tester.tap(_key('supplier-party-link'));
    await _settle(tester);
    expect(find.text('Billing customer · Same name as the supplier'), findsOneWidget);
    expect(
      tester.getTopLeft(_key('supplier-party-pick-c-atelier')).dy,
      lessThan(tester.getTopLeft(_key('supplier-party-pick-m-ada')).dy),
    );
    expect(_key('supplier-party-pick-c-gone'), findsNothing);
    expect(_key('supplier-party-pick-c-once'), findsNothing);
    expect(repo.partyMembers, isEmpty, reason: 'a suggestion links nobody by itself');
    await tester.tap(_key('supplier-party-pick-c-atelier'));
    await _settle(tester);
    expect(repo.partyMembers['s-mats'], 'c-atelier');
  });

  testWidgets('the pick offers a customer who left as a member, with until when they were one', (tester) async {
    final repo = await _pump(
      tester,
      customers: [
        BillingParty(
          subjectId: 'm-anna',
          revision: 1,
          draft: const BillingPartyDraft(company: 'Anna Design'),
          status: 'exited',
          formerMember: true,
          leftOn: DateTime(2026, 3, 14),
        ),
      ],
    );
    await tester.tap(_key('supplier-party-link'));
    await _settle(tester);
    final row = _key('supplier-party-pick-m-anna');
    expect(find.descendant(of: row, matching: find.text('Was a member until March 2026')), findsOneWidget);
    await tester.tap(row);
    await _settle(tester);
    expect(repo.partyMembers.values, ['m-anna']);
  });

  testWidgets('an e-mail address is no reason to suggest a customer', (tester) async {
    await _pump(
      tester,
      supplier: const Supplier(id: 's-mats', number: '8', name: 'Lamps', contact: 'hello@lumi.example'),
      customers: const [
        _atelier,
        BillingParty(subjectId: 'c-mail', revision: 1, draft: BillingPartyDraft(company: 'hello@lumi.example')),
      ],
    );
    await tester.tap(_key('supplier-party-link'));
    await _settle(tester);
    expect(_key('supplier-party-pick-c-mail'), findsOneWidget);
    expect(find.textContaining('Same name'), findsNothing);
  });

  // the panel beside a table is this narrow, and these are the longest labels
  for (final locale in const [Locale('de'), Locale('fr')]) {
    for (final (what, tile, button, linkedTo, customer) in const [
      ('an unlinked supplier', 'supplier-party-none', 'supplier-party-link', null, null),
      ('a linked supplier', 'supplier-party-member', 'supplier-party-unlink', 'c-atelier', null),
      ('an unlinked customer', 'customer-supplier-none', 'customer-supplier-link', null, _atelier),
      ('a linked customer', 'member-role-supplier-s-mats', 'supplier-party-unlink', 'c-atelier', _atelier),
    ]) {
      testWidgets('$what in a narrow panel, $locale: the button stands under the words, inside the tile', (tester) async {
        await _pump(
          tester,
          width: 220,
          locale: locale,
          rights: _both,
          linkedTo: linkedTo,
          customers: [_atelier],
          child: customer == null
              ? null
              : SupplierRoleTile(workspaceId: 'ws-1', memberId: customer.subjectId, customer: customer),
        );
        expect(tester.takeException(), isNull);
        final all = tester.getRect(_key(tile));
        final action = tester.getRect(_key(button));
        expect(all.width, lessThanOrEqualTo(220));
        expect(action.left >= all.left && action.right <= all.right && action.bottom <= all.bottom, isTrue);
        final words = find.descendant(of: _key(tile), matching: find.byType(Text)).first;
        expect(action.top, greaterThanOrEqualTo(tester.getRect(words).bottom));
      });
    }
  }

  for (final width in [390.0, 1440.0]) {
    group('a billing customer\'s record at ${width.toInt()}', () {
      testWidgets('with both rights: the supplier it is, a line per currency; it opens by its address and Back returns', (
        tester,
      ) async {
        final record = await _openCustomer(tester, width, _both);
        final tile = _key('member-role-supplier-s-lumi');
        await tester.ensureVisible(tile);
        expect(find.descendant(of: tile, matching: find.text('Also a supplier: Atelier Lumi')), findsOneWidget);
        final owed = [
          for (final t in tester.widgetList<Text>(find.descendant(of: tile, matching: find.byType(Text))))
            if (t.data!.startsWith('You owe')) t.data!,
        ];
        expect(owed, hasLength(2), reason: 'two currencies are two lines');
        expect(owed.first, contains('50.00'));
        expect(owed.last, contains('200.00'));
        expect(find.textContaining('250.00'), findsNothing, reason: 'never one sum');
        await tester.tap(tile);
        await _settle(tester);
        expect(record.router.routerDelegate.state.uri.path, '/money/suppliers/s-lumi');
        expect(find.byType(SupplierRecord), findsOneWidget);
        expect(find.text('Also a billing customer: Atelier Lumi'), findsOneWidget);
        record.router.pop();
        await _settle(tester);
        expect(find.byType(SupplierRecord), findsNothing);
        expect(_key('billing-customer-record-c-atelier'), findsOneWidget, reason: 'back at the same customer');
      });

      testWidgets('without the right to read suppliers: no trace of one, and none is read', (tester) async {
        final record = await _openCustomer(tester, width, {WorkspacePermission.manageBillingCustomers});
        expect(_supplierTrace, findsNothing);
        expect(record.suppliers.linkReads, 0);
        expect(record.balances.reads, 0);
      });

      testWidgets('with the right to read but not to link: the supplier, and no button', (tester) async {
        await _openCustomer(tester, width, {WorkspacePermission.viewFinances});
        expect(_key('member-role-supplier-s-lumi'), findsOneWidget);
        expect(_key('supplier-party-unlink'), findsNothing);
      });

      testWidgets('unlinked, then linked again from the customer: its own name comes first', (tester) async {
        final record = await _openCustomer(tester, width, _both);
        await tester.ensureVisible(_key('supplier-party-unlink'));
        await tester.tap(_key('supplier-party-unlink'));
        await _settle(tester);
        expect(record.suppliers.partyMembers, isEmpty);
        await tester.ensureVisible(_key('customer-supplier-link'));
        await tester.tap(_key('customer-supplier-link'));
        await _settle(tester);
        expect(
          tester.getTopLeft(_key('customer-supplier-pick-s-lumi')).dy,
          lessThan(tester.getTopLeft(_key('customer-supplier-pick-s-mats')).dy),
        );
        expect(find.text('Same name as the customer'), findsOneWidget);
        await tester.tap(_key('customer-supplier-pick-s-lumi'));
        await _settle(tester);
        expect(record.suppliers.partyMembers, {'s-lumi': 'c-atelier'});
        expect(_key('member-role-supplier-s-lumi'), findsOneWidget);
      });

      testWidgets('a change of workspace while the record is open takes the supplier away', (tester) async {
        final record = await _openCustomer(tester, width, _both);
        expect(_key('member-role-supplier-s-lumi'), findsOneWidget);
        record.container.read(activeWorkspaceIdProvider.notifier).activate('ws-2');
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(_key('billing-customer-record-c-atelier'), findsNothing);
        expect(_supplierTrace, findsNothing);
      });
    });
  }

  testWidgets('a customer nobody linked says nothing to who may only read', (tester) async {
    await _openCustomer(tester, 1440, {WorkspacePermission.viewFinances}, linked: false);
    expect(_supplierTrace, findsNothing);
  });
}
