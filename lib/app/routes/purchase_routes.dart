// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — the money feature's purchase routes: the purchases hub, the approvals queue, the recorded payments, the
// suppliers, the purchase orders and the purchase-side master data. money_routes.dart composes them.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart' show Day;

import '../../core/navigation/list_detail_route.dart';
import '../../core/navigation/routes.dart';
import '../../core/ui/board/board_zones.dart' show BoardDay;
import '../../features/money/presentation/online_payments/online_payment_page.dart';
import '../../features/money/presentation/online_payments/reported_payments_page.dart';
import '../../features/money/presentation/screens/bank_accounts_screen.dart';
import '../../features/money/presentation/screens/bank_statements_screen.dart';
import '../../features/money/presentation/screens/expense_categories_screen.dart';
import '../../features/money/presentation/screens/guest_passes_screen.dart';
import '../../features/money/presentation/screens/money_hubs_screen.dart';
import '../../features/money/presentation/screens/money_view_data.dart';
import '../../features/money/presentation/screens/payment_term_profiles_screen.dart';
import '../../features/money/presentation/screens/purchase_approvals_screen.dart';
import '../../features/money/presentation/screens/purchase_order_page.dart';
import '../../features/money/presentation/screens/purchase_orders_screen.dart';
import '../../features/money/presentation/screens/recorded_payments_screen.dart';
import '../../features/money/presentation/screens/recurring_costs_screen.dart';
import '../../features/money/presentation/screens/service_categories_screen.dart';
import '../../features/money/presentation/screens/supplier_contact_roles_screen.dart';
import '../../features/money/presentation/screens/suppliers_desk.dart';
import '../../features/money/presentation/screens/suppliers_screen.dart';
import '../../features/money/presentation/screens/use_catalogue_screen.dart';
import '../../features/money/presentation/widgets/purchase_order_record.dart';
import '../../features/money/presentation/widgets/purchases_sheet.dart';
import '../../features/money/presentation/widgets/recurring_cost_record.dart';
import '../../features/sessions/domain/studio_pages.dart' show feePageFeatures, mayManageFees;
import '../../features/sessions/presentation/session_fee_statement_screen.dart';
import '../../features/sessions/presentation/session_fee_statements_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../catalogue_editors.dart';
import '../route_access.dart';
import '../route_env.dart';

/// The delivered invoice of a linked business the page of purchases opens, as [Routes.deliveredInvoice] writes it.
const _invoiceParam = 'invoice';

/// The purchase side: the hub, the approvals queue and the suppliers.
/// Who writes a purchase order: a buyer, in a space that has the orders.
const _orderWriteAccess = RouteAccess(
  permission: WorkspacePermission.managePurchases,
  features: [WorkspaceFeature.purchases, WorkspaceFeature.purchaseOrders],
  to: '/money/purchase-orders',
);

/// What the business pays its suppliers again and again, each cost at its own address.
GoRoute _recurringCostRoute(RouteEnv env) => GoRoute(
  path: Routes.moneyRecurringCosts,
  onExit: leaveRecord,
  redirect: env.guard(_recurringCostAccess),
  builder: (context, state) => const RecurringCostsScreen(),
  routes: [
    GoRoute(
      path: ':id',
      onExit: leaveRecord,
      pageBuilder: (context, state) => recordPage(context, state, (id) => RecurringCostRecord(costId: id)),
    ),
  ],
);

/// Who sees what the business pays regularly: whoever manages the purchases, with both functions on.
const _recurringCostAccess = RouteAccess(
  permission: WorkspacePermission.managePurchases,
  features: [WorkspaceFeature.purchases, WorkspaceFeature.scheduledExpenses],
  to: '/money',
);

List<RouteBase> purchaseRoutes(RouteEnv env) {
  return [
    // #2577 — the purchase side on its own page.
    GoRoute(
      path: '/money/purchases',
      onExit: leaveRecord,
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.purchases], to: '/money'),
      ),
      builder: (context, state) => PurchasesHubScreen(opensInvoice: state.uri.queryParameters[_invoiceParam]),
      // #3615 — a document's address: beside the purchases table on a large
      // window, a page of its own otherwise.
      routes: [
        GoRoute(
          path: 'doc/:id',
          onExit: leaveRecord,
          pageBuilder: (context, state) => recordPage(
            context,
            state,
            (id) => Consumer(
              builder: (context, ref, _) => PurchaseRecord(
                workspaceId:
                    ref.watch(currentWorkspaceProvider).value?.id ?? '',
                purchaseId: id,
                held: MoneyViewData.purchasePermissionNames(ref),
              ),
            ),
          ),
        ),
      ],
    ),
    // #3070 — what waits for a decision, with the count on its drawer entry.
    GoRoute(
      path: '/money/purchases/approvals',
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.purchases], to: '/money'),
      ),
      builder: (context, state) => const PurchaseApprovalsScreen(),
    ),
    // #2578 — the payments behind the collected figure, for its window.
    GoRoute(
      path: '/money/payments',
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.moneyTab], to: '/money'),
      ),
      builder: (context, state) => RecordedPaymentsScreen(
        from: state.uri.queryParameters['from'],
        to: state.uri.queryParameters['to'],
      ),
    ),
    ..._onlinePaymentRoutes(env),
    // The original short link goes through the canonical route's guards.
    GoRoute(
      path: '/suppliers',
      redirect: (context, state) => '/money/suppliers',
    ),
    // The money master data a desk sells or files under (#4718 Master data).
    ..._moneyMasterDataRoutes(env),
    // #3070 — the suppliers as a screen: list, search, a deep link.
    GoRoute(
      path: '/money/suppliers',
      onExit: leaveRecord,
      redirect: env.guard(RouteAccess.sharedBy(supplierFeatures, to: '/money')),
      builder: (context, state) => const SuppliersScreen(),
      // #3615 — a supplier's address: beside the table on a large window,
      // their payables as a page otherwise.
      routes: [
        GoRoute(
          path: ':id',
          onExit: leaveRecord,
          pageBuilder: (context, state) => recordPage(
            context,
            state,
            (id) => Consumer(
              builder: (context, ref, _) => SupplierRecord(
                workspaceId:
                    ref.watch(currentWorkspaceProvider).value?.id ?? '',
                supplierId: id,
                held: MoneyViewData.purchasePermissionNames(ref),
              ),
            ),
          ),
        ),
      ],
    ),
    // what the business owes its freelance teachers, by month, and one supplier's statement
    GoRoute(
      path: Routes.moneyFeeStatements,
      redirect: env.guard(RouteAccess(features: feePageFeatures, when: (c) => mayManageFees(c.permissions))),
      builder: (context, state) => SessionFeeStatementsScreen(
        month: Day.tryParse(state.uri.queryParameters[SessionFeeStatementsScreen.monthQuery])?.date,
      ),
      routes: [
        GoRoute(
          path: ':supplierId',
          builder: (context, state) => SessionFeeStatementScreen(
            supplierId: state.pathParameters['supplierId'] ?? '',
            month: Day.tryParse(state.uri.queryParameters[SessionFeeStatementsScreen.monthQuery])?.date,
          ),
        ),
      ],
    ),
    _recurringCostRoute(env),
    // #3307 — the space's orders to its suppliers.
    GoRoute(
      path: '/money/purchase-orders',
      onExit: leaveRecord,
      redirect: env.guard(
        const RouteAccess(
          features: [
            WorkspaceFeature.purchases,
            WorkspaceFeature.purchaseOrders,
          ],
          to: '/money',
        ),
      ),
      builder: (context, state) => const PurchaseOrdersScreen(),
      // #3608 — the order's form is a long task: a page with an address.
      // Writing it is a buyer's (managePurchases); the list is read by
      // finance too.
      routes: [
        GoRoute(
          path: 'new',
          redirect: env.guard(_orderWriteAccess),
          builder: (context, state) => PurchaseOrderPage(
            supplierId: state.uri.queryParameters[supplierQuery],
            projectId: state.uri.queryParameters[projectQuery],
          ),
        ),
        // #3842 — an order's address: beside the orders table on a large
        // window, a page of its own otherwise. The segment before the id
        // keeps `new` from being read as an order.
        GoRoute(
          path: 'order/:id',
          onExit: leaveRecord,
          pageBuilder: (context, state) => recordPage(
            context,
            state,
            (id) => PurchaseOrderRecord(orderId: id),
          ),
        ),
        GoRoute(
          path: ':id/edit',
          redirect: env.guard(_orderWriteAccess),
          builder: (context, state) =>
              PurchaseOrderPage(orderId: state.pathParameters['id']),
        ),
      ],
    ),
  ];
}

/// The money master data: the passes sold at the desk, the bank accounts, the expense and service categories,
/// the payment-term profiles and the supplier contact roles.
List<RouteBase> _moneyMasterDataRoutes(RouteEnv env) {
  return [
    // #3308 — passes sold at the desk to guests who are not members.
    GoRoute(
      path: Routes.useCatalogue,
      builder: (context, state) => UseCatalogueScreen(
        editor: studioCatalogueEditor,
      ), // #4718 (Master data)
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.useCatalogue],
          permission: WorkspacePermission.manageBilling,
          to: '/money',
        ),
      ),
    ),
    GoRoute(
      path: Routes.guestPasses,
      redirect: env.guard(
        const RouteAccess(
          // #3550 — a pass books a place for its guest.
          features: [
            WorkspaceFeature.placeBooking,
            WorkspaceFeature.guestPasses,
          ],
          to: '/money',
        ),
      ),
      builder: (context, state) => const GuestPassesScreen(),
    ),
    // #4496 — the bank accounts statements are imported into (Master data).
    GoRoute(
      path: Routes.moneyBankAccounts,
      builder: (context, state) => const BankAccountsScreen(),
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.bankImport],
          to: '/money',
        ),
      ),
    ),
    // #5136 -- the bank statements: load a file, map its movements.
    GoRoute(
      path: Routes.moneyBank,
      builder: (context, state) =>
          BankStatementsScreen(matching: state.uri.queryParameters.containsKey(BankStatementsScreen.matchQuery)),
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.bankImport],
          to: '/money',
        ),
      ),
    ),
    // #4512 — the categories an expense is filed under; #4522 — the payment-term profiles; #4529 — the service categories (Master data).
    GoRoute(
      path: Routes.moneyExpenseCategories,
      builder: (context, state) => const ExpenseCategoriesScreen(),
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.expenseCategories],
          to: '/money',
        ),
      ),
    ),
    GoRoute(
      path: Routes.moneyServiceCategories,
      builder: (context, state) => const ServiceCategoriesScreen(),
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.serviceCategories],
          to: '/money',
        ),
      ),
    ),
    GoRoute(
      path: Routes.moneyPaymentTermProfiles,
      builder: (context, state) => const PaymentTermProfilesScreen(),
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.paymentTermProfiles],
          to: '/money',
        ),
      ),
    ),
    GoRoute(
      path: Routes.moneySupplierContactRoles,
      builder: (context, state) => const SupplierContactRolesScreen(),
      redirect: env.guard(
        RouteAccess.sharedBy(supplierFeatures, and: const [WorkspaceFeature.supplierContacts], to: '/money'),
      ),
    ),
  ];
}

/// What a provider reported about the online payments afterwards: the list, and the page of one, which is the customer's
/// too.
List<RouteBase> _onlinePaymentRoutes(RouteEnv env) => [
  GoRoute(
    path: '/money/online-payments',
    redirect: env.guard(
      const RouteAccess(features: [WorkspaceFeature.moneyTab], to: '/money'),
    ),
    builder: (context, state) => const ReportedPaymentsPage(),
  ),
  GoRoute(
    path: '/money/online-payments/:id',
    redirect: env.guard(
      const RouteAccess(features: [WorkspaceFeature.moneyTab], to: '/money'),
    ),
    builder: (context, state) => OnlinePaymentPage.at(state.uri),
  ),
];
