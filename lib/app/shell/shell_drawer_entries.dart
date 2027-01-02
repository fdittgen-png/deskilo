// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — what the drawer offers, as data: every destination of the
// navigation, administration, reporting and account groups with the
// permission and feature that earn it. It was 120 lines of
// ShellDrawer.build; the entries, keys and conditions are unchanged.

import 'package:flutter/material.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/l10n/lexicon.dart';
import '../../core/navigation/routes.dart';
import '../../core/shortcuts/shortcut_scope.dart';
import '../../features/sessions/domain/studio_pages.dart' show feePageFeatures, mayManageFees;
import '../../features/task_recorder/presentation/recorder_addresses.dart'
    show businessTaskWizardRoute;
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../l10n/app_localizations.dart';
import '../desk_members/employees_access.dart';
import '../master_data/master_data_kinds.dart';
import '../members_entry.dart';
import '../space_rental/rate_card_access.dart';
import 'shell_attention_entries.dart';
import 'shell_destinations.dart';
import 'shell_drawer_entry.dart';
import 'shell_main_entries.dart';
import 'shell_nav_entries.dart';

export 'shell_drawer_entry.dart';

/// Closes the drawer [context] lies in, before a line of the menu opens its page; the menu beside the page
/// ([permanent]) stays. It never pops the navigator: a second tap while the drawer slides shut would take the page
/// the first one opened.
void leaveDrawer(BuildContext context, {required bool permanent}) {
  if (permanent) return;
  final frame = Scaffold.of(context);
  // A finger on the closing drawer holds it and takes a step of Back for it, and closeDrawer does nothing for a drawer
  // already on its way. Opened first, it closes from where it is and gives that step back.
  if (!frame.isDrawerOpen) frame.openDrawer();
  frame.closeDrawer();
}

/// The drawer's entries for one person in one workspace.
class DrawerEntries {
  DrawerEntries({
    required this.context,
    required this.features,
    required this.permissions,
    required this.accountMenu,
    required this.permanent,
    required this.visibleBranches,
    this.navs,
    this.path = '',
    required this.tabTitles,
    required this.currentIndex,
    required this.onBranch,
    required this.go,
    this.setupOpen = false,
    this.openToPay,
    this.openBankStatements,
    this.actsAsOwner = false,
  });

  final BuildContext context;
  final Set<WorkspaceFeature> features;
  final Set<WorkspacePermission> permissions;
  final bool accountMenu;
  final bool permanent;
  final List<int> visibleBranches;

  /// #3551 — the shell's destination table; null: one entry per branch.
  final List<ShellNav>? navs;

  /// The location on screen, for a destination selected by its location.
  final String path;
  final List<String> tabTitles;
  final int currentIndex;
  final ValueChanged<int> onBranch;

  /// #3077 — the setup guide has a milestone open: its door is offered.
  final bool setupOpen;

  /// Opens the existing workspace-wide payable flow.
  final VoidCallback? openToPay;

  /// #3926 — opens the bank statements; null when the person may not read
  /// them or the bank import is off.
  final VoidCallback? openBankStatements;

  /// #4655 — the owner, or an active co-owner: the pages only they open (their routes' owner bypass) are offered
  /// to them alone.
  final bool actsAsOwner;

  /// Leaves the drawer and goes (or pushes) to [route].
  final void Function(String route, {bool push}) go;

  AppLocalizations get l10n => context.l10n;
  AppLocalizations get labels => l10n;

  // #2137 — each entry asks the permission its route asks, so a member
  // given it through a role finds the way there.
  bool may(WorkspacePermission p) => permissions.contains(p);

  /// #3550 — a place entry: the places are on, [p] is held and, when named,
  /// [also] is on too.
  bool mayOnPlaces(WorkspacePermission p, [WorkspaceFeature? also]) =>
      features.contains(WorkspaceFeature.placeBooking) &&
      may(p) &&
      (also == null || features.contains(also));

  /// #4620 — search on a narrow window, the main activities (shell_main_entries.dart),
  /// then the other destinations; a main activity is also in its group (#4836).
  List<DrawerEntry> navigation({MainActivityLead lead = MainActivityLead.none}) {
    final destinations = _destinations();
    final main = mainActivityEntries(destinations, lead: lead);
    return <DrawerEntry>[
      // #3610 — on a narrow window search is the drawer's first entry: the
      // bar keeps its controls. The desk has its bar's button.
      if (!permanent && features.contains(WorkspaceFeature.quickSearch))
        DrawerEntry('drawer-search', Icons.search, l10n.invoicingSearch, () {
          final open = ShortcutHost.searchOf(context);
          leaveDrawer(context, permanent: permanent);
          open?.call();
        }),
      ...main,
      for (final e in destinations)
        if (!main.any((m) => m.key == e.key)) e,
    ];
  }

  /// The destinations of the bar and the drawer, in their own order.
  List<DrawerEntry> _destinations() {
    return <DrawerEntry>[
      if (mayOnPlaces(WorkspacePermission.makeReservations))
        DrawerEntry(
          'drawer-reserve',
          shellBranchIcon(ShellBranch.reserve),
          lexiconText(
            context,
            key: 'shellReserveButton',
            fallback: l10n.shellReserveButton,
          ),
          () {
            leaveDrawer(context, permanent: permanent);
            onBranch(ShellBranch.reserve);
          },
          selected: currentIndex == ShellBranch.reserve,
        ),
      // #4673 — what needs the person, right after Classes (after Reserve without them).
      ...withAttention(navTableEntries()),
      // Events live in the calendar when it holds the alerts: no entry then.
      if (features.contains(WorkspaceFeature.eventsTab) &&
          !calendarHoldsAlerts(features) &&
          may(WorkspacePermission.useMessages))
        DrawerEntry(
          'drawer-events',
          Icons.notifications_outlined,
          lexiconText(context, key: 'tabEvents', fallback: l10n.tabEvents),
          () => go('/events', push: false),
        ),
      // a member's own time on projects: theirs like the calendar, never a page of Sales
      if (features.containsAll({WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.projectTime}) && may(WorkspacePermission.recordProjectTime))
        DrawerEntry('drawer-time', Icons.timer_outlined, l10n.projectsKindTime, () => go(Routes.memberTime), route: Routes.memberTime),
    ];
  }

  /// The purchases, cash and accounting pages of #2577, each one door for
  /// whoever holds what its page asks (the sales page is the Sales group
  /// since #3614).
  List<DrawerEntry> money() {
    final money = features.contains(WorkspaceFeature.moneyTab);
    return <DrawerEntry>[
      if (features.contains(WorkspaceFeature.purchases) &&
          (may(WorkspacePermission.viewMyMoney) ||
              may(WorkspacePermission.viewFinances) ||
              may(WorkspacePermission.managePurchases)))
        DrawerEntry('drawer-purchases', Icons.shopping_cart_outlined,
            l10n.hubPurchasesTitle, () => go('/money/purchases'),
            route: '/money/purchases'),
      // #3070 — the payees, for whoever opens their page.
      if (suppliersOpenWith(features) &&
          (may(WorkspacePermission.viewFinances) ||
              may(WorkspacePermission.manageBilling) ||
              may(WorkspacePermission.managePurchases)))
        DrawerEntry('drawer-suppliers', Icons.storefront_outlined,
            l10n.bookRoleSuppliers, () => go('/money/suppliers'),
            route: '/money/suppliers'),
      ..._recurringCosts(),
      // what the freelance teachers earn, beside the suppliers it is owed to
      if (feePageFeatures.every(features.contains) && mayManageFees(permissions))
        DrawerEntry('drawer-fee-statements', Icons.request_quote_outlined, l10n.sessionFeesTitle,
            () => go(Routes.moneyFeeStatements),
            route: Routes.moneyFeeStatements),
      ..._purchaseOrders(),
      // #3070 — the documents waiting for a decision; the drawer badges it.
      if (features.contains(WorkspaceFeature.purchases) &&
          may(WorkspacePermission.approveExpenses))
        DrawerEntry('drawer-purchase-approvals', Icons.task_alt_outlined,
            l10n.purchaseApprovalsTitle,
            () => go('/money/purchases/approvals'),
            route: '/money/purchases/approvals'),
      if (features.contains(WorkspaceFeature.purchases) &&
          (may(WorkspacePermission.viewFinances) ||
              may(WorkspacePermission.managePurchases)) &&
          openToPay != null)
        DrawerEntry('drawer-purchases-to-pay', Icons.outbox_outlined,
            l10n.cashHubToPay, openToPay!),
      // #3926 — at the desk the cash page's doors are the Cash group's
      // entries ([cashPages]); the phone keeps the page.
      if (!permanent &&
          money &&
          (may(WorkspacePermission.viewFinances) ||
              may(WorkspacePermission.manageBilling) ||
              may(WorkspacePermission.managePurchases)))
        DrawerEntry('drawer-cash', Icons.account_balance_outlined,
            l10n.hubCashTitle, () => go('/money/cash'),
            route: '/money/cash'),
    ];
  }

  /// What the business pays its suppliers again and again, for whoever manages the purchases.
  List<DrawerEntry> _recurringCosts() => [
    if (features.contains(WorkspaceFeature.purchases) &&
        features.contains(WorkspaceFeature.scheduledExpenses) &&
        may(WorkspacePermission.managePurchases))
      DrawerEntry('drawer-recurring-costs', Icons.event_repeat_outlined, l10n.recurringCostsTitle,
          () => go(Routes.moneyRecurringCosts),
          route: Routes.moneyRecurringCosts),
  ];

  /// #3307 — the space's orders to its suppliers, for a buyer or a
  /// finance reader.
  List<DrawerEntry> _purchaseOrders() => [
    if (features.contains(WorkspaceFeature.purchases) &&
        features.contains(WorkspaceFeature.purchaseOrders) &&
        (may(WorkspacePermission.viewFinances) ||
            may(WorkspacePermission.managePurchases)))
      DrawerEntry('drawer-purchase-orders', Icons.local_shipping_outlined,
          l10n.purchaseOrdersTitle, () => go('/money/purchase-orders'),
          route: '/money/purchase-orders'),
  ];

  /// The accounting and VAT entries of Finance: the one place the books,
  /// their export and import, the VAT and the legal identity are reached.
  List<DrawerEntry> accounting() {
    final invoicing = features.contains(WorkspaceFeature.invoicing);
    final billing = may(WorkspacePermission.manageBilling);
    return <DrawerEntry>[
      if (features.contains(WorkspaceFeature.moneyTab) &&
          accountingPageRights.any(may))
        DrawerEntry('drawer-accounting', Icons.menu_book_outlined,
            l10n.hubAccountingTitle, () => go('/money/accounting'),
            route: '/money/accounting'),
      if (invoicing &&
          (may(WorkspacePermission.viewFinances) ||
              may(WorkspacePermission.issueInvoices)))
        DrawerEntry('drawer-accounting-export', Icons.file_download_outlined,
            l10n.invoiceAccountingExport, () => go('/invoice-register'),
            route: '/invoice-register'),
      // #4645 — the chart of accounts: who reads the books (0338).
      if (features.contains(WorkspaceFeature.moneyTab) &&
          features.contains(WorkspaceFeature.accountingBook) &&
          (billing || may(WorkspacePermission.viewFinances)))
        DrawerEntry('drawer-book-chart', Icons.account_tree_outlined,
            l10n.bookChartPageTitle, () => go(Routes.bookChart),
            route: Routes.bookChart),
      if (features.contains(WorkspaceFeature.vatManagement) && billing)
        DrawerEntry('drawer-vat', Icons.percent_outlined, l10n.vatTitle,
            () => go('/vat'),
            route: '/vat'),
      if (invoicing &&
          features.contains(WorkspaceFeature.vatDeclarations) &&
          // #4655 — the route's gate: the owner, or who reads the finances.
          (actsAsOwner || may(WorkspacePermission.viewFinances)))
        DrawerEntry('drawer-vat-declarations', Icons.receipt_long_outlined,
            l10n.vatDeclTitle, () => go('/vat-declarations'),
            route: '/vat-declarations'),
      // #4655 — the legal identity is the owner's: its route and the server's column guard ask the same.
      if (invoicing && actsAsOwner)
        DrawerEntry('drawer-legal-identity', Icons.badge_outlined,
            l10n.legalIdentityTitle, () => go('/legal-identity'),
            route: '/legal-identity'),
    ];
  }

  /// #3282 — one "Configure workspace" door for the whole configuration:
  /// the guide (its overview, tasks and advanced settings) for whoever may
  /// configure, as its routes require; a delegate who may not opens the
  /// deepest page they may — the workspace's settings, the switches, the plan.
  List<DrawerEntry> setupGuide() {
    final target = configureWorkspaceRoute(
      permissions: permissions,
      features: features,
      setupOpen: setupOpen,
    );
    if (target == null) return const [];
    return [
      DrawerEntry(
        'drawer-setup-guide',
        Icons.tune_outlined,
        l10n.configureWorkspaceTitle,
        () => go(target),
        route: target,
      ),
    ];
  }

  List<DrawerEntry> administration() {
    final members = membersEntry(l10n, features, permissions);
    return <DrawerEntry>[
      if (members != null)
        DrawerEntry('drawer-members', Icons.group_outlined, members.title, () => go(members.route), route: members.route),
      // the employees, for whoever reads or manages the pay
      if (readsPay(features, permissions))
        DrawerEntry('drawer-employees', Icons.work_outline, l10n.featureEmployeesTitle,
            () => go(Routes.membersEmployees), route: Routes.membersEmployees),
      // #4485 — every kind of master data, for whoever may open one of them.
      if (masterDataKindsFor(features.contains, permissions).isNotEmpty)
        DrawerEntry('drawer-master-data', Icons.dataset_outlined, l10n.deploymentKindMasterData,
            () => go(Routes.settingsMasterData), route: Routes.settingsMasterData),
      if (mayOnPlaces(WorkspacePermission.workspaceSettings))
        DrawerEntry(
          'drawer-availability',
          Icons.event_busy_outlined,
          l10n.availabilityTitle,
          () => go('/availability'),
          route: '/availability',
        ),
      if (may(WorkspacePermission.manageRoles) &&
          features.contains(WorkspaceFeature.roleManagement))
        DrawerEntry(
          'drawer-roles',
          Icons.admin_panel_settings_outlined,
          l10n.rolesTitle,
          () => go('/roles'),
          route: '/roles',
        ),
      if ((may(WorkspacePermission.viewFinances) ||
              may(WorkspacePermission.issueInvoices)) &&
          features.contains(WorkspaceFeature.invoicing))
        DrawerEntry(
          'drawer-invoices',
          Icons.receipt_long_outlined,
          l10n.featureInvoicing,
          () => go('/invoices'),
          route: '/invoices',
        ),
      if (may(WorkspacePermission.manageIntegrations) &&
          features.contains(WorkspaceFeature.moneyTab))
        DrawerEntry(
          'drawer-payment-methods',
          Icons.account_balance_wallet_outlined,
          l10n.paymentInstructionsTitle,
          () => go('/payment-methods'),
          route: '/payment-methods',
        ),
      if (may(WorkspacePermission.manageIntegrations) &&
          features.contains(WorkspaceFeature.onlinePayments))
        DrawerEntry(
          'drawer-payment-config',
          Icons.credit_card_outlined,
          l10n.payConfigTitle,
          () => go('/payment-config'),
          route: '/payment-config',
        ),
      if (may(WorkspacePermission.operateKiosk) &&
          features.contains(WorkspaceFeature.nfcBadges))
        DrawerEntry(
          'drawer-nfc-config',
          Icons.nfc_outlined,
          l10n.nfcConfigTitle,
          () => go('/nfc-config'),
          route: '/nfc-config',
        ),
      if (may(WorkspacePermission.manageServices) &&
          features.contains(WorkspaceFeature.services))
        DrawerEntry(
          'drawer-services',
          Icons.room_service_outlined,
          l10n.servicesTitle,
          () => go('/services'),
          route: '/services',
        ),
      if (mayOnPlaces(
        WorkspacePermission.manageServices,
        WorkspaceFeature.accessorySupplements,
      ))
        DrawerEntry(
          'drawer-accessories',
          Icons.chair_outlined,
          l10n.accessoriesTitle,
          () => go('/accessories'),
          route: '/accessories',
        ),
      if (may(WorkspacePermission.manageBilling) &&
          features.contains(WorkspaceFeature.moneyTab))
        DrawerEntry(
          'drawer-billing',
          Icons.tune,
          l10n.billingTitle,
          () => go('/billing'),
          route: '/billing',
        ),
      // #4690 — the places' rental prices: who prices a rental, or the rooms practitioners hire, or keeps what the business rents itself.
      if (seesRentedOut(features.contains, permissions) || seesRentedFromOthers(features.contains, permissions))
        DrawerEntry('drawer-space-rental', Icons.key_outlined, l10n.spaceRentalPageTitle, () => go(Routes.spaceRental), route: Routes.spaceRental),
    ];
  }

  /// #2313 — Reporting: every report and the BI in one group, one
  /// sub-item per section the Reports page would show this reader.
  List<DrawerEntry> reporting({
    required List<String> sections,
    required bool Function(String id) onSection,
    required bool comparesSites,
  }) {
    return <DrawerEntry>[
      if (sections.contains('finance'))
        DrawerEntry(
          'drawer-reports-finance',
          Icons.account_balance_outlined,
          labels.uxReportsFinance,
          () => go('/reports?section=finance'),
          selected: onSection('finance'), address: '/reports?section=finance',
        ),
      if (sections.contains('documents'))
        DrawerEntry(
          'drawer-reports-documents',
          Icons.summarize_outlined,
          labels.uxReportsWorkspace,
          () => go('/reports?section=documents'),
          selected: onSection('documents'), address: '/reports?section=documents',
        ),
      // #1923 — the BI area, on every platform.
      if (sections.contains('analytics'))
        DrawerEntry(
          'drawer-bi',
          Icons.insights_outlined,
          labels.biTitle,
          () => go('/bi'),
          route: '/bi',
        ),
      // for whoever may read one of the figures, also without the analytics, while there is more than one site
      if (comparesSites)
        DrawerEntry('drawer-site-figures', Icons.compare_arrows, l10n.siteFiguresTitle, () => go(Routes.siteFigures),
            route: Routes.siteFigures, words: l10n.siteFiguresSearchWords),
      if (sections.contains('templates'))
        DrawerEntry(
          'drawer-reports-templates',
          Icons.edit_note_outlined,
          labels.uxReportsTemplates,
          () => go('/reports?section=templates'),
          selected: onSection('templates'), address: '/reports?section=templates',
        ),
    ];
  }

  /// #4836 — "This space": what belongs to the space rather than to a module.
  List<DrawerEntry> account() {
    return <DrawerEntry>[
      // The task wizard — recordings, guides and tools (it used to hide
      // behind Help's icons).
      if (features.contains(WorkspaceFeature.taskRecorder))
        DrawerEntry(
          'drawer-task-wizard',
          Icons.assistant_navigation,
          l10n.taskWizardTitle,
          () => go(businessTaskWizardRoute),
          route: businessTaskWizardRoute,
        ),
      if (features.contains(WorkspaceFeature.documents) &&
          (may(WorkspacePermission.viewDocuments) ||
              may(WorkspacePermission.manageDocuments)))
        DrawerEntry(
          'drawer-documents',
          Icons.folder_open_outlined,
          l10n.featureDocuments,
          () => go('/documents'),
        ),
      DrawerEntry(
        'drawer-privacy',
        Icons.shield_outlined,
        l10n.privacyTitle,
        () => go('/business-privacy'),
      ),
      // #1598 — the wide shell says the same word as the narrow one: the
      // entry keeps its key and its destination and changes only its
      // name and icon, so a member who administers nothing reads
      // My account here too.
      DrawerEntry(
        'drawer-settings',
        accountMenu ? Icons.account_circle_outlined : Icons.settings_outlined,
        accountMenu ? (l10n.memberAccountTitle) : (l10n.settingsTitle),
        () => go('/settings'),
      ),
    ];
  }
}
