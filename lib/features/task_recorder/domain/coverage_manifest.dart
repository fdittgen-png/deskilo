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

/// What a page of one record shows, by the name the app uses for it: the reader of a guide is asked to open the one
/// they mean.
enum RecordKind {
  bill, booking, conversation, count, customer, engagement, invoice, item, level, member, movement, order, organisation,
  place, plan, project, purchaseOrder, quote, report, request, session, step, supplier, till, vatReturn,
}

class RouteCoverage {
  const RouteCoverage(this.route, this.status, {this.category, this.owner, this.selfOpening = false, this.record, this.list});

  /// A protected screen: one marker, its [category], nothing of its contents.
  const RouteCoverage.excluded(this.route, ProtectedSurface this.category, {this.record, this.list})
    : status = CoverageStatus.excluded,
      owner = null,
      selfOpening = false;

  /// The route pattern as the router registers it (`:name` = a segment).
  final String route;
  final CoverageStatus status;

  /// On an excluded route: which kind of protected screen it is.
  final ProtectedSurface? category;

  /// On a planned route: the rollout that instruments it.
  final String? owner;

  /// #2142 — on a recorded route: its screen notes its own opening.
  final bool selfOpening;

  /// On a page of one record: what kind of record it is.
  final RecordKind? record;

  /// On a page of one record whose address does not lie below its list: the page that lists such records.
  final String? list;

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
  RouteCoverage('/me/calendar', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage.excluded('/me/messages', ProtectedSurface.messenger),
  RouteCoverage('/me/data', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/me/formats', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/me/account', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage.excluded('/me/account/connections', ProtectedSurface.provider),
  RouteCoverage('/discover', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/discover-availability', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/p/:id', CoverageStatus.planned, owner: '#1881 B', record: RecordKind.place, list: '/discover'),
  RouteCoverage.excluded('/connections', ProtectedSurface.provider),
  RouteCoverage.excluded('/account-messages', ProtectedSurface.messenger),
  RouteCoverage(
    '/settings/public-page',
    CoverageStatus.planned,
    owner: '#1884',
  ),
  RouteCoverage.excluded('/auth', ProtectedSurface.authentication),
  // #3235 — the demo's public entry; its journey is walked in
  // test/ux/demo_while_signed_in_test.dart, not yet recorded as a task.
  RouteCoverage('/demo', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/help', CoverageStatus.planned, owner: '#1881 C'),
  RouteCoverage.excluded('/privacy', ProtectedSurface.identity),
  RouteCoverage.excluded('/business-privacy', ProtectedSurface.identity),
  RouteCoverage.excluded('/server', ProtectedSurface.secrets),
  RouteCoverage.excluded('/app-update', ProtectedSurface.operator),
  RouteCoverage.excluded('/server-update', ProtectedSurface.operator),
  RouteCoverage.excluded('/server/new-instance', ProtectedSurface.operator),
  RouteCoverage.excluded('/consent', ProtectedSurface.authentication),
  RouteCoverage('/profiles', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage.excluded('/applications', ProtectedSurface.provider),
  RouteCoverage('/task-recorder', CoverageStatus.recorder),
  RouteCoverage('/task-wizard', CoverageStatus.recorder),
  RouteCoverage('/business-task-wizard', CoverageStatus.recorder),
  RouteCoverage('/task-workbench', CoverageStatus.recorder),
  RouteCoverage('/account-activity', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/organisation/:id/overview', CoverageStatus.planned, owner: '#1881 B', record: RecordKind.organisation),
  RouteCoverage('/businesses', CoverageStatus.planned, owner: '#1881 B'), // #4621
  RouteCoverage.excluded('/linked-accounts', ProtectedSurface.authentication),
  // #2388 — pages opened over another screen, covered as that screen is.
  RouteCoverage('/discover/workspace', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage.excluded('/account-messages/thread', ProtectedSurface.messenger),
  RouteCoverage.excluded('/me/messages/thread', ProtectedSurface.messenger),
  RouteCoverage.excluded('/me/messages/inquiries', ProtectedSurface.messenger),
  RouteCoverage.excluded('/me/messages/starred', ProtectedSurface.messenger),
  RouteCoverage.excluded('/me/messages/new-group', ProtectedSurface.messenger),
  RouteCoverage.excluded('/me/messages/new', ProtectedSurface.messenger),
  RouteCoverage.excluded('/me/messages/:ref', ProtectedSurface.messenger, record: RecordKind.conversation, list: '/me?tab=messages'),
  RouteCoverage('/templates/compare', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/templates/detail', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/task-recorder/guide', CoverageStatus.recorder),
  RouteCoverage('/task-recorder/recording', CoverageStatus.recorder),
  RouteCoverage('/task-workbench/storyboard', CoverageStatus.recorder),
  RouteCoverage.excluded('/money/repartition', ProtectedSurface.payment),
  RouteCoverage.excluded('/money/settlement', ProtectedSurface.payment),
  RouteCoverage(
    '/account-activity/history',
    CoverageStatus.planned,
    owner: '#1881 B',
  ),
  RouteCoverage('/help/support-bundle', CoverageStatus.planned, owner: '#1881 C'),
  RouteCoverage.excluded('/server/new-instance/first-start', ProtectedSurface.operator),
  RouteCoverage('/onboarding', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage.excluded('/scan-join', ProtectedSurface.authentication),
  RouteCoverage.excluded('/mcp/confirm/:id', ProtectedSurface.provider, record: RecordKind.request),
  RouteCoverage.excluded('/oauth/consent', ProtectedSurface.authentication),
  RouteCoverage.excluded('/assistants', ProtectedSurface.provider),
  // #2150 — the Connect an assistant page: excluded as its sibling assistant surfaces are.
  RouteCoverage.excluded('/assistants/connect', ProtectedSurface.provider),
  RouteCoverage.excluded('/database/assistant-approvals', ProtectedSurface.provider),
  RouteCoverage.excluded('/installation/assistants', ProtectedSurface.operator),
  RouteCoverage.excluded('/installation/diagnostics', ProtectedSurface.operator),
  RouteCoverage.excluded('/settings/assistants', ProtectedSurface.provider),
  RouteCoverage.excluded('/settings/assistant-setup', ProtectedSurface.provider),
  RouteCoverage.excluded('/kiosk-gate', ProtectedSurface.authentication),
  RouteCoverage.excluded('/kiosk', ProtectedSurface.authentication),
  RouteCoverage('/pending', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage.excluded('/messages', ProtectedSurface.messenger),
  RouteCoverage('/calendar', CoverageStatus.recorded),
  RouteCoverage('/directory', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage.excluded('/money', ProtectedSurface.payment),
  RouteCoverage('/reserve', CoverageStatus.recorded, selfOpening: true),
  RouteCoverage('/settings', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage.excluded('/developer', ProtectedSurface.secrets),
  RouteCoverage('/formats', CoverageStatus.planned, owner: '#1884'),
  // Only a redirect to the inbox's alerts, whose feed mixes in private
  // notes: classified as its destination is.
  RouteCoverage.excluded('/events', ProtectedSurface.messenger),
  RouteCoverage('/plan', CoverageStatus.recorded),
  RouteCoverage.excluded('/conversation/:conversationId', ProtectedSurface.messenger, record: RecordKind.conversation, list: '/messages'),
  RouteCoverage('/res/:id', CoverageStatus.recorded, record: RecordKind.booking, list: '/calendar'),
  RouteCoverage('/space/:kind/:id', CoverageStatus.planned, owner: '#1881 A', record: RecordKind.place, list: '/discover'),
  RouteCoverage('/library', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/workspace-code', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage.excluded('/nfc-config', ProtectedSurface.secrets),
  // #3675 — a device credential is answered on this page: never recorded.
  RouteCoverage.excluded('/badge-kiosks', ProtectedSurface.secrets),
  RouteCoverage.excluded('/payment-config', ProtectedSurface.payment),
  RouteCoverage.excluded('/billing', ProtectedSurface.payment),
  RouteCoverage.excluded('/invoices', ProtectedSurface.payment),
  // #3607, #3614 — an open invoice's and a customer's address: the same payment surface.
  RouteCoverage.excluded('/invoices/:id', ProtectedSurface.payment, record: RecordKind.invoice),
  RouteCoverage.excluded('/invoices/customer/:id', ProtectedSurface.payment, record: RecordKind.customer),
  RouteCoverage.excluded('/invoices/to-match/:id', ProtectedSurface.payment, record: RecordKind.customer),
  RouteCoverage.excluded('/invoice-register', ProtectedSurface.payment),
  RouteCoverage.excluded('/einvoice-config', ProtectedSurface.payment),
  RouteCoverage('/documents', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage.excluded('/invoicing/wizard', ProtectedSurface.payment),
  RouteCoverage.excluded('/invoicing/standalone/new', ProtectedSurface.payment),
  RouteCoverage('/member/:memberId', CoverageStatus.planned, owner: '#1884', record: RecordKind.member, list: '/members'),
  RouteCoverage('/report-editor', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/roles', CoverageStatus.recorded),
  RouteCoverage.excluded('/settings/personal-info', ProtectedSurface.identity),
  RouteCoverage(
    '/settings/payment-terms',
    CoverageStatus.planned,
    owner: '#1884',
  ),
  RouteCoverage('/settings/sites', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/settings/retention-policies', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/settings/data-stores', CoverageStatus.planned, owner: '#1884'), // #4534
  RouteCoverage.excluded('/money/status', ProtectedSurface.payment),
  // #2577 — the purchase and sales pages: doors to recorded screens.
  RouteCoverage('/money/purchases', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/purchases/doc/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.bill),
  RouteCoverage('/money/purchases/approvals', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/suppliers', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/suppliers/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.supplier),
  RouteCoverage('/money/customers', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/customer-groups', CoverageStatus.planned, owner: '#1884'),
  // #4161 — the stock records and one movement at its address.
  RouteCoverage('/stock', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/movements', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/movements/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.movement),
  RouteCoverage('/stock/reorder', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/value', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/transfers', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/counts', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/groups', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/where/:itemId', CoverageStatus.planned, owner: '#1884', record: RecordKind.item, list: '/stock/items'),
  RouteCoverage('/stock/cycle-counts', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/cycle-counts/:taskId', CoverageStatus.planned, owner: '#1884', record: RecordKind.count),
  RouteCoverage('/stock/expiry', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/units', CoverageStatus.planned, owner: '#1884'),
  // #4442, #4485 -- Settings > Units of measure, and Master data.
  RouteCoverage('/settings/units', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/settings/devices', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/settings/customer-links', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/bank-accounts', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/bank', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/expense-categories', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/supplier-contact-roles', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/service-categories', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/rooms', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/timetable', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/practitioners', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/products', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/book', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/held', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/appointment', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/appointment/client', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/roster', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/my-rooms', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/my-fees', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/absences/mine', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/absences/sessions', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/absences/:absenceId', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/sessions/roster/:sessionId', CoverageStatus.planned, owner: '#1884', record: RecordKind.session), RouteCoverage('/sessions/customers', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/payment-term-profiles', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/settings/master-data', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/items', CoverageStatus.planned, owner: '#1884'),
  // #4480 -- one item at its own address, beside the list on a wide window.
  RouteCoverage('/stock/items/:itemId', CoverageStatus.planned, owner: '#1884', record: RecordKind.item),
  RouteCoverage('/stock/places', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/stock/settings', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/till', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/till/drawer', CoverageStatus.planned, owner: '#1884'),
  // #4448 -- the till layout editor, opened from the drawer.
  RouteCoverage('/till/layout/:tillId', CoverageStatus.planned, owner: '#1884', record: RecordKind.till),
  RouteCoverage('/till/day', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/till/journal', CoverageStatus.planned, owner: '#1884'), // #4371
  RouteCoverage('/till/reasons', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/till/categories', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/till/receipts', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/quotes', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/quotes/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.quote),
  RouteCoverage('/money/quotes/:id/edit', CoverageStatus.planned, owner: '#1884', record: RecordKind.quote),
  RouteCoverage('/money/orders', CoverageStatus.planned, owner: '#1884'), // #4623
  RouteCoverage('/money/orders/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.order),
  RouteCoverage('/money/orders/:id/edit', CoverageStatus.planned, owner: '#1884', record: RecordKind.order),
  RouteCoverage('/money/projects', CoverageStatus.planned, owner: '#1884'), // #5012
  RouteCoverage('/money/projects/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.project),
  RouteCoverage('/projects', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/engagements', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/engagements/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.engagement),
  RouteCoverage('/money/guest-passes', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/fee-statements', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/fee-statements/:supplierId', CoverageStatus.planned, owner: '#1884', record: RecordKind.supplier),
  RouteCoverage('/money/purchase-orders', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/purchase-orders/new', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/purchase-orders/order/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.purchaseOrder),
  RouteCoverage('/money/purchase-orders/:id/edit', CoverageStatus.planned, owner: '#1884', record: RecordKind.purchaseOrder),
  RouteCoverage('/suppliers', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/payments', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/sales', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/cash', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/accounting', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/money/accounting/exports', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/accounting/chart', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/space-rental', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/catalogue', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/accounting-export-profiles', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/money/vat-filing-profiles', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/accounting/connected', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage.excluded('/money/repartition-wizard', ProtectedSurface.payment),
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
    owner: '#1884', record: RecordKind.step,
  ),
  RouteCoverage(
    '/settings/number-sequences',
    CoverageStatus.planned,
    owner: '#1884',
  ),
  RouteCoverage('/members/managed', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/members/privacy', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/members/privacy/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.request),
  RouteCoverage.excluded('/payment-methods', ProtectedSurface.payment),
  RouteCoverage.excluded('/legal-identity', ProtectedSurface.identity),
  RouteCoverage.excluded('/deployment', ProtectedSurface.secrets),
  RouteCoverage.excluded('/vat-declarations', ProtectedSurface.payment),
  RouteCoverage.excluded('/vat-declarations/:id', ProtectedSurface.payment, record: RecordKind.vatReturn),
  RouteCoverage.excluded('/vat', ProtectedSurface.payment),
  RouteCoverage('/services', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/accessories', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/features', CoverageStatus.recorded),
  RouteCoverage('/workspace-settings', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/reports', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/validation', CoverageStatus.recorded),
  RouteCoverage('/availability', CoverageStatus.planned, owner: '#1884'), RouteCoverage('/opening-days', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/bi', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/bi/report/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.report),
  RouteCoverage('/members', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/members/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.member),
  RouteCoverage('/members/plans', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage('/members/plans/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.plan),
  RouteCoverage('/editor', CoverageStatus.planned, owner: '#1884'),
  RouteCoverage(
    '/editor/level/:levelId',
    CoverageStatus.planned,
    owner: '#1884', record: RecordKind.level,
  ),
];
