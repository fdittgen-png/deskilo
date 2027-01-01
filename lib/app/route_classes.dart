// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1650 — every route the router registers, classified once by what it
// needs before it may open. The policy (route_policy.dart, next
// checkpoint) decides from the class; this file is the table, kept in
// step with router.dart by test/lint/route_policy_registry_test.dart in
// both directions: a route without a class is refused by the policy, a
// class without a route is a boundary kept alive for nothing.
import 'package:meta/meta.dart';

import '../core/ui/adaptive/page_measures.dart';
import 'schema_gate.dart';
import 'shell/shell_branch.dart';

/// What a route needs before it may open.
enum RouteClass {
  /// Sign-in, help, privacy, the server chooser and the schema notice:
  /// reachable signed out and before consent. The server screen shows a
  /// non-secret endpoint and its diagnostics; it authorises nothing.
  publicEntry,

  /// The account's own pages: a session and consent, no workspace. They
  /// work with zero workspaces and while the selected workspace is
  /// pending — that is what they are for.
  nativeAccount,

  /// Instance provisioning: its own credentials, asked for in its own
  /// flow. Not behind a workspace flag when there is no workspace.
  operator,

  /// Everything inside a workspace: a membership that is not pending.
  /// The route's own guard then asks its permission and its feature.
  workspace,

  /// Not registered. Refused to the safe home, never rendered.
  unknown,
}

/// #3603 — what a route is SHOWN in, apart from what it needs to open
/// ([RouteClass]): the desk (the business's navigation beside the page from
/// the expanded window class), the kiosk (the one pinned screen: no
/// navigation, search or shortcuts), the account's own pages, or a public
/// page.
enum RouteChrome { desk, kiosk, account, public }

/// One registered route pattern and its class. `:name` matches a segment.
class RouteRule {
  const RouteRule(
    this.pattern,
    this.kind, {
    this._chrome,
    this.place,
    this.openedFrom,
    this.measure = PageMeasure.framed,
    this.namesRole = false,
  });
  final String pattern;
  final RouteClass kind;
  final RouteChrome? _chrome;

  /// #3603 — where this page sits in the business's navigation: the key of
  /// the entry it is reached from today (`drawer-…`; a tab is
  /// `drawer-tab-${ShellBranch.x}`, never a digit), or the id of a group whose
  /// entries select themselves (`reporting`). The desk selects that entry
  /// and names it in the breadcrumb and the window title; every desk route
  /// declares one (test/lint/desk_places_test.dart).
  final String? place;

  /// #4673 — the route this page is opened from when no menu entry opens it and the route of its [place]'s entry is
  /// not its parent: a page of that route links to it. A detail (`/x/:id`) is opened from its list without saying so.
  /// Every page is reachable from the menu (test/lint/route_reachability_test.dart).
  final String? openedFrom;

  /// #3604 — the measure the page is drawn in, applied by the frame
  /// (page_frame.dart): today's frame unless the route declares its own.
  /// The route table is the only place a page's measure is declared.
  final PageMeasure measure;

  /// #4019 — the role decides what this page lets the reader do: the chrome
  /// names it ("as owner"). One flag per route; a page every member sees the
  /// same way does not set it.
  final bool namesRole;

  /// The chrome this route is shown in: declared where it differs from
  /// what its class implies (the kiosk's routes), else derived from it.
  RouteChrome get chrome =>
      _chrome ??
      switch (kind) {
        RouteClass.workspace => RouteChrome.desk,
        RouteClass.nativeAccount || RouteClass.operator => RouteChrome.account,
        RouteClass.publicEntry || RouteClass.unknown => RouteChrome.public,
      };

  bool matches(String path) {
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
}

/// Where the app opens for the time before the business is read, when no page
/// was asked for; the person's start page follows (start_page.dart).
const String kDefaultHome = '/reserve';

/// #1823 — the person's own home, the Me layer: where the app opens when
/// there is no space of THIS person's to return to, and where "Back to
/// Me" leads. It needs a session and nothing else.
const String kMeHome = '/me';

/// Every route the router registers, classified. The lint in
/// test/lint/route_policy_registry_test.dart keeps this list and
/// router.dart in step both ways.
@visibleForTesting
const List<RouteRule> routeRules = [
  RouteRule(kMeHome, RouteClass.nativeAccount, measure: PageMeasure.shell),
  // #2552 — the personal shell's branches and the pages inside them: the
  // account's own, like `/me`. (`/me/messages/new` and `:ref` sit after the
  // messenger's named pages below, which must match first.)
  RouteRule('/me/spaces', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/spaces/manage', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/discover', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/messages', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/calendar', RouteClass.nativeAccount, measure: PageMeasure.shell), // #4735
  RouteRule('/me/data', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/formats', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/account', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/account/connections', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/account/linked', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/account/privacy', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/account/personal', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/discover', RouteClass.publicEntry),
  // #2833 — the availability search over the businesses Discover lists; opened from Discover.
  RouteRule('/discover-availability', RouteClass.publicEntry, openedFrom: '/discover', measure: PageMeasure.form),
  // #2211 — a published public profile, readable signed in or not.
  RouteRule('/p/:id', RouteClass.publicEntry, measure: PageMeasure.reading),
  RouteRule('/connections', RouteClass.nativeAccount),
  RouteRule('/account-messages', RouteClass.nativeAccount),
  RouteRule('/settings/public-page', RouteClass.workspace, namesRole: true, place: 'drawer-setup-guide', measure: PageMeasure.form),
  RouteRule('/auth', RouteClass.publicEntry, measure: PageMeasure.reading),
  // #3235 — the demo entry: public, for a signed-in person too.
  RouteRule('/demo', RouteClass.publicEntry),
  RouteRule('/look', RouteClass.publicEntry),
  RouteRule('/help', RouteClass.publicEntry),
  RouteRule('/privacy', RouteClass.publicEntry, measure: PageMeasure.reading),
  // #4057 — the same two pages opened from a business's sidebar: a business's
  // own route, so the desk (sidebar, breadcrumb, the business's theme) stays
  // around it. `/privacy` and `/task-wizard` stay what they are for Me, the
  // signed-out pages and a consent step.
  RouteRule('/business-privacy', RouteClass.workspace, place: 'drawer-privacy', measure: PageMeasure.work),
  RouteRule('/business-task-wizard', RouteClass.workspace, place: 'drawer-task-wizard', measure: PageMeasure.work),
  RouteRule('/server', RouteClass.publicEntry, measure: PageMeasure.reading),
  RouteRule(kSchemaUpdateRoute, RouteClass.publicEntry, measure: PageMeasure.reading),
  RouteRule(kAppUpdateRoute, RouteClass.publicEntry, measure: PageMeasure.reading),
  RouteRule('/server/new-instance', RouteClass.operator, measure: PageMeasure.reading),
  RouteRule('/consent', RouteClass.nativeAccount, measure: PageMeasure.reading),
  RouteRule('/profiles', RouteClass.nativeAccount),
  RouteRule('/applications', RouteClass.nativeAccount),
  // #1865 — the account's own recordings on this device.
  RouteRule('/task-recorder', RouteClass.nativeAccount, measure: PageMeasure.reading),
  RouteRule('/task-wizard', RouteClass.nativeAccount),
  // #1872 — reads a file the person picks, on this device; no session.
  RouteRule('/task-workbench', RouteClass.publicEntry),
  RouteRule('/account-activity', RouteClass.nativeAccount),
  RouteRule('/linked-accounts', RouteClass.nativeAccount),
  // #4007 — an organisation's houses side by side: across businesses, so
  // the account's own page.
  RouteRule('/organisation/:id/overview', RouteClass.nativeAccount, measure: PageMeasure.work),
  // #4621 — every business the person runs, the page they open on.
  RouteRule('/businesses', RouteClass.nativeAccount, measure: PageMeasure.work),
  // The person's own settings (sign-out, status line) and this
  // device's local diagnostics: no workspace decides them, so they open
  // with zero workspaces and while a membership is pending. The workspace
  // sections inside Settings keep their own permissions and flags.
  RouteRule(
    '/settings',
    RouteClass.nativeAccount, namesRole: true,
    chrome: RouteChrome.desk,
    place: 'drawer-settings',
    // #4795 — its sections as cards, in columns at the desk.
    measure: PageMeasure.work,
  ),
  RouteRule(
    '/developer',
    RouteClass.nativeAccount,
    chrome: RouteChrome.desk,
    place: 'drawer-settings',
  ),
  // #2388 — pages opened over another screen (they were Navigator pushes
  // with no path): each has the class of the screen it is opened from.
  RouteRule('/discover/workspace', RouteClass.publicEntry),
  RouteRule('/account-messages/thread', RouteClass.nativeAccount),
  RouteRule('/me/messages/thread', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/messages/inquiries', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/messages/starred', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/messages/new-group', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/messages/new', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/me/messages/:ref', RouteClass.nativeAccount, measure: PageMeasure.shell),
  RouteRule('/templates/compare', RouteClass.nativeAccount),
  RouteRule('/templates/detail', RouteClass.nativeAccount),
  RouteRule('/task-recorder/guide', RouteClass.nativeAccount),
  RouteRule('/task-recorder/recording', RouteClass.nativeAccount),
  RouteRule('/task-workbench/storyboard', RouteClass.publicEntry),
  RouteRule('/money/repartition', RouteClass.workspace, namesRole: true, place: 'drawer-tab-${ShellBranch.money}', measure: PageMeasure.work),
  RouteRule('/money/settlement', RouteClass.workspace, namesRole: true, place: 'drawer-tab-${ShellBranch.money}', measure: PageMeasure.work),
  RouteRule('/account-activity/history', RouteClass.nativeAccount, measure: PageMeasure.reading), // a history is read, line after line
  RouteRule('/help/support-bundle', RouteClass.publicEntry, measure: PageMeasure.reading),
  RouteRule('/server/new-instance/first-start', RouteClass.operator, measure: PageMeasure.reading),
  RouteRule('/onboarding', RouteClass.nativeAccount, measure: PageMeasure.reading),
  RouteRule('/scan-join', RouteClass.nativeAccount, measure: PageMeasure.reading), RouteRule('/member-before', RouteClass.nativeAccount, measure: PageMeasure.form), RouteRule('/moved/:business', RouteClass.nativeAccount, measure: PageMeasure.reading),
  RouteRule('/mcp/confirm/:id', RouteClass.nativeAccount),
  RouteRule('/oauth/consent', RouteClass.nativeAccount),
  RouteRule('/assistants', RouteClass.nativeAccount),
  RouteRule('/assistants/connect', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.form),
  RouteRule('/database/assistant-approvals', RouteClass.nativeAccount),
  RouteRule('/installation/assistants', RouteClass.nativeAccount),
  RouteRule('/installation/settings', RouteClass.nativeAccount, measure: PageMeasure.work),
  RouteRule('/installation/diagnostics', RouteClass.nativeAccount, measure: PageMeasure.reading), // #4731: lists to read
  // reached from there: whoever runs the installation need not belong to any business
  RouteRule('/settings/system-date/:business', RouteClass.nativeAccount, measure: PageMeasure.form),
  RouteRule('/settings/assistants', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.form),
  RouteRule('/settings/assistant-setup', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.form),
  // #3603 — workspace routes for authorization, the kiosk's own chrome.
  RouteRule('/kiosk-gate', RouteClass.workspace, chrome: RouteChrome.kiosk, measure: PageMeasure.work),
  RouteRule('/kiosk', RouteClass.workspace, chrome: RouteChrome.kiosk, measure: PageMeasure.work),
  // A membership still pending, or a business that has moved, reaches no destination: no desk.
  RouteRule('/pending', RouteClass.workspace, chrome: RouteChrome.account, measure: PageMeasure.reading), RouteRule('/moved', RouteClass.workspace, chrome: RouteChrome.account, measure: PageMeasure.reading),
  RouteRule('/messages', RouteClass.workspace, place: 'drawer-tab-${ShellBranch.messages}', measure: PageMeasure.work),
  RouteRule(
    '/calendar',
    RouteClass.workspace,
    place: 'drawer-tab-${ShellBranch.calendar}',
    // #4836 — its view `?board=sessions` is the week planner's: the entry
    // that opens a view by its query owns it (ShellMenu.crumbsOf).
    // #3626 — the desk calendar: places and days fill the whole work area.
    measure: PageMeasure.work,
  ),
  RouteRule('/directory', RouteClass.workspace, place: 'drawer-tab-${ShellBranch.directory}', measure: PageMeasure.work),
  RouteRule('/money', RouteClass.workspace, namesRole: true, place: 'drawer-tab-${ShellBranch.money}', measure: PageMeasure.work),
  RouteRule('/reserve', RouteClass.workspace, place: 'drawer-reserve', measure: PageMeasure.work),
  RouteRule('/formats', RouteClass.workspace, place: 'drawer-settings', measure: PageMeasure.form),
  RouteRule('/events', RouteClass.workspace, place: 'drawer-events', measure: PageMeasure.work),
  RouteRule('/plan', RouteClass.workspace, place: 'drawer-reserve', measure: PageMeasure.work),
  RouteRule('/conversation/:conversationId', RouteClass.workspace, place: 'drawer-tab-${ShellBranch.messages}', measure: PageMeasure.reading),
  RouteRule('/res/:id', RouteClass.workspace, place: 'drawer-tab-${ShellBranch.calendar}', measure: PageMeasure.reading),
  RouteRule('/space/:kind/:id', RouteClass.workspace, place: 'drawer-reserve', measure: PageMeasure.reading),
  RouteRule('/place/:kind/:id', RouteClass.workspace, place: 'drawer-reserve', measure: PageMeasure.reading), // the page of a place
  RouteRule('/library', RouteClass.workspace, place: 'drawer-setup-guide', measure: PageMeasure.work),
  RouteRule('/whatsapp-group/:workspaceId/:groupId', RouteClass.workspace, place: 'drawer-tab-${ShellBranch.directory}', measure: PageMeasure.reading), // behind a printed QR code
  RouteRule('/workspace-code', RouteClass.workspace, place: 'drawer-settings', measure: PageMeasure.reading),
  RouteRule('/nfc-config', RouteClass.workspace, place: 'drawer-nfc-config', measure: PageMeasure.work),
  RouteRule('/badge-kiosks', RouteClass.workspace, place: 'drawer-nfc-config', measure: PageMeasure.work), // #4795 a records page
  RouteRule('/payment-config', RouteClass.workspace, namesRole: true, place: 'drawer-payment-config', measure: PageMeasure.form),
  RouteRule('/money/space-rental', RouteClass.workspace, namesRole: true, place: 'drawer-space-rental', measure: PageMeasure.work), // #4690
  RouteRule('/billing', RouteClass.workspace, namesRole: true, place: 'drawer-billing', measure: PageMeasure.work), // #3614: a settings form; #4644 sections beside their cards
  RouteRule(
    '/invoices',
    RouteClass.workspace, namesRole: true,
    place: 'drawer-invoices',
    measure: PageMeasure.work,
  ),
  // #3607 — an open invoice beside the list (or its page).
  // #3614 — an open customer beside the list (or their page).
  RouteRule('/invoices/customer/:id', RouteClass.workspace, namesRole: true, place: 'drawer-invoices', measure: PageMeasure.work),
  // The payments of a customer that wait for an invoice.
  RouteRule(
    '/invoices/to-match/:id',
    RouteClass.workspace, namesRole: true,
    place: 'drawer-invoices',
    measure: PageMeasure.work,
  ),
  RouteRule('/invoices/goods-proofs', RouteClass.workspace, namesRole: true, place: 'drawer-invoices', measure: PageMeasure.work), // lacking papers
  RouteRule(
    '/invoices/:id',
    RouteClass.workspace, namesRole: true,
    place: 'drawer-invoices',
    measure: PageMeasure.work,
  ),
  RouteRule(
    '/invoice-register',
    RouteClass.workspace, namesRole: true,
    place: 'drawer-invoice-register', // #4836: its own entry, Sales & collections › Reports
    // #3606 — a records table: the whole work area.
    measure: PageMeasure.work,
  ),
  RouteRule('/einvoice-config', RouteClass.workspace, namesRole: true, place: 'drawer-legal-identity', measure: PageMeasure.form),
  RouteRule('/documents', RouteClass.workspace, place: 'drawer-documents', measure: PageMeasure.work),
  RouteRule('/invoicing/wizard', RouteClass.workspace, namesRole: true, place: 'drawer-invoices', measure: PageMeasure.work),
  RouteRule('/invoicing/standalone/new', RouteClass.workspace, namesRole: true, place: 'drawer-invoices', measure: PageMeasure.work), // #4165
  RouteRule('/member/:memberId', RouteClass.workspace, namesRole: true, place: 'drawer-members', measure: PageMeasure.reading),
  RouteRule('/report-editor', RouteClass.workspace, namesRole: true, place: 'drawer-reports-templates', measure: PageMeasure.work),
  RouteRule('/roles', RouteClass.workspace, namesRole: true, place: 'drawer-roles', measure: PageMeasure.work),
  RouteRule('/settings/personal-info', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.form),
  RouteRule('/settings/payment-terms', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.form),
  RouteRule('/settings/sites', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // #3948; #4795 a records page
  RouteRule('/settings/retention-policies', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // #4534; #4795 a records page
  RouteRule('/settings/data-stores', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // #4534; #4795 a records page
  RouteRule('/money/status', RouteClass.workspace, namesRole: true, place: 'drawer-cash-in-out', measure: PageMeasure.work), // #5829 the entry that opens it
  RouteRule('/money/purchases', RouteClass.workspace, namesRole: true, place: 'drawer-purchases', measure: PageMeasure.work), // #3615
  RouteRule('/money/purchases/doc/:id', RouteClass.workspace, namesRole: true, place: 'drawer-purchases', measure: PageMeasure.work), // #3615
  RouteRule('/money/guest-passes', RouteClass.workspace, namesRole: true, place: 'drawer-guest-passes', measure: PageMeasure.work), // #3614
  RouteRule('/money/purchases/approvals', RouteClass.workspace, namesRole: true, place: 'drawer-purchase-approvals', measure: PageMeasure.work), // #3615
  RouteRule('/money/payments', RouteClass.workspace, namesRole: true, place: 'drawer-tab-${ShellBranch.money}', measure: PageMeasure.work), // #3614
  RouteRule('/money/online-payments', RouteClass.workspace, namesRole: true, place: 'drawer-tab-${ShellBranch.money}', measure: PageMeasure.work),
  RouteRule('/money/online-payments/:id', RouteClass.workspace, namesRole: true, place: 'drawer-tab-${ShellBranch.money}', measure: PageMeasure.work),
  RouteRule('/money/suppliers', RouteClass.workspace, namesRole: true, place: 'drawer-suppliers', measure: PageMeasure.work), // #3615
  RouteRule('/money/suppliers/:id', RouteClass.workspace, namesRole: true, place: 'drawer-suppliers', measure: PageMeasure.work), // #3615
  RouteRule('/money/recurring-costs', RouteClass.workspace, namesRole: true, place: 'drawer-recurring-costs', measure: PageMeasure.work), // what the business pays regularly
  RouteRule('/money/recurring-costs/:id', RouteClass.workspace, namesRole: true, place: 'drawer-recurring-costs', measure: PageMeasure.work), // beside its list
  RouteRule('/money/fee-statements', RouteClass.workspace, namesRole: true, place: 'drawer-fee-statements', measure: PageMeasure.work), // the teachers' fees of a month
  RouteRule('/money/fee-statements/:supplierId', RouteClass.workspace, namesRole: true, place: 'drawer-fee-statements', measure: PageMeasure.work), // one supplier's
  RouteRule('/stock', RouteClass.workspace, namesRole: true, place: 'drawer-stock', measure: PageMeasure.work), // #4161
  RouteRule('/stock/movements/:id', RouteClass.workspace, namesRole: true, place: 'drawer-stock', measure: PageMeasure.work), // #4161
  RouteRule('/stock/counts', RouteClass.workspace, namesRole: true, place: 'drawer-stock-counts', measure: PageMeasure.work), // #4172
  RouteRule('/stock/reorder', RouteClass.workspace, namesRole: true, place: 'drawer-stock-reorder', measure: PageMeasure.work), // #4294
  RouteRule('/stock/value', RouteClass.workspace, namesRole: true, place: 'drawer-stock-value', measure: PageMeasure.work), // #4173
  RouteRule('/stock/opening', RouteClass.workspace, namesRole: true, place: 'drawer-stock', measure: PageMeasure.work),
  RouteRule('/stock/expiry', RouteClass.workspace, namesRole: true, place: 'drawer-stock-expiry', measure: PageMeasure.work), // #4431
  RouteRule('/stock/units', RouteClass.workspace, namesRole: true, place: 'drawer-stock-units', measure: PageMeasure.work), // #4435
  RouteRule('/stock/groups', RouteClass.workspace, namesRole: true, place: 'drawer-stock-groups', measure: PageMeasure.work), // #4361
  RouteRule('/stock/cycle-counts', RouteClass.workspace, namesRole: true, place: 'drawer-stock-cycle-counts', measure: PageMeasure.work), // #4295
  RouteRule('/stock/cycle-counts/:taskId', RouteClass.workspace, namesRole: true, place: 'drawer-stock-cycle-counts', measure: PageMeasure.work), // #4295
  RouteRule('/stock/transfers', RouteClass.workspace, namesRole: true, place: 'drawer-stock-transfers', measure: PageMeasure.work), // #4170
  RouteRule('/stock/where/:itemId', RouteClass.workspace, namesRole: true, place: 'drawer-stock', measure: PageMeasure.reading), // #4434, #4795: an answer, read
  RouteRule('/stock/movements', RouteClass.workspace, namesRole: true, place: 'drawer-stock', measure: PageMeasure.work), // #4299: a tab of Stock
  RouteRule('/stock/items', RouteClass.workspace, namesRole: true, place: 'drawer-stock-items', measure: PageMeasure.work), // #4299
  RouteRule('/stock/items/:itemId', RouteClass.workspace, namesRole: true, place: 'drawer-stock-items', measure: PageMeasure.work), // #4480
  RouteRule('/stock/places', RouteClass.workspace, namesRole: true, place: 'drawer-stock-places', measure: PageMeasure.work), // #4299
  RouteRule('/stock/settings', RouteClass.workspace, namesRole: true, place: 'drawer-stock-settings', measure: PageMeasure.work), // #4299
  RouteRule('/till', RouteClass.workspace, namesRole: true, place: 'drawer-till', measure: PageMeasure.work), // #4366
  RouteRule('/till/drawer', RouteClass.workspace, namesRole: true, place: 'drawer-till-drawer', measure: PageMeasure.work), // #4367
  RouteRule('/till/day', RouteClass.workspace, namesRole: true, place: 'drawer-till-drawer', measure: PageMeasure.work), // #4367
  RouteRule('/till/journal', RouteClass.workspace, namesRole: true, place: 'drawer-till-drawer', measure: PageMeasure.work), // #4371
  RouteRule('/till/reasons', RouteClass.workspace, namesRole: true, place: 'drawer-till-drawer', measure: PageMeasure.work), // #4514
  RouteRule('/till/categories', RouteClass.workspace, namesRole: true, place: 'drawer-till-drawer', measure: PageMeasure.work), // #4530
  RouteRule('/till/bills', RouteClass.workspace, namesRole: true, place: 'drawer-purchases', measure: PageMeasure.work),
  RouteRule('/till/layout/:tillId', RouteClass.workspace, namesRole: true, place: 'drawer-till-drawer', measure: PageMeasure.work), // #4448
  RouteRule('/till/receipts', RouteClass.workspace, namesRole: true, place: 'drawer-till', measure: PageMeasure.work), // #4185
  RouteRule('/money/quotes', RouteClass.workspace, namesRole: true, place: 'drawer-quotes', measure: PageMeasure.work), // #4166, #4492: a records table
  RouteRule('/money/quotes/:id', RouteClass.workspace, namesRole: true, place: 'drawer-quotes', measure: PageMeasure.work), // #4166, #4795: beside its table
  RouteRule('/money/quotes/:id/edit', RouteClass.workspace, namesRole: true, place: 'drawer-quotes', measure: PageMeasure.work), // #4166, #4795: a long task
  RouteRule('/money/orders', RouteClass.workspace, namesRole: true, place: 'drawer-orders', measure: PageMeasure.work), // #4623: a records table
  RouteRule('/money/orders/:id', RouteClass.workspace, namesRole: true, place: 'drawer-orders', measure: PageMeasure.work), // #4623, #4795: beside its table
  RouteRule('/money/orders/:id/edit', RouteClass.workspace, namesRole: true, place: 'drawer-orders', measure: PageMeasure.work), // #4623, #4795: a long task
  RouteRule('/money/projects', RouteClass.workspace, namesRole: true, place: 'drawer-projects', measure: PageMeasure.work), // #5012: a records table in Sales
  RouteRule('/money/projects/:id', RouteClass.workspace, namesRole: true, place: 'drawer-projects', measure: PageMeasure.work), // #5012: beside its table
  RouteRule('/money/projects/:id/schedule', RouteClass.workspace, namesRole: true, place: 'drawer-projects', measure: PageMeasure.work), // a chart over all the room there is
  RouteRule('/time', RouteClass.workspace, place: 'drawer-time', measure: PageMeasure.work), // a member's own time on projects
  RouteRule('/projects', RouteClass.workspace, place: 'drawer-projects', measure: PageMeasure.work), // #5012: the address the guide named before, to the list
  RouteRule('/money/engagements', RouteClass.workspace, namesRole: true, place: 'drawer-engagements', measure: PageMeasure.work), // #4178, #4625: a records table
  RouteRule('/money/engagements/:id', RouteClass.workspace, namesRole: true, place: 'drawer-engagements', measure: PageMeasure.work), // #4178, #4625: beside its table
  RouteRule('/money/customers', RouteClass.workspace, namesRole: true, place: 'drawer-billing-customers', measure: PageMeasure.work), // #4164, #4625: a records table
  RouteRule('/money/purchase-orders', RouteClass.workspace, namesRole: true, place: 'drawer-purchase-orders', measure: PageMeasure.work),
  // #3608 — the order's form, a long task: a page with its own columns.
  RouteRule('/money/purchase-orders/new', RouteClass.workspace, namesRole: true, place: 'drawer-purchase-orders', measure: PageMeasure.work),
  RouteRule('/money/purchase-orders/order/:id', RouteClass.workspace, namesRole: true, place: 'drawer-purchase-orders', measure: PageMeasure.work), // #3842
  RouteRule('/money/purchase-orders/:id/edit', RouteClass.workspace, namesRole: true, place: 'drawer-purchase-orders', measure: PageMeasure.work),
  RouteRule('/suppliers', RouteClass.workspace, namesRole: true, place: 'drawer-suppliers', measure: PageMeasure.work),
  RouteRule('/money/sales', RouteClass.workspace, namesRole: true, place: 'drawer-invoices', measure: PageMeasure.work),
  RouteRule('/money/cash', RouteClass.workspace, namesRole: true, place: 'drawer-cash', measure: PageMeasure.work),
  RouteRule('/money/bank-accounts', RouteClass.workspace, namesRole: true, place: 'drawer-cash', measure: PageMeasure.work), // #4496; #4795 a records page
  RouteRule('/money/bank', RouteClass.workspace, namesRole: true, place: 'drawer-bank-statements', measure: PageMeasure.work), // #5136 load a file, map its movements
  RouteRule('/money/expense-categories', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // #4512; #4795 a records page
  RouteRule('/money/customer-groups', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // a master-data list
  RouteRule('/money/delivery-charges', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // a master-data list
  RouteRule('/money/service-categories', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // #4529; #4795 a records page
  RouteRule('/money/accounting-export-profiles', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // #4532; #4795 a records page
  RouteRule('/money/vat-filing-profiles', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // #4533; #4795 a records page
  RouteRule('/sessions/rooms', RouteClass.workspace, namesRole: true, place: 'drawer-session-rooms', measure: PageMeasure.work), // #3630
  RouteRule('/sessions/practitioners', RouteClass.workspace, namesRole: true, place: 'drawer-session-practitioners', measure: PageMeasure.work), // #3630
  RouteRule('/sessions/timetable', RouteClass.workspace, namesRole: true, place: 'drawer-session-timetable', measure: PageMeasure.work), // #3631; #4709 the week board at the desk
  RouteRule('/sessions/products', RouteClass.workspace, namesRole: true, place: 'drawer-session-products', measure: PageMeasure.work), // #3633
  RouteRule('/sessions/book', RouteClass.workspace, place: 'drawer-nav-classes', measure: PageMeasure.work), // #3632; #4689 the classes as a table at the desk
  RouteRule('/sessions/roster', RouteClass.workspace, namesRole: true, place: 'drawer-session-roster', measure: PageMeasure.work), // #3635; #4691 the day's list beside a session's people at the desk
  RouteRule('/sessions/roster/:sessionId', RouteClass.workspace, namesRole: true, place: 'drawer-session-roster', measure: PageMeasure.work), // #3635; at the desk beside its day's list
  RouteRule('/sessions/my-rooms', RouteClass.workspace, place: 'drawer-session-my-rooms', measure: PageMeasure.form), // a practitioner's own rooms
  RouteRule('/sessions/my-fees', RouteClass.workspace, place: 'drawer-nav-classes', measure: PageMeasure.reading), // a teacher's own fees, opened from their calendar
  RouteRule('/absences/mine', RouteClass.workspace, place: 'drawer-nav-classes', measure: PageMeasure.form), // a person's own time away, opened from their calendar
  RouteRule('/absences/sessions', RouteClass.workspace, namesRole: true, place: 'drawer-session-roster', measure: PageMeasure.form), // the sessions without a teacher, opened from What needs you
  RouteRule('/absences/:absenceId', RouteClass.workspace, place: 'drawer-nav-classes', measure: PageMeasure.form), // one absence
  RouteRule('/sessions/customers', RouteClass.workspace, namesRole: true, place: 'drawer-session-customers', measure: PageMeasure.work), // the studio's customers table
  RouteRule('/sessions/held', RouteClass.workspace, place: 'drawer-nav-classes', measure: PageMeasure.work), // #3633; #4836 opened from Classes; #4794 its cards side by side
  RouteRule('/sessions/appointment', RouteClass.workspace, place: 'drawer-nav-classes', measure: PageMeasure.form), // #3637 opened from Classes
  RouteRule('/sessions/appointment/client', RouteClass.workspace, namesRole: true, place: 'drawer-session-roster', measure: PageMeasure.work), // #4356 opened from Roster; at the desk a board with a panel beside it
  RouteRule('/money/payment-term-profiles', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // #4522; #4795 a records page
  RouteRule('/money/catalogue', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.form), // #4718
  RouteRule('/money/supplier-contact-roles', RouteClass.workspace, namesRole: true, place: 'drawer-suppliers', measure: PageMeasure.work), // #4518; #4795 a records page
  RouteRule('/money/accounting', RouteClass.workspace, namesRole: true, place: 'drawer-accounting', measure: PageMeasure.work), // #3616: a dashboard
  RouteRule('/money/accounting/exports', RouteClass.workspace, namesRole: true, place: 'drawer-accounting', measure: PageMeasure.work), // #3616
  RouteRule('/money/accounting/chart', RouteClass.workspace, namesRole: true, place: 'drawer-book-chart', measure: PageMeasure.work), // #4645
  RouteRule('/accounting/connected', RouteClass.workspace, namesRole: true, place: 'drawer-accounting', measure: PageMeasure.reading), // #3906: a target's sign-in, completed
  RouteRule('/money/repartition-wizard', RouteClass.workspace, namesRole: true, place: 'drawer-tab-${ShellBranch.money}', measure: PageMeasure.work), // #4795: a long task
  RouteRule('/settings/wording', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.form),
  RouteRule('/settings/colours', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.form), RouteRule('/settings/system-date', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.form), RouteRule('/settings/business-move', RouteClass.workspace, namesRole: true, place: 'drawer-setup-guide', measure: PageMeasure.form), RouteRule('/settings/old-records', RouteClass.workspace, namesRole: true, place: 'drawer-setup-guide', measure: PageMeasure.form),
  RouteRule('/settings/roles-of-this-space', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // #4795 a records page
  RouteRule('/settings/what-you-can-do', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.reading),
  RouteRule('/settings/questions', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // #4795 a records page
  RouteRule('/settings/values', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work),
  RouteRule('/settings/units', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // #4442; #4795 a records page
  RouteRule('/settings/devices', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.form), // #4466
  RouteRule('/settings/customer-links', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work), // #4168; #4795 a records page
  RouteRule('/settings/master-data', RouteClass.workspace, namesRole: true, place: 'drawer-master-data', measure: PageMeasure.work), // #4485
  RouteRule('/settings/master-data/files', RouteClass.workspace, namesRole: true, place: 'drawer-master-data', measure: PageMeasure.work),
  RouteRule('/settings/master-data/files/:id', RouteClass.workspace, namesRole: true, place: 'drawer-master-data', measure: PageMeasure.reading),
  RouteRule('/attention', RouteClass.workspace, place: 'drawer-attention', measure: PageMeasure.reading),
  RouteRule('/reservations/period', RouteClass.workspace, place: 'drawer-bi', measure: PageMeasure.work),
  RouteRule(
    '/workspace-overview',
    RouteClass.workspace,
    place: 'drawer-nav-overview',
    measure: PageMeasure.work,
  ),
  RouteRule('/setup', RouteClass.workspace, place: 'drawer-setup-guide', measure: PageMeasure.work),
  RouteRule('/setup/levels', RouteClass.workspace, place: 'drawer-setup-guide', measure: PageMeasure.work),
  RouteRule('/setup/launch', RouteClass.workspace, place: 'drawer-setup-guide', measure: PageMeasure.work),
  RouteRule('/setup/step/:id', RouteClass.workspace, place: 'drawer-setup-guide', measure: PageMeasure.work),
  RouteRule('/settings/number-sequences', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.form),
  RouteRule('/members/managed', RouteClass.workspace, namesRole: true, place: 'drawer-members', measure: PageMeasure.work),
  RouteRule('/members/privacy', RouteClass.workspace, namesRole: true, place: 'drawer-members', measure: PageMeasure.work),
  RouteRule('/members/privacy/:id', RouteClass.workspace, namesRole: true, place: 'drawer-members', measure: PageMeasure.work), // #3628
  RouteRule('/payment-methods', RouteClass.workspace, namesRole: true, place: 'drawer-payment-methods', measure: PageMeasure.work), // #4644 sections beside their cards
  RouteRule('/legal-identity', RouteClass.workspace, namesRole: true, place: 'drawer-legal-identity', measure: PageMeasure.work), // #4644 sections beside their cards
  RouteRule('/deployment', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work),
  RouteRule('/vat-declarations', RouteClass.workspace, namesRole: true, place: 'drawer-vat-declarations', measure: PageMeasure.work),
  RouteRule('/vat-declarations/:id', RouteClass.workspace, namesRole: true, place: 'drawer-vat-declarations', measure: PageMeasure.work), // #3616: a long task
  RouteRule('/vat', RouteClass.workspace, namesRole: true, place: 'drawer-vat', measure: PageMeasure.work), // #3948: a settings form
  RouteRule('/services', RouteClass.workspace, place: 'drawer-services', measure: PageMeasure.work), // #3614
  RouteRule('/accessories', RouteClass.workspace, place: 'drawer-accessories', measure: PageMeasure.work),
  RouteRule('/features', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work),
  RouteRule('/workspace-settings', RouteClass.workspace, namesRole: true, place: 'drawer-setup-guide', measure: PageMeasure.work),
  RouteRule('/reports', RouteClass.workspace, place: 'reporting', measure: PageMeasure.work),
  RouteRule('/validation', RouteClass.workspace, namesRole: true, place: 'drawer-settings', measure: PageMeasure.work),
  RouteRule('/availability', RouteClass.workspace, place: 'drawer-availability', measure: PageMeasure.work), // #3892: a settings form
  RouteRule('/opening-days', RouteClass.workspace, place: 'drawer-availability', measure: PageMeasure.form), // #3631
  RouteRule(
    '/bi',
    RouteClass.workspace,
    place: 'drawer-bi',
    measure: PageMeasure.work,
  ), // #1923
  RouteRule('/site-figures', RouteClass.workspace, place: 'drawer-site-figures', measure: PageMeasure.work), // a column for each figure
  RouteRule('/bi/classes', RouteClass.workspace, place: 'drawer-bi', measure: PageMeasure.work),
  RouteRule('/bi/passes', RouteClass.workspace, namesRole: true, place: 'drawer-bi', measure: PageMeasure.work),
  RouteRule('/bi/report/:id', RouteClass.workspace, place: 'drawer-bi', measure: PageMeasure.work), // #2580
  RouteRule('/members/client-records/disposal', RouteClass.workspace, namesRole: true, place: 'drawer-members', measure: PageMeasure.reading),
  RouteRule('/members', RouteClass.workspace, namesRole: true, place: 'drawer-members', measure: PageMeasure.work), // #3618
  RouteRule('/members/plans', RouteClass.workspace, namesRole: true, place: 'drawer-members', measure: PageMeasure.work), // #3618; #3943: before '/members/:id', which would take 'plans'
  RouteRule('/members/employees', RouteClass.workspace, namesRole: true, place: 'drawer-employees', measure: PageMeasure.work),
  RouteRule('/members/employees/:id', RouteClass.workspace, namesRole: true, place: 'drawer-employees', measure: PageMeasure.work),
  RouteRule('/members/plans/:id', RouteClass.workspace, namesRole: true, place: 'drawer-members', measure: PageMeasure.work), // #3618
  RouteRule('/members/:id', RouteClass.workspace, namesRole: true, place: 'drawer-members', measure: PageMeasure.work), // #3618
  RouteRule('/editor', RouteClass.workspace, place: 'drawer-setup-guide', measure: PageMeasure.work),
  RouteRule('/editor/level/:levelId', RouteClass.workspace, place: 'drawer-setup-guide', measure: PageMeasure.work),
];

/// Account routes whose content is the workspace's own sections: they open
/// outside any workspace (policy: nativeAccount) but render inside the
/// workspace chrome, strip included, whenever a workspace is selected.
const Set<String> workspaceChromeAccountRoutes = {'/settings', '/developer'};

/// The rule [path] (no query) matches, or null when none does.
RouteRule? matchRoute(String path) {
  for (final rule in routeRules) {
    if (rule.matches(path)) return rule;
  }
  return null;
}

/// The chrome [path] (no query) is shown in. An unknown path is the desk's (#4695): only a signed-in person stays on
/// one, and the not-found page then keeps the business's menu beside it.
RouteChrome chromeOf(String path) =>
    matchRoute(path)?.chrome ?? RouteChrome.desk;

/// #3603 — the place [path] (no query) declares, or null.
String? placeOf(String path) => matchRoute(path)?.place;

/// #3604 — the measure [path] (no query) is drawn in.
PageMeasure measureOf(String path) =>
    matchRoute(path)?.measure ?? PageMeasure.framed;

/// The class of [path] (no query), or [RouteClass.unknown].
RouteClass classifyRoute(String path) =>
    matchRoute(path)?.kind ?? RouteClass.unknown;

/// Whether [path] is the person's own layer rather than a space's: every
/// registered route that needs no membership, except the account routes
/// that render a space's own sections. It decides the chrome (Me's colours
/// or the space's) and the format (the person's or the business's).
bool isPersonalLayer(String path) => switch (classifyRoute(path)) {
      RouteClass.nativeAccount => !workspaceChromeAccountRoutes.contains(path),
      RouteClass.publicEntry || RouteClass.operator => true,
      RouteClass.workspace || RouteClass.unknown => false,
    };

/// Whether somebody who visits a made-up business may open [path]: its pages and the guide. The made-up person's own pages over all
/// their businesses belong to an account nobody has, the operator's to the operator, and the other public pages lead to other businesses
/// or to another visit. The keys of the payment providers are shown to no visitor, and with them the page that is made of them.
bool isOpenToVisitors(String path) => (!isPersonalLayer(path) || path == '/help') && path != '/payment-config';
