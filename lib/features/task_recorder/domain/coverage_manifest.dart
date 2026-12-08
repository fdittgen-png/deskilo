// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1881 — the frozen coverage manifest: every route the router registers, and what the task recorder does on it.
//
//   recorded — instrumented: its own seams name the steps; recorder — the recorder's own screens, never recorded; excluded — a protected screen
//   (sign-in, payment, messages, providers, secrets, identity, operator):
//   one marker, its category, nothing of its contents; planned — a form
//   with no seams of its own YET, noted by the generic layer (#2142), its
//   steps owned by [RouteCoverage.owner]. An unnamed path cannot describe.
//
// test/features/task_recorder/coverage_manifest_test.dart keeps this list
// and lib/app/route_classes.dart (itself kept in step with the router) in
// step both ways: a new route without a row fails, a row without a route
// fails, and every registered action must be named by some recorded
// route and called from some seam.
import 'action_registry.dart';

enum CoverageStatus { recorded, recorder, excluded, planned }

class RouteCoverage {
  const RouteCoverage(this.route, this.status, {this.category, this.owner, this.selfOpening = false});

  /// The route pattern as the router registers it (`:name` = a segment).
  final String route;
  final CoverageStatus status;

  /// On an excluded route: which kind of protected screen it is.
  final ProtectedSurface? category;

  /// On a planned route: the rollout that instruments it.
  final String? owner;

  /// #2142 — on a recorded route: its screen notes its own opening.
  final bool selfOpening;

  bool matches(String path) {
    final want = route.split('/');
    final got = path.split('/');
    if (want.length != got.length) return false;
    for (var i = 0; i < want.length; i++) {
      if (want[i].startsWith(':') ? got[i].isEmpty : want[i] != got[i]) return false;
    }
    return true;
  }
}

/// The manifest, in route_classes.dart's order.
const List<RouteCoverage> routeCoverage = [
  RouteCoverage('/me', CoverageStatus.planned, owner: '#1881 B'),
  // #2552 — the personal shell's branches: the person's own pages, covered
  // as `/me` is; its messenger pages excluded as every messenger is.
  RouteCoverage('/me/spaces', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/me/spaces/manage', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/me/discover', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage(
    '/me/messages',
    CoverageStatus.excluded,
    category: ProtectedSurface.messenger,
  ),
  RouteCoverage('/me/data', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/me/formats', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/me/account', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage(
    '/me/account/connections',
    CoverageStatus.excluded,
    category: ProtectedSurface.provider,
  ),
  RouteCoverage('/discover', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/p/:id', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage(
    '/connections',
    CoverageStatus.excluded,
    category: ProtectedSurface.provider,
  ),
  RouteCoverage(
    '/account-messages',
    CoverageStatus.excluded,
    category: ProtectedSurface.messenger,
  ),
  RouteCoverage(
    '/settings/public-page',
    CoverageStatus.planned,
    owner: '#1884',
  ),
  RouteCoverage(
    '/auth',
    CoverageStatus.excluded,
    category: ProtectedSurface.authentication,
  ),
  // #3235 — the demo's public entry; its journey is walked in
  // test/ux/demo_while_signed_in_test.dart, not yet recorded as a task.
  RouteCoverage('/demo', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/help', CoverageStatus.planned, owner: '#1881 C'),
  RouteCoverage(
    '/privacy',
    CoverageStatus.excluded,
    category: ProtectedSurface.identity,
  ),
  RouteCoverage(
    '/business-privacy',
    CoverageStatus.excluded,
    category: ProtectedSurface.identity,
  ),
  RouteCoverage(
    '/server',
    CoverageStatus.excluded,
    category: ProtectedSurface.secrets,
  ),
  RouteCoverage(
    '/app-update',
    CoverageStatus.excluded,
    category: ProtectedSurface.operator,
  ),
  RouteCoverage(
    '/server-update',
    CoverageStatus.excluded,
    category: ProtectedSurface.operator,
  ),
  RouteCoverage(
    '/server/new-instance',
    CoverageStatus.excluded,
    category: ProtectedSurface.operator,
  ),
  RouteCoverage(
    '/consent',
    CoverageStatus.excluded,
    category: ProtectedSurface.authentication,
  ),
  RouteCoverage('/profiles', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage(
    '/applications',
    CoverageStatus.excluded,
    category: ProtectedSurface.provider,
  ),
  RouteCoverage('/task-recorder', CoverageStatus.recorder),
  RouteCoverage('/task-wizard', CoverageStatus.recorder),
  RouteCoverage('/business-task-wizard', CoverageStatus.recorder),
  RouteCoverage('/task-workbench', CoverageStatus.recorder),
  RouteCoverage('/account-activity', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/organisation/:id/overview', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/businesses', CoverageStatus.planned, owner: '#1881 B'), // #4621
  RouteCoverage(
    '/linked-accounts',
    CoverageStatus.excluded,
    category: ProtectedSurface.authentication,
  ),
  // #2388 — pages opened over another screen, covered as that screen is.
  RouteCoverage('/discover/workspace', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage(
    '/account-messages/thread',
    CoverageStatus.excluded,
    category: ProtectedSurface.messenger,
  ),
  RouteCoverage(
    '/me/messages/thread',
    CoverageStatus.excluded,
    category: ProtectedSurface.messenger,
  ),
  RouteCoverage(
    '/me/messages/inquiries',
    CoverageStatus.excluded,
    category: ProtectedSurface.messenger,
  ),
  RouteCoverage(
    '/me/messages/starred',
    CoverageStatus.excluded,
    category: ProtectedSurface.messenger,
  ),
  RouteCoverage(
    '/me/messages/new-group',
    CoverageStatus.excluded,
    category: ProtectedSurface.messenger,
  ),
  RouteCoverage(
    '/me/messages/new',
    CoverageStatus.excluded,
    category: ProtectedSurface.messenger,
  ),
  RouteCoverage(
    '/me/messages/:ref',
    CoverageStatus.excluded,
    category: ProtectedSurface.messenger,
  ),
  RouteCoverage('/templates/compare', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/templates/detail', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/task-recorder/guide', CoverageStatus.recorder),
  RouteCoverage('/task-recorder/recording', CoverageStatus.recorder),
  RouteCoverage('/task-workbench/storyboard', CoverageStatus.recorder),
  RouteCoverage(
    '/money/repartition',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  RouteCoverage(
    '/money/settlement',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  RouteCoverage(
    '/account-activity/history',
    CoverageStatus.planned,
    owner: '#1881 B',
  ),
  RouteCoverage('/help/support-bundle', CoverageStatus.planned, owner: '#1881 C'),
  RouteCoverage(
    '/server/new-instance/first-start',
    CoverageStatus.excluded,
    category: ProtectedSurface.operator,
  ),
  RouteCoverage('/onboarding', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage(
    '/scan-join',
    CoverageStatus.excluded,
    category: ProtectedSurface.authentication,
  ),
  RouteCoverage(
    '/mcp/confirm/:id',
    CoverageStatus.excluded,
    category: ProtectedSurface.provider,
  ),
  RouteCoverage(
    '/oauth/consent',
    CoverageStatus.excluded,
    category: ProtectedSurface.authentication,
  ),
  RouteCoverage(
    '/assistants',
    CoverageStatus.excluded,
    category: ProtectedSurface.provider,
  ),
  // #2150 — the Connect an assistant page: excluded as its sibling assistant surfaces are.
  RouteCoverage(
    '/assistants/connect',
    CoverageStatus.excluded,
    category: ProtectedSurface.provider,
  ),
  RouteCoverage(
    '/database/assistant-approvals',
    CoverageStatus.excluded,
    category: ProtectedSurface.provider,
  ),
  RouteCoverage(
    '/installation/assistants',
    CoverageStatus.excluded,
    category: ProtectedSurface.operator,
  ),
  RouteCoverage(
    '/installation/diagnostics',
    CoverageStatus.excluded,
    category: ProtectedSurface.operator,
  ),
  RouteCoverage(
    '/settings/assistants',
    CoverageStatus.excluded,
    category: ProtectedSurface.provider,
  ),
  RouteCoverage(
    '/settings/assistant-setup',
    CoverageStatus.excluded,
    category: ProtectedSurface.provider,
  ),
  RouteCoverage(
    '/kiosk-gate',
    CoverageStatus.excluded,
    category: ProtectedSurface.authentication,
  ),
  RouteCoverage(
    '/kiosk',
    CoverageStatus.excluded,
    category: ProtectedSurface.authentication,
  ),
  RouteCoverage('/pending', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage(
    '/messages',
    CoverageStatus.excluded,
    category: ProtectedSurface.messenger,
  ),
  RouteCoverage('/calendar', CoverageStatus.recorded),
  RouteCoverage('/directory', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage(
    '/money',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  RouteCoverage('/reserve', CoverageStatus.recorded, selfOpening: true),
  RouteCoverage('/settings', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage(
    '/developer',
    CoverageStatus.excluded,
    category: ProtectedSurface.secrets,
  ),
  RouteCoverage('/formats', CoverageStatus.planned, owner: '#1884'),
  // Only a redirect to the inbox's alerts, whose feed mixes in private
  // notes: classified as its destination is.
  RouteCoverage(
    '/events',
    CoverageStatus.excluded,
    category: ProtectedSurface.messenger,
  ),
  RouteCoverage('/plan', CoverageStatus.recorded),
  RouteCoverage(
    '/conversation/:conversationId',
    CoverageStatus.excluded,
    category: ProtectedSurface.messenger,
  ),
  RouteCoverage('/res/:id', CoverageStatus.recorded),
  RouteCoverage('/space/:kind/:id', CoverageStatus.planned, owner: '#1881 A'),
  RouteCoverage('/library', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/workspace-code', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage(
    '/nfc-config',
    CoverageStatus.excluded,
    category: ProtectedSurface.secrets,
  ),
  // #3675 — a device credential is answered on this page: never recorded.
  RouteCoverage(
    '/badge-kiosks',
    CoverageStatus.excluded,
    category: ProtectedSurface.secrets,
  ),
  RouteCoverage(
    '/payment-config',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  RouteCoverage(
    '/billing',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  RouteCoverage('/invoices', CoverageStatus.excluded, category: ProtectedSurface.payment),
  // #3607, #3614 — an open invoice's and a customer's address: the same payment surface.
  RouteCoverage('/invoices/:id', CoverageStatus.excluded, category: ProtectedSurface.payment),
  RouteCoverage('/invoices/customer/:id', CoverageStatus.excluded, category: ProtectedSurface.payment),
  RouteCoverage(
    '/invoice-register',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  RouteCoverage(
    '/einvoice-config',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  RouteCoverage('/documents', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage(
    '/invoicing/wizard',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  RouteCoverage(
    '/invoicing/standalone/new',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  RouteCoverage('/member/:memberId', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/report-editor', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/roles', CoverageStatus.recorded),
  RouteCoverage(
    '/settings/personal-info',
    CoverageStatus.excluded,
    category: ProtectedSurface.identity,
  ),
  RouteCoverage(
    '/settings/payment-terms',
    CoverageStatus.planned,
    owner: '#1884',
  ),
  RouteCoverage('/settings/sites', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/settings/retention-policies', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/settings/data-stores', CoverageStatus.planned, owner: '#1884'), // #4534
  RouteCoverage(
    '/money/status',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  // #2577 — the purchase and sales pages: doors to recorded screens.
  RouteCoverage('/money/purchases', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/purchases/doc/:id', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/purchases/approvals', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/suppliers', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/suppliers/:id', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/customers', CoverageStatus.planned, owner: '#1884'),
  // #4161 — the stock records and one movement at its address.
  RouteCoverage('/stock', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/movements', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/movements/:id', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/reorder', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/value', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/transfers', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/counts', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/groups', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/where/:itemId', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/cycle-counts', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/cycle-counts/:taskId', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/expiry', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/units', CoverageStatus.planned, owner: '#1884'),
  // #4442, #4485 -- Settings > Units of measure, and Master data.
  RouteCoverage('/settings/units', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/settings/devices', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/settings/customer-links', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/bank-accounts', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/expense-categories', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/supplier-contact-roles', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/service-categories', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/rooms', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/timetable', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/practitioners', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/products', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/book', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/held', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/roster', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/roster/:sessionId', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/payment-term-profiles', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/settings/master-data', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/items', CoverageStatus.planned, owner: '#1884'),
  // #4480 -- one item at its own address, beside the list on a wide window.
  RouteCoverage('/stock/items/:itemId', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/places', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/settings', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/till', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/till/drawer', CoverageStatus.planned, owner: '#1884'),
  // #4448 -- the till layout editor, opened from the drawer.
  RouteCoverage('/till/layout/:tillId', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/till/day', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/till/journal', CoverageStatus.planned, owner: '#1884'), // #4371
  RouteCoverage('/till/reasons', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/till/categories', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/till/receipts', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/quotes', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/quotes/:id', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/quotes/:id/edit', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/orders', CoverageStatus.planned, owner: '#1884'), // #4623
  RouteCoverage('/money/orders/:id', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/orders/:id/edit', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/engagements', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/engagements/:id', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/guest-passes', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/purchase-orders', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/purchase-orders/new', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/purchase-orders/order/:id', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/purchase-orders/:id/edit', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/suppliers', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/payments', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/sales', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/cash', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/accounting', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/accounting/exports', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/accounting/chart', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/space-rental', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/catalogue', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/accounting-export-profiles', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/vat-filing-profiles', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/accounting/connected', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage(
    '/money/repartition-wizard',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  RouteCoverage('/settings/wording', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/settings/colours', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage(
    '/settings/roles-of-this-space',
    CoverageStatus.recorded,
  ),
  RouteCoverage('/settings/what-you-can-do', CoverageStatus.recorded),
  RouteCoverage('/settings/questions', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/attention', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage(
    '/reservations/period',
    CoverageStatus.planned,
    owner: '#1884',
  ),
  RouteCoverage(
    '/workspace-overview',
    CoverageStatus.planned,
    owner: '#1884',
  ),
  RouteCoverage(
    '/setup',
    CoverageStatus.planned,
    owner: '#1884',
  ),
  RouteCoverage(
    '/setup/levels',
    CoverageStatus.planned,
    owner: '#1884',
  ),
  RouteCoverage(
    '/setup/launch',
    CoverageStatus.planned,
    owner: '#1884',
  ),
  RouteCoverage(
    '/setup/step/:id',
    CoverageStatus.planned,
    owner: '#1884',
  ),
  RouteCoverage(
    '/settings/number-sequences',
    CoverageStatus.planned,
    owner: '#1884',
  ),
  RouteCoverage('/members/managed', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/members/privacy', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/members/privacy/:id', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage(
    '/payment-methods',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  RouteCoverage(
    '/legal-identity',
    CoverageStatus.excluded,
    category: ProtectedSurface.identity,
  ),
  RouteCoverage(
    '/deployment',
    CoverageStatus.excluded,
    category: ProtectedSurface.secrets,
  ),
  RouteCoverage(
    '/vat-declarations',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  RouteCoverage('/vat-declarations/:id', CoverageStatus.excluded, category: ProtectedSurface.payment),
  RouteCoverage(
    '/vat',
    CoverageStatus.excluded,
    category: ProtectedSurface.payment,
  ),
  RouteCoverage('/services', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/accessories', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/features', CoverageStatus.recorded),
  RouteCoverage('/workspace-settings', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/reports', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/validation', CoverageStatus.recorded),
  RouteCoverage('/availability', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/opening-days', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/bi', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/bi/report/:id', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/members', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/members/:id', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/members/plans', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/members/plans/:id', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/editor', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage(
    '/editor/level/:levelId',
    CoverageStatus.planned,
    owner: '#1884',
  ),
];
