// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — feature route list: invoicing, VAT, billing, services, payment configuration and the account's finances.
// A route is one GoRoute and its RouteAccess here; router.dart only composes the lists.
import 'package:go_router/go_router.dart';

import '../../core/navigation/list_detail_route.dart';
import '../../core/ui/unsaved_changes_guard.dart' show LeaveGuards;
import '../../core/ui/with_business_time.dart';
import '../../features/money/application/arrived_accounting_sign_in.dart';
import '../../features/money/domain/accounting_sign_in_return.dart';
import '../../features/money/domain/invoicing_wizard.dart';
import '../../features/money/presentation/invoicing/goods_proofs_waiting_screen.dart';
import '../../features/money/presentation/invoicing/invoice_page.dart';
import '../../features/money/presentation/invoicing/invoicing_customer_actions.dart';
import '../../features/money/presentation/screens/accounting_sign_in_return_screen.dart';
import '../../features/money/presentation/screens/billing_screen.dart';
import '../../features/money/presentation/screens/einvoice_page.dart';
import '../../features/money/presentation/screens/invoice_register_screen.dart';
import '../../features/money/presentation/screens/invoices_screen.dart';
import '../../features/money/presentation/screens/invoicing_wizard_screen.dart';
import '../../features/money/presentation/screens/legal_identity_screen.dart';
import '../../features/money/presentation/screens/money_hubs_screen.dart';
import '../../features/money/presentation/screens/my_finances_screen.dart';
import '../../features/money/presentation/screens/my_payment_terms_screen.dart';
import '../../features/money/presentation/screens/number_sequences_screen.dart';
import '../../features/money/presentation/screens/payment_config_screen.dart';
import '../../features/money/presentation/screens/repartition_wizard_screen.dart';
import '../../features/money/presentation/screens/report_editor_screen.dart';
import '../../features/money/presentation/screens/services_screen.dart';
import '../../features/money/presentation/screens/vat_declarations_screen.dart';
import '../../features/money/presentation/screens/vat_return_page.dart';
import '../../features/money/presentation/screens/vat_screen.dart';
import '../../features/money/presentation/screens/workspace_status_screen.dart';
import '../../features/money/presentation/standalone/standalone_invoice_screen.dart';
import '../../features/money/presentation/widgets/expense_repartition_sheet.dart'
    show expenseRepartitionPage;
import '../../features/money/presentation/widgets/settlement_sheet.dart'
    show settlementPage;
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../route_access.dart';
import '../route_env.dart';
import 'accounting_book_routes.dart';
import 'me_adapters.dart';
import 'purchase_routes.dart';
import 'till_route.dart' show tillRoutes;

/// The part of an address that names the record a page is about.
const _idParam = 'id';

/// What of a list its address asks for, such as the open invoices.
const _showParam = 'show';

/// Routes of the money feature.
List<RouteBase> moneyRoutes(RouteEnv env) => [
  ..._invoicingRoutes(env),
  ...purchaseRoutes(env),
  ..._financeRoutes(env),
];

/// The invoices with the pages under their address: an invoice, a customer
/// and a customer's payments to match.
GoRoute _invoicesRoute(RouteEnv env) => GoRoute(
  path: '/invoices',
  onExit: leaveRecord,
  redirect: env.guard(
    const RouteAccess(features: [WorkspaceFeature.invoicing], to: '/money'),
  ),
  // a figure of what is left to collect asks for the open ones
  builder: (context, state) => InvoicesScreen(openOnly: state.uri.queryParameters[_showParam] == 'open'),
  // #3607 — an open invoice's address: beside the list on a large
  // window, a page of its own otherwise.
  routes: [
    // #3614 — a customer's address, the same way.
    GoRoute(
      path: 'customer/:id',
      onExit: leaveRecord,
      pageBuilder: (context, state) => recordPage(
        context,
        state,
        (id) => CustomerRecord(customerId: id),
      ),
    ),
    // The payments of a customer that wait for an invoice: a page of its
    // own at every width.
    GoRoute(
      path: 'to-match/:id',
      builder: (context, state) => CustomerPaymentsToMatch(
        customerId: state.pathParameters[_idParam] ?? '',
      ),
    ),
    // The invoices whose transport papers are not complete: a page of its own at every width.
    GoRoute(path: 'goods-proofs', builder: (context, state) => const GoodsProofsWaitingScreen()),
    GoRoute(
      path: ':id',
      onExit: leaveRecord,
      pageBuilder: (context, state) => recordPage(
        context,
        state,
        (id) => InvoicePage(invoiceId: id),
      ),
    ),
  ],
);

List<RouteBase> _invoicingRoutes(RouteEnv env) {
  return [
    GoRoute(
      path: '/payment-config',
      onExit: (_, _) => LeaveGuards.mayLeave(), // #5148 any way out asks as Back does
      redirect: env.guard(
        const RouteAccess(
          permission: WorkspacePermission.manageIntegrations,
          features: [WorkspaceFeature.onlinePayments],
        ),
      ),
      builder: (context, state) => const PaymentConfigScreen(),
    ),
    GoRoute(
      path: '/billing', onExit: (_, _) => LeaveGuards.mayLeave(), // #4686 any way out asks as Back does
      // Fee bands and subscription levels are money functionality.
      redirect: env.guard(
        const RouteAccess(
          permission: WorkspacePermission.manageBilling,
          features: [WorkspaceFeature.moneyTab],
        ),
      ),
      builder: (context, state) => const BillingScreen(),
    ),
    ...tillRoutes(env),
    _invoicesRoute(env),
    // The sortable register (0072): every member reads their own, an
    // issuer the whole workspace's.
    GoRoute(
      path: '/invoice-register',
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.invoicing], to: '/money'),
      ),
      // #2578 — a drill-through from a figure narrows it to the figure's
      // months; a missing or malformed pair shows the whole register.
      builder: (context, state) => InvoiceRegisterScreen(
        from: state.uri.queryParameters['from'],
        to: state.uri.queryParameters['to'],
      ),
    ),
    // Where invoices are sent through (0073), and the inbox of those that arrive: one address, whose page shows each
    // person their part.
    GoRoute(
      path: '/einvoice-config',
      onExit: (_, _) => LeaveGuards.mayLeave(), // #5148 any way out asks as Back does
      // #2137 — the credentials RPCs ask manageIntegrations; the inbox is read by whoever sees the finances, and there
      // is one only while receiving is on.
      redirect: env.guard(
        const RouteAccess(
          permission: WorkspacePermission.manageIntegrations,
          features: [WorkspaceFeature.invoicing],
          to: '/money',
          or: RouteAccess(
            permission: WorkspacePermission.viewFinances,
            features: [WorkspaceFeature.invoicing, WorkspaceFeature.einvoiceCustomerDelivery],
            to: '/money',
          ),
        ),
      ),
      builder: (context, state) => const EInvoicePage(),
    ),
    // #513 — the central role→permission matrix. Anyone with a role
    // can READ it; editing needs manageRoles (enforced in-screen and
    // by the RPC).
    // #827 — the invoicing wizard.
    GoRoute(
      path: '/invoicing/wizard',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.invoicingWizard],
          to: '/money',
        ),
      ),
      builder: (context, state) => WithBusinessTime(
        child: InvoicingWizardScreen(
          initialRun: WizardRun.values.asNameMap()[state.uri.queryParameters['run'] ?? ''],
        ),
      ),
    ),
    // #4165 — a standalone customer invoice: customer, lines, preview, issue.
    GoRoute(
      path: '/invoicing/standalone/new',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.standaloneInvoicing],
          to: '/money',
        ),
      ),
      builder: (context, state) => StandaloneInvoiceScreen.at(state.uri),
    ),
    // #822 — the report editor as a full-screen designer.
    GoRoute(
      path: '/report-editor',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.reportDesigner],
          to: '/money',
        ),
      ),
      builder: (context, state) => const ReportEditorScreen(),
    ),
    // #902 — the conditions this member's documents print, read-only.
    GoRoute(
      path: '/settings/payment-terms',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.memberPaymentTerms],
          to: '/settings',
        ),
      ),
      builder: (context, state) => const MyPaymentTermsScreen(),
    ),
    // #925 — how every journal numbers its documents, one screen.
    GoRoute(
      path: '/settings/number-sequences',
      onExit: (_, _) => LeaveGuards.mayLeave(), // #4877 any way out asks as Back does
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.numberSequences],
          to: '/settings',
        ),
      ),
      builder: (context, state) => const NumberSequencesScreen(),
    ),
  ];
}

List<RouteBase> _financeRoutes(RouteEnv env) {
  return [
    // #3614 — Sales opens on the invoicing home; the hub's links are the
    // Sales group of the menu. The address stays for the links to it.
    GoRoute(path: '/money/sales', redirect: (context, state) => '/invoices'),
    GoRoute(
      path: '/money/accounting',
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.moneyTab], to: '/money'),
      ),
      builder: (context, state) => const AccountingHubScreen(),
    ),
    _accountingSignInRoute(env),
    ...accountingBookRoutes(env), // #3616, #4645
    GoRoute(
      path: '/money/cash',
      redirect: env.cashRedirect,
      builder: (context, state) => const CashHubScreen(),
    ),
    // #934 — the treasurer's view, and the guided repartition.
    GoRoute(
      path: '/money/status',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.workspaceStatus],
          to: '/money',
        ),
      ),
      builder: (context, state) => WithBusinessTime(
        child: WorkspaceStatusScreen(
          from: state.uri.queryParameters['from'],
          to: state.uri.queryParameters['to'],
        ),
      ),
    ),
    // The two assistants the invoices screen opens over itself:
    // a typed link opens them only while their feature is on.
    expenseRepartitionPage.route(
      onExit: (_, _) => LeaveGuards.mayLeave(), // #5242 any way out asks as Back does
      guard: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.expenseRepartition],
          to: '/money',
        ),
      ),
    ),
    settlementPage.route(
      guard: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.invoiceSettlement],
          to: '/money',
        ),
      ),
    ),
    GoRoute(
      path: '/money/repartition-wizard',
      onExit: (_, _) => LeaveGuards.mayLeave(), // #5148 any way out asks as Back does
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.expenseRepartitionWizard],
          to: '/money',
        ),
      ),
      builder: (context, state) => const WithBusinessTime(child: RepartitionWizardScreen()),
    ),
    // The workspace's legal identity (0069) — owner-only, and only
    // where invoices exist at all.
    GoRoute(
      path: '/legal-identity', onExit: (_, _) => LeaveGuards.mayLeave(), // #4686 any way out asks as Back does
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.invoicing],
          bypass: RoleBypass.owner,
          to: '/money',
        ),
      ),
      builder: (context, state) => const LegalIdentityScreen(),
    ),
    GoRoute(
      path: '/vat-declarations',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.invoicing, WorkspaceFeature.vatDeclarations],
          // #4655 — read by who reads the finances (vat_declarations_select); prepared and filed by the owner
          // (save_vat_declaration, mark_vat_declaration_submitted), whose buttons the page shows them alone.
          permission: WorkspacePermission.viewFinances,
          bypass: RoleBypass.owner,
          to: '/money',
        ),
      ),
      builder: (context, state) => const VatDeclarationsScreen(),
      // #3616 — a return as a long task at its address.
      routes: [
        GoRoute(
          path: ':id',
          builder: (context, state) =>
              VatReturnPage(declarationId: state.pathParameters[_idParam] ?? ''),
        ),
      ],
    ),
    GoRoute(
      path: '/vat', onExit: (_, _) => LeaveGuards.mayLeave(), // #4686 any way out asks as Back does
      // #2137 — set_vat_rates asks manageBilling.
      redirect: env.guard(
        const RouteAccess(
          permission: WorkspacePermission.manageBilling,
          features: [WorkspaceFeature.vatManagement],
          to: '/money',
        ),
      ),
      builder: (context, state) => const VatScreen(),
    ),
    GoRoute(
      path: '/services',
      redirect: env.guard(
        const RouteAccess(
          permission: WorkspacePermission.manageServices,
          features: [WorkspaceFeature.services],
        ),
      ),
      builder: (context, state) => const ServicesScreen(),
    ),
    // Account history and applicant chat survive a refused membership.
    GoRoute(
      path: '/account-activity',
      // #2552 — under the personal shell this is /me/data?view=finances.
      redirect: (context, state) => personalShellAdapter(env, state),
      builder: (context, state) =>
          MyFinancesScreen(workspaceId: state.uri.queryParameters['workspace']),
    ),
  ];
}

/// #3906 — an accounting target's sign-in, completed by the signed-in person;
/// the router took its code and state out of the address. While a return
/// waits to be completed the page stays — right after a sign-in the switches
/// may still be the defaults — and the server decides switch and right on
/// completion; with none waiting the guard applies.
GoRoute _accountingSignInRoute(RouteEnv env) {
  final guard = env.guard(
    const RouteAccess(
      features: [WorkspaceFeature.accountingConnectors],
      to: '/money/accounting',
    ),
  );
  return GoRoute(
    path: accountingSignInReturnPath,
    redirect: (context, state) =>
        env.ref.read(arrivedAccountingSignInProvider).holds
            ? null
            : guard(context, state),
    builder: (context, state) => const AccountingSignInReturnScreen(),
  );
}
