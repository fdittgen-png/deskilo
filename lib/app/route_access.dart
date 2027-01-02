// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who may open which workspace screen — one table, one door.
//
// Everyone in a workspace is a member: they book, check in, message and
// keep their own account. Everything beyond that is held through a
// permission (the role matrix, or a role the workspace defined), and a
// screen that is not in this table is the member's own. A route listed
// here opens only for someone who HOLDS one of its permissions; holding
// none of them is a refusal, whatever the person's title and whether or
// not the menu offered the way there. Deep links, stored shortcuts and
// notification taps all arrive through the router, so this is the one
// place that cannot be walked around. (The server asks the same
// permissions again for everything these screens write.) Even the
// everyday features — the messenger, the reservations, the calendar, the
// directory, one's own account, the shared documents — are listed: a
// member holds them only through a role, and never by default.
import 'package:meta/meta.dart';
import '../core/navigation/routes.dart' show Routes;
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import 'route_classes.dart' show isPersonalLayer;

typedef _P = WorkspacePermission;

/// Route pattern → the permissions of which holding ANY opens it. Read in
/// order, the first matching pattern deciding: a literal path stands before
/// a `:param` sibling that would also match it.
@visibleForTesting
const Map<String, Set<WorkspacePermission>> routePermissions = {
  // The everyday features: held through a role like everything else.
  '/messages': {_P.useMessages},
  '/events': {_P.useMessages},
  '/conversation/:conversationId': {_P.useMessages},
  // the page of a booking: whoever books, and whoever manages the bookings of others
  '/res/:id': {_P.useMessages, _P.makeReservations, _P.manageReservations},
  '/space/:kind/:id': {_P.useMessages, _P.makeReservations},
  // the page of a place: whoever may read one of its lines or comes to it from a page of their own
  '/place/:kind/:id': {
    _P.makeReservations, _P.viewCalendar, _P.manageServices, _P.manageBilling, _P.viewStock, _P.manageStock, //
    _P.issueInvoices, _P.viewFinances, _P.manageLease, _P.manageSites,
  },
  // the figures of the sites: whoever may open one of them; the route asks for the functions and the rest of the rights
  '/site-figures': {_P.viewAnalytics, _P.manageBilling, _P.viewStock, _P.manageStock},
  '/reserve': {_P.makeReservations},
  '/plan': {_P.makeReservations},
  '/calendar': {_P.viewCalendar},
  '/directory': {_P.viewDirectory},
  '/money': {_P.viewMyMoney, _P.viewFinances, _P.issueInvoices, _P.manageBilling},
  // #3627 — what the server's workspace_status asks (MoneyToolRights.status).
  '/money/status': {_P.viewFinances},
  '/money/purchases': {_P.viewMyMoney, _P.viewFinances, _P.managePurchases},
  '/money/purchases/doc/:id': {_P.viewMyMoney, _P.viewFinances, _P.managePurchases},
  '/money/purchases/approvals': {_P.approveExpenses},
  '/money/payments': {_P.viewFinances},
  '/money/online-payments': {_P.viewFinances},
  // the page of one payment is also read by the customer who paid it; the server decides which
  '/money/online-payments/:id': {_P.viewMyMoney, _P.viewFinances, _P.issueInvoices},
  '/money/suppliers': {_P.viewFinances, _P.manageBilling, _P.managePurchases},
  // #4164 — the list reads under the rights that read the customers' money; the
  // editor's own door needs manageBillingCustomers.
  // #4161 — the stock records and one movement: who sees or moves the stock.
  '/stock': {_P.viewStock, _P.manageStock},
  '/stock/movements': {_P.viewStock, _P.manageStock},
  '/stock/movements/:id': {_P.viewStock, _P.manageStock},
  // #4434 — where an item is: read like the stock, and the server asks the same.
  '/stock/where/:itemId': {_P.viewStock, _P.manageStock},
  // #4170 — the goods on their way and the commands that move goods: seen with the stock, run with manageStock.
  '/stock/transfers': {_P.viewStock, _P.manageStock},
  // #4172 — the counts: seen by who sees the stock or approves, counted with manageStock, applied with the approval right.
  '/stock/counts': {_P.viewStock, _P.manageStock, _P.approveStockAdjustments},
  // #4294 — what is low and what to order: seen by who sees the stock or buys; the draft order itself
  // needs managePurchases, which the screen and the server ask.
  '/stock/reorder': {_P.viewStock, _P.manageStock, _P.managePurchases},
  // #4173 — what the goods on hand cost: who reads the finances or manages the purchases (the server asks the same).
  '/stock/value': {_P.viewFinances, _P.managePurchases},
  // The opening stock is entered by who holds both (see [_allOf]), as the server asks.
  '/stock/opening': {_P.manageStock, _P.approveStockAdjustments},
  // #4295 — who counts (the right countStock implies nothing else) or manages the stock.
  '/stock/cycle-counts': {_P.countStock, _P.manageStock},
  '/stock/cycle-counts/:taskId': {_P.countStock, _P.manageStock},
  // #4431 — the expiry report reads like the stock (the server asks the same: it is the stock's own read).
  '/stock/expiry': {_P.viewStock, _P.manageStock},
  '/stock/units': {_P.viewStock, _P.manageStock},
  // #4361 — the item groups read like the stock; changing one is for who manages it (the server asks the same).
  '/stock/groups': {_P.viewStock, _P.manageStock},
  // #4299 — the item registry and the places read like the stock; its settings
  // are for who manages the stock or the configuration, and (#4655) for who
  // changes the stock rules, which ask the workspace settings right.
  '/stock/items': {_P.viewStock, _P.manageStock},
  '/stock/items/:itemId': {_P.viewStock, _P.manageStock},
  '/stock/places': {_P.viewStock, _P.manageStock},
  '/stock/settings': {_P.manageStock, _P.manageConfiguration, _P.workspaceSettings},
  '/money/customers': {_P.manageBillingCustomers, _P.issueInvoices, _P.viewFinances},
  '/money/customer-groups': {_P.manageBillingCustomers, _P.issueInvoices, _P.viewFinances},
  '/money/delivery-charges': {_P.workspaceSettings, _P.issueInvoices, _P.viewFinances}, // any one of them reads the list
  // #4166 — the quotes read under the right to issue or the finances; the server decides who acts.
  '/money/quotes': {_P.issueInvoices, _P.viewFinances},
  // #4366 — the till sells at the counter: a member who may issue invoices.
  '/till': {_P.issueInvoices},
  // #4367 — the cash drawer of the till: the counter opens and closes its session; the finances read every one.
  '/till/drawer': {_P.issueInvoices, _P.viewFinances},
  '/till/day': {_P.viewFinances},
  '/till/journal': {_P.viewFinances}, // #4371
  '/till/reasons': {_P.configureTill}, // #4514
  '/till/categories': {_P.configureTill}, // #4530
  '/till/bills': {_P.recordOutgoingPayments}, // the bills paid from the drawer
  '/till/layout/:tillId': {_P.configureTill}, // #4448
  // #4185 — the counter's receipts: the counter corrects, the finances settle a card answer.
  '/till/receipts': {_P.issueInvoices, _P.viewFinances},
  '/money/quotes/:id': {_P.issueInvoices, _P.viewFinances},
  '/money/quotes/:id/edit': {_P.issueInvoices},
  // #5012 — the projects: who issues invoices, as the drafts a project's entries make ask.
  '/time': {_P.recordProjectTime},
  '/money/projects': {_P.issueInvoices},
  '/money/projects/:id': {_P.issueInvoices},
  '/money/projects/:id/schedule': {_P.issueInvoices},
  // #4178 — the engagements read under the right to issue or the finances.
  '/money/engagements': {_P.issueInvoices, _P.viewFinances},
  '/money/engagements/:id': {_P.issueInvoices, _P.viewFinances},
  // #3615 — a supplier's payables: who reads the finances or the purchases.
  '/money/suppliers/:id': {_P.viewFinances, _P.managePurchases},
  '/money/fee-statements': {_P.managePurchases}, // the page's guard asks for the finances beside it
  '/money/fee-statements/:supplierId': {_P.managePurchases},
  '/money/recurring-costs': {_P.managePurchases},
  '/money/recurring-costs/:id': {_P.managePurchases},
  '/money/purchase-orders': {_P.viewFinances, _P.managePurchases},
  '/money/purchase-orders/order/:id': {_P.viewFinances, _P.managePurchases},
  '/suppliers': {_P.viewFinances, _P.manageBilling, _P.managePurchases},
  '/money/sales': {_P.viewFinances, _P.issueInvoices, _P.manageBilling},
  '/money/accounting': accountingPageRights,
  '/money/accounting/exports': accountingPageRights,
  '/money/accounting/chart': {_P.viewFinances, _P.manageBilling}, // #4645, as book_chart reads (0338)
  '/money/cash': {_P.viewFinances, _P.manageBilling, _P.managePurchases},
  '/money/bank-accounts': {_P.viewFinances, _P.issueInvoices}, // #4496
  '/money/bank': {_P.viewFinances, _P.issueInvoices}, // #5136 the readers of the bank statements
  '/money/expense-categories': {_P.workspaceSettings}, // #4512
  '/money/service-categories': {_P.workspaceSettings}, // #4529
  '/sessions/rooms': {_P.manageServices}, // #3630
  '/sessions/practitioners': {_P.manageServices}, // #3630
  '/sessions/timetable': {_P.manageServices}, // #3631
  '/sessions/products': {_P.manageServices}, // #3633
  '/money/accounting-export-profiles': {_P.workspaceSettings}, // #4532
  '/money/vat-filing-profiles': {_P.workspaceSettings}, // #4533
  '/money/payment-term-profiles': {_P.workspaceSettings}, // #4522
  '/money/supplier-contact-roles': {_P.manageBilling}, // #4518
  '/invoices': {_P.viewMyMoney, _P.viewFinances, _P.issueInvoices},
  '/invoices/goods-proofs': {_P.viewFinances, _P.issueInvoices},
  '/invoices/:id': {_P.viewMyMoney, _P.viewFinances, _P.issueInvoices},
  // #3614 — a customer's page is for who reads the finances or issues.
  '/invoices/customer/:id': {_P.viewFinances, _P.issueInvoices},
  '/invoices/to-match/:id': {_P.viewFinances, _P.issueInvoices},
  '/invoice-register': {_P.viewMyMoney, _P.viewFinances, _P.issueInvoices},
  '/documents': {_P.viewDocuments, _P.manageDocuments},
  '/library': {_P.viewDocuments, _P.manageDocuments},
  '/deployment': {_P.manageConfiguration, _P.deployToDev, _P.deployToProd},
  '/workspace-code': {_P.manageConfiguration, _P.manageMembers},
  '/setup': {_P.manageConfiguration},
  '/setup/levels': {_P.manageConfiguration},
  '/setup/launch': {_P.manageConfiguration},
  '/setup/step/:id': {_P.manageConfiguration},
  '/features': {_P.manageConfiguration},
  '/workspace-settings': {_P.workspaceSettings},
  '/availability': {_P.workspaceSettings},
  '/opening-days': {_P.workspaceSettings}, // #3631
  '/settings/wording': {_P.workspaceSettings},
  '/settings/colours': {_P.workspaceSettings},
  '/settings/questions': {_P.workspaceSettings},
  '/settings/units': {_P.workspaceSettings}, // #4442
  '/settings/values': {_P.workspaceSettings},
  '/settings/devices': {_P.workspaceSettings}, // #4466
  '/settings/customer-links': {_P.manageMembers}, // #4168
  // #4485 — the Master data page: who may open one of its kinds' screens (the
  // page shows each card to whom that screen opens; master_data_test holds
  // this set to the union of theirs).
  '/settings/master-data': {
    _P.workspaceSettings, _P.manageBilling, _P.viewStock, _P.manageStock, _P.manageServices, _P.issueInvoices,
    _P.viewFinances, _P.managePurchases, _P.manageBillingCustomers, _P.manageSites, _P.configureTill,
  },
  // whoever may make one record of a kind a file can bring (take_on_wiring.dart asks the functions as well)
  Routes.takeOn: {_P.manageBillingCustomers, _P.managePurchases, _P.manageStock},
  '${Routes.takeOn}/:id': {_P.manageBillingCustomers, _P.managePurchases, _P.manageStock},
  '/settings/public-page': {_P.workspaceSettings},
  // #4655 — and the owner only: the route's bypass, as the server's column guard on workspaces asks.
  '/legal-identity': {_P.workspaceSettings},
  // the owner only: the route asks for the role, and so does the server
  '/settings/business-move': {_P.workspaceSettings},
  '/settings/system-date': {_P.workspaceSettings},
  '/settings/old-records': {_P.workspaceSettings},
  '/settings/sites': {_P.manageSites},
  '/settings/retention-policies': {_P.workspaceSettings}, // #4534
  '/settings/data-stores': {_P.workspaceSettings}, // #4534
  '/editor': {_P.manageSites},
  '/editor/level/:levelId': {_P.manageSites},
  '/roles': {_P.manageRoles},
  '/settings/roles-of-this-space': {_P.manageRoles},
  '/members': {_P.manageMembers},
  // The first pattern that matches decides, so a literal address comes before
  // its `:id` sibling: listed after it, `/members/:id` would answer for the
  // privacy page and ask for managing the members instead.
  '/members/plans': {_P.manageMembers},
  '/members/plans/:id': {_P.manageMembers},
  // the employees are read by whoever reads the pay, with or without the members' own page
  Routes.membersEmployees: {_P.viewPay, _P.managePay},
  '${Routes.membersEmployees}/:id': {_P.viewPay, _P.managePay},
  '/members/managed': {_P.manageMembers},
  '/members/privacy': {_P.managePrivacy, _P.viewPersonalData},
  '/members/privacy/:id': {_P.managePrivacy, _P.viewPersonalData},
  // the client records' administrator disposes of them, with or without the rights of the privacy page
  Routes.membersRecordDisposal: {_P.administerClientRecords},
  '/members/:id': {_P.manageMembers},
  '/money/guest-passes': {_P.issueInvoices, _P.manageServices},
  '/validation': {_P.manageValidation},
  '/invoicing/wizard': {_P.issueInvoices},
  '/invoicing/standalone/new': {_P.issueInvoices},
  '/money/repartition-wizard': {_P.issueInvoices, _P.manageBilling},
  // As set_invoice_pdf_template asks: nobody works in a designer they cannot save in.
  '/report-editor': {_P.designDocuments},
  '/billing': {_P.manageBilling},
  // #4690, as set_space_rental_fees_v1; and who prices the rooms practitioners hire (rate_card_access.dart)
  // and who keeps the lease or the rented floors
  '/money/space-rental': {_P.manageBilling, _P.manageServices, _P.manageLease, _P.manageSites},
  '/money/catalogue': {_P.manageBilling}, // #4718, as the pricing pages it opens
  '/settings/number-sequences': {_P.manageBilling},
  '/vat': {_P.manageBilling},
  // #4655 — the declarations are read under the finances (the server's read); the owner prepares and files them.
  '/vat-declarations': {_P.viewFinances},
  '/vat-declarations/:id': {_P.viewFinances},
  '/services': {_P.manageServices},
  '/accessories': {_P.manageServices},
  '/payment-methods': {_P.manageIntegrations},
  '/payment-config': {_P.manageIntegrations},
  // the platform's settings, or the received invoices alone (einvoice_page.dart)
  '/einvoice-config': {_P.manageIntegrations, _P.viewFinances},
  '/settings/assistants': {_P.manageIntegrations},
  '/settings/assistant-setup': {_P.manageIntegrations},
  '/nfc-config': {_P.operateKiosk},
  '/badge-kiosks': {_P.operateKiosk},
};

bool _matches(String pattern, String path) {
  final want = pattern.split('/');
  final have = path.split('/');
  if (want.length != have.length) return false;
  for (var i = 0; i < want.length; i++) {
    if (want[i].startsWith(':')) {
      if (have[i].isEmpty) return false;
    } else if (want[i] != have[i]) {
      return false;
    }
  }
  return true;
}

/// The permissions [path] asks for, or null for a screen every member has.
Set<WorkspacePermission>? _permissionsFor(String path) {
  for (final entry in routePermissions.entries) {
    if (_matches(entry.key, path)) return entry.value;
  }
  return null;
}

/// Whether [path] asks for a right that not every member has.
bool asksForRight(String path) => _permissionsFor(path) != null;

/// The screens that ask for every one of their permissions; the others ask for one of them.
const Set<String> _allOf = {'/stock/opening'};

/// Whether someone holding [held] may open [path].
bool mayOpen(String path, Set<WorkspacePermission> held) {
  final needed = _permissionsFor(path);
  if (needed == null) return true;
  return _allOf.any((p) => _matches(p, path)) ? held.containsAll(needed) : needed.any(held.contains);
}

/// #3926 — where the cash page goes at the desk, where its doors are menu
/// entries: money in and out when the person may open it, else the
/// purchases, else the money page; never a page that refuses them.
String cashDeskLanding(AccessContext access) {
  final held = access.permissions;
  for (final (path, feature) in const [
    ('/money/status', WorkspaceFeature.workspaceStatus),
    ('/money/purchases', WorkspaceFeature.purchases),
  ]) {
    if (access.featureEnabled(feature) && mayOpen(path, held)) return path;
  }
  return '/money';
}

/// The first everyday screen [held] opens while its function is on in
/// [features]: where a person with no main activity starts (main_activities.dart
/// `startPageFor`). With none, whoever looks after something in the business
/// starts on its overview, where the menu is; everybody else on their own
/// account, which every member has.
String landingFor(Set<WorkspacePermission> held, Set<WorkspaceFeature> features) {
  // With the hub and the alerts on, the messages' address opens the calendar
  // (shell_routes.dart), so it is a landing only for who may open that too.
  final inCalendar = features.containsAll(const {
    WorkspaceFeature.calendarTab,
    WorkspaceFeature.calendarHub,
    WorkspaceFeature.eventsTab,
  });
  for (final (path, feature) in const [
    ('/messages', null),
    ('/reserve', WorkspaceFeature.placeBooking),
    ('/calendar', WorkspaceFeature.calendarTab),
    // Also of who issues the invoices or reads the finances and holds nothing of their own here.
    ('/money', WorkspaceFeature.moneyTab),
    ('/directory', WorkspaceFeature.membersDirectory),
  ]) {
    if (!mayOpen(path, held)) continue;
    if (feature != null && !features.contains(feature)) continue;
    if (path == '/messages' && inCalendar && !mayOpen('/calendar', held)) continue;
    return path;
  }
  final serves = !holdsOnlyEverydayPermissions(held);
  return serves && features.contains(WorkspaceFeature.workspaceOverview) ? Routes.workspaceOverview : '/settings';
}

/// What a route's access is asked about: the person and the workspace as
/// they are now. The router answers it from providers (route_env.dart);
/// a test answers it from a record.
abstract interface class AccessContext {
  /// Whether [feature] is enabled for the active workspace (everything is
  /// ON while the workspace is still loading, so a deep link is never
  /// bounced during startup).
  bool featureEnabled(WorkspaceFeature feature);

  /// Every enabled feature, for the few rules that read the whole set.
  Set<WorkspaceFeature> get enabledFeatures;

  /// The permissions the person holds in the active workspace.
  Set<WorkspacePermission> get permissions;

  /// Owner, or a co-owner whose status is active.
  bool get actsAsOwner;

  /// Owner or administrator with an active membership.
  bool get canAdminister;

  /// The membership's administrator flag.
  bool get isAdmin;

  /// Whether the active workspace is one half of a dev/prod pair.
  bool get hasPairedTwin;

  /// #4866 — the person's own start page, where a page closed to them
  /// lands (main_activities.dart `startPageFor`).
  String get startPage;
}

/// #4866 — why a page is closed to the person: the word they are given
/// where they land.
enum RouteRefusal {
  /// Their role does not open it.
  notOpen,

  /// The business switched its function off.
  switchedOff,

  /// The cash page at the desk, whose doors are entries of the menu there ([cashDeskLanding]).
  cashInMenu,

  /// A page of the made-up person, for somebody who visits one of their businesses.
  notForVisitors,
}

/// Who may open a route, declared beside the route and evaluated by ONE
/// function ([redirectFor]): every listed feature enabled, the person
/// holding [permission] (or being [bypass]), and [when] true; otherwise
/// the route sends the person to [to], or to their own start page.
///
/// This is NAVIGATION policy, not security: it keeps a person from a
/// screen their menu would not offer. The backend (RLS and the RPCs) stays
/// authoritative and asks the same permissions again for everything these
/// screens write.
class RouteAccess {
  const RouteAccess({
    this.features = const [],
    this.permission,
    this.bypass = RoleBypass.none,
    this.when,
    this.or,
    this.to,
  });

  /// The access to a page that several functions share: it opens while one of [anyOf] is on, together with every one
  /// of [and].
  factory RouteAccess.sharedBy(List<WorkspaceFeature> anyOf, {List<WorkspaceFeature> and = const [], String? to}) =>
      RouteAccess(
        features: [anyOf.first, ...and],
        to: to,
        or: anyOf.length == 1 ? null : RouteAccess.sharedBy(anyOf.sublist(1), and: and, to: to),
      );

  /// Every one of these must be enabled.
  final List<WorkspaceFeature> features;

  /// Held by the person. With no permission and no [bypass] anyone passes.
  final WorkspacePermission? permission;

  /// A role that opens the route without holding [permission].
  final RoleBypass bypass;

  /// A further condition no table can state (a twin, a report registry).
  final bool Function(AccessContext)? when;

  /// Another way in, for a page two functions share; it opens the page when this one does not.
  final RouteAccess? or;

  /// Where a refused person goes; null: their own start page (#4866).
  final String? to;

  /// The redirect for [context]: null to open, else where to go.
  String? redirectFor(AccessContext context) =>
      refusalFor(context) == null ? null : to ?? context.startPage;

  /// Why [context] may not open the route, or null when it opens: a
  /// switched-off function first, since no role opens it then.
  RouteRefusal? refusalFor(AccessContext context) {
    final refusal = _ownRefusal(context);
    return refusal != null && or != null && or!.refusalFor(context) == null ? null : refusal;
  }

  /// Which function closes the route to [context]: the first of [features]
  /// that is off, or null when the route opens or is closed for another
  /// reason. With another way in, both are closed and this one is said.
  WorkspaceFeature? switchedOffFor(AccessContext context) =>
      refusalFor(context) == RouteRefusal.switchedOff
      ? features.firstWhere((f) => !context.featureEnabled(f))
      : null;

  /// Why this way in is closed to [context], whatever [or] says.
  RouteRefusal? _ownRefusal(AccessContext context) {
    if (!features.every(context.featureEnabled)) return RouteRefusal.switchedOff;
    return _personMay(context) && (when?.call(context) ?? true)
        ? null
        : RouteRefusal.notOpen;
  }

  bool _personMay(AccessContext c) {
    if (permission == null && bypass == RoleBypass.none) return true;
    return switch (bypass) {
          RoleBypass.owner => c.actsAsOwner,
          RoleBypass.administrator => c.canAdminister,
          RoleBypass.none => false,
        } ||
        (permission != null && c.permissions.contains(permission));
  }
}

/// A role that passes a [RouteAccess] without the permission.
enum RoleBypass { none, owner, administrator }

/// Whether somebody who visits a made-up business may open [path]: its pages and the guide. The made-up person's own pages over all
/// their businesses belong to an account nobody has, the operator's to the operator, and the other public pages lead to other businesses
/// or to another visit. The keys of the payment providers are shown to no visitor, and with them the page that is made of them.
bool isOpenToVisitors(String path) => (!isPersonalLayer(path) || path == '/help') && path != '/payment-config';
