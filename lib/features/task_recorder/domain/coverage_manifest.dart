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
  absence, bill, booking, conversation, count, customer, engagement, file, invoice, item, level, member, movement, order, organisation,
  payment, place, plan, project, purchaseOrder, quote, recurringCost, report, request, session, step, supplier, till, vatReturn, whatsappGroup,
}

class RouteCoverage {
  const RouteCoverage(this.route, this.status, {this.category, this.owner, this.selfOpening = false, this.record, this.list, this.title});

  /// A protected screen: one marker, its [category], nothing of its contents.
  const RouteCoverage.excluded(this.route, ProtectedSurface this.category, {this.record, this.list, this.title})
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

  /// The message key of the page's own title. Null on a page of one record, which is called by its kind, and on a page
  /// whose title is no single message: a guide calls that one "another page".
  final String? title;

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
  RouteCoverage('/me', CoverageStatus.planned, owner: '#1881 B', title: 'meTabHome'), // called as its first tab
  // #2552 — the personal shell's branches: the person's own pages, covered
  // as `/me` is; its messenger pages excluded as every messenger is.
  RouteCoverage('/me/spaces', CoverageStatus.planned, owner: '#1881 B', title: 'meMySpaces'),
  RouteCoverage('/me/spaces/manage', CoverageStatus.planned, owner: '#1881 B', title: 'mySpacesManage'),
  RouteCoverage('/me/discover', CoverageStatus.planned, owner: '#1881 B', title: 'meTabDiscover'),
  RouteCoverage('/me/calendar', CoverageStatus.planned, owner: '#1881 B', title: 'tabCalendar'),
  RouteCoverage.excluded('/me/messages', ProtectedSurface.messenger, title: 'messagesTitle'),
  RouteCoverage('/me/data', CoverageStatus.planned, owner: '#1881 B', title: 'meTabData'),
  RouteCoverage('/me/formats', CoverageStatus.planned, owner: '#1881 B', title: 'regionalFormatsTitle'),
  RouteCoverage('/me/account', CoverageStatus.planned, owner: '#1881 B', title: 'meUtilityAccount'),
  RouteCoverage.excluded('/me/account/connections', ProtectedSurface.provider, title: 'portalConnections'),
  RouteCoverage.excluded('/me/account/linked', ProtectedSurface.authentication, title: 'linkedAccountsTitle'),
  RouteCoverage.excluded('/me/account/privacy', ProtectedSurface.identity, title: 'privacyTitle'),
  RouteCoverage.excluded('/me/account/personal', ProtectedSurface.identity, title: 'personalInfoTitle'),
  RouteCoverage('/discover', CoverageStatus.planned, owner: '#1881 B', title: 'meTabDiscover'),
  RouteCoverage('/discover-availability', CoverageStatus.planned, owner: '#1881 B', title: 'meFindPlaceTitle'),
  RouteCoverage('/p/:id', CoverageStatus.planned, owner: '#1881 B', record: RecordKind.place, list: '/discover'),
  RouteCoverage.excluded('/connections', ProtectedSurface.provider, title: 'portalConnections'),
  RouteCoverage.excluded('/account-messages', ProtectedSurface.messenger, title: 'messagesTitle'),
  RouteCoverage(
    '/settings/public-page',
    CoverageStatus.planned,
    owner: '#1884', title: 'portalPublication',
  ),
  RouteCoverage.excluded('/auth', ProtectedSurface.authentication),
  // #3235 — the demo's public entry; its journey is walked in
  // test/ux/demo_while_signed_in_test.dart, not yet recorded as a task.
  RouteCoverage('/demo', CoverageStatus.planned, owner: '#1881 B', title: 'demoEntryTitle'),
  RouteCoverage('/look', CoverageStatus.planned, owner: '#1881 B', title: 'lookTitle'),
  RouteCoverage('/help', CoverageStatus.planned, owner: '#1881 C', title: 'helpTitle'),
  RouteCoverage.excluded('/privacy', ProtectedSurface.identity, title: 'privacyTitle'),
  RouteCoverage.excluded('/business-privacy', ProtectedSurface.identity, title: 'privacyTitle'),
  RouteCoverage.excluded('/server', ProtectedSurface.secrets, title: 'backendServerTitle'),
  RouteCoverage.excluded('/app-update', ProtectedSurface.operator, title: 'appUpdateTitle'),
  RouteCoverage.excluded('/server-update', ProtectedSurface.operator, title: 'schemaUpdateTitle'),
  RouteCoverage.excluded('/server/new-instance', ProtectedSurface.operator, title: 'instanceWizardTitle'),
  RouteCoverage.excluded('/consent', ProtectedSurface.authentication, title: 'consentTitle'),
  RouteCoverage('/profiles', CoverageStatus.planned, owner: '#1881 B', title: 'profilesTitle'),
  RouteCoverage.excluded('/applications', ProtectedSurface.provider, title: 'applicationsTitle'),
  RouteCoverage('/task-recorder', CoverageStatus.recorder, title: 'taskRecorderTitle'),
  RouteCoverage('/task-wizard', CoverageStatus.recorder, title: 'taskWizardTitle'),
  RouteCoverage('/business-task-wizard', CoverageStatus.recorder, title: 'taskWizardTitle'),
  RouteCoverage('/task-workbench', CoverageStatus.recorder, title: 'taskWorkbenchTitle'),
  RouteCoverage('/account-activity', CoverageStatus.planned, owner: '#1881 B', title: 'tabMoney'),
  RouteCoverage('/organisation/:id/overview', CoverageStatus.planned, owner: '#1881 B', record: RecordKind.organisation),
  RouteCoverage('/businesses', CoverageStatus.planned, owner: '#1881 B', title: 'businessesSummaryTitle'), // #4621
  RouteCoverage.excluded('/linked-accounts', ProtectedSurface.authentication, title: 'linkedAccountsTitle'),
  // #2388 — pages opened over another screen, covered as that screen is.
  RouteCoverage('/discover/workspace', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage.excluded('/account-messages/thread', ProtectedSurface.messenger),
  RouteCoverage.excluded('/me/messages/thread', ProtectedSurface.messenger),
  RouteCoverage.excluded('/me/messages/inquiries', ProtectedSurface.messenger, title: 'messengerInquiriesTitle'),
  RouteCoverage.excluded('/me/messages/starred', ProtectedSurface.messenger, title: 'messengerStarred'),
  RouteCoverage.excluded('/me/messages/new-group', ProtectedSurface.messenger, title: 'meGroupAdd'),
  RouteCoverage.excluded('/me/messages/new', ProtectedSurface.messenger, title: 'newConversationTitle'),
  RouteCoverage.excluded('/me/messages/:ref', ProtectedSurface.messenger, record: RecordKind.conversation, list: '/me?tab=messages'),
  RouteCoverage('/templates/compare', CoverageStatus.planned, owner: '#1881 B', title: 'compareTitle'),
  RouteCoverage('/templates/detail', CoverageStatus.planned, owner: '#1881 B'),
  RouteCoverage('/task-recorder/guide', CoverageStatus.recorder, title: 'taskGuideTitle'),
  RouteCoverage('/task-recorder/recording', CoverageStatus.recorder),
  RouteCoverage('/task-workbench/storyboard', CoverageStatus.recorder, title: 'taskWorkbenchReviewIllustrations'),
  RouteCoverage.excluded('/money/repartition', ProtectedSurface.payment, title: 'exportSheetNameExpenseRepartitions'),
  RouteCoverage.excluded('/money/settlement', ProtectedSurface.payment, title: 'settlementAction'),
  RouteCoverage(
    '/account-activity/history',
    CoverageStatus.planned,
    owner: '#1881 B', title: 'accountActivityTitle',
  ),
  RouteCoverage('/help/support-bundle', CoverageStatus.planned, owner: '#1881 C', title: 'supportTitle'),
  RouteCoverage.excluded('/server/new-instance/first-start', ProtectedSurface.operator, title: 'instanceWizardTitle'),
  RouteCoverage('/onboarding', CoverageStatus.planned, owner: '#1881 B', title: 'onboardingTitle'),
  RouteCoverage.excluded('/scan-join', ProtectedSurface.authentication, title: 'scanJoinTitle'),
  RouteCoverage.excluded('/mcp/confirm/:id', ProtectedSurface.provider, record: RecordKind.request),
  RouteCoverage.excluded('/oauth/consent', ProtectedSurface.authentication, title: 'mcpConsentTitle'),
  RouteCoverage.excluded('/assistants', ProtectedSurface.provider, title: 'mcpAssistantsTitle'),
  // #2150 — the Connect an assistant page: excluded as its sibling assistant surfaces are.
  RouteCoverage.excluded('/assistants/connect', ProtectedSurface.provider, title: 'mcpConnectTitle'),
  RouteCoverage.excluded('/database/assistant-approvals', ProtectedSurface.provider, title: 'mcpReviewTitle'),
  RouteCoverage.excluded('/installation/assistants', ProtectedSurface.operator, title: 'instanceTitle'),
  RouteCoverage.excluded('/installation/settings', ProtectedSurface.operator, title: 'settingsPlatformTitle'),
  RouteCoverage.excluded('/installation/diagnostics', ProtectedSurface.operator, title: 'diagnosticsTitle'),
  RouteCoverage.excluded('/settings/system-date/:business', ProtectedSurface.operator, record: RecordKind.organisation),
  RouteCoverage.excluded('/settings/assistants', ProtectedSurface.provider, title: 'mcpPolicyTitle'),
  RouteCoverage.excluded('/settings/assistant-setup', ProtectedSurface.provider, title: 'assistantSetupTitle'),
  RouteCoverage.excluded('/kiosk-gate', ProtectedSurface.authentication, title: 'kioskGateTitle'),
  RouteCoverage.excluded('/kiosk', ProtectedSurface.authentication, title: 'memberKioskLabel'),
  RouteCoverage.excluded('/moved', ProtectedSurface.secrets, title: 'businessMovedTitle'),
  RouteCoverage.excluded('/moved/:business', ProtectedSurface.secrets, record: RecordKind.organisation),
  RouteCoverage.excluded('/member-before', ProtectedSurface.secrets, title: 'memberBeforeTitle'),
  RouteCoverage('/pending', CoverageStatus.planned, owner: '#1881 B', title: 'pendingApprovalTitle'),
  RouteCoverage.excluded('/messages', ProtectedSurface.messenger, title: 'messagesTitle'),
  RouteCoverage('/calendar', CoverageStatus.recorded, title: 'tabCalendar'),
  RouteCoverage('/directory', CoverageStatus.planned, owner: '#1881 B', title: 'directoryTitle'),
  RouteCoverage.excluded('/money', ProtectedSurface.payment, title: 'tabMoney'),
  RouteCoverage('/reserve', CoverageStatus.recorded, selfOpening: true, title: 'shellReserveButton'),
  RouteCoverage('/settings', CoverageStatus.planned, owner: '#1884', title: 'settingsTitle'),
  RouteCoverage.excluded('/developer', ProtectedSurface.secrets, title: 'developerTitle'),
  RouteCoverage('/formats', CoverageStatus.planned, owner: '#1884', title: 'regionalFormatsTitle'),
  // Only a redirect to the inbox's alerts, whose feed mixes in private
  // notes: classified as its destination is.
  RouteCoverage.excluded('/events', ProtectedSurface.messenger, title: 'tabEvents'),
  RouteCoverage('/plan', CoverageStatus.recorded, title: 'tabPlan'),
  RouteCoverage.excluded('/conversation/:conversationId', ProtectedSurface.messenger, record: RecordKind.conversation, list: '/messages'),
  RouteCoverage('/res/:id', CoverageStatus.recorded, record: RecordKind.booking, list: '/calendar'),
  RouteCoverage('/space/:kind/:id', CoverageStatus.planned, owner: '#1881 A', record: RecordKind.place, list: '/discover'),
  RouteCoverage('/place/:kind/:id', CoverageStatus.planned, owner: '#1881 A', record: RecordKind.place, list: '/reserve'),
  RouteCoverage('/library', CoverageStatus.planned, owner: '#1884', title: 'libraryTitle'),
  RouteCoverage('/whatsapp-group/:workspaceId/:groupId', CoverageStatus.planned, owner: '#1884', record: RecordKind.whatsappGroup, list: '/directory'),
  RouteCoverage('/workspace-code', CoverageStatus.planned, owner: '#1884', title: 'workspaceCodeTitle'),
  RouteCoverage.excluded('/nfc-config', ProtectedSurface.secrets, title: 'nfcConfigTitle'),
  // #3675 — a device credential is answered on this page: never recorded.
  RouteCoverage.excluded('/badge-kiosks', ProtectedSurface.secrets, title: 'kioskDevicesTitle'),
  RouteCoverage('/settings/system-date', CoverageStatus.planned, owner: '#1884', title: 'systemDatePageTitle'),
  // the code that opens the copy on the new server stands here
  RouteCoverage.excluded('/settings/business-move', ProtectedSurface.secrets, title: 'businessMoveTitle'),
  RouteCoverage.excluded('/settings/old-records', ProtectedSurface.secrets, title: 'oldRecordsTitle'),
  RouteCoverage.excluded('/payment-config', ProtectedSurface.payment, title: 'payConfigTitle'),
  RouteCoverage.excluded('/billing', ProtectedSurface.payment, title: 'billingTitle'),
  RouteCoverage.excluded('/invoices', ProtectedSurface.payment, title: 'featureInvoicing'),
  // #3607, #3614 — an open invoice's and a customer's address: the same payment surface.
  RouteCoverage.excluded('/invoices/:id', ProtectedSurface.payment, record: RecordKind.invoice),
  RouteCoverage.excluded('/invoices/customer/:id', ProtectedSurface.payment, record: RecordKind.customer),
  RouteCoverage.excluded('/invoices/to-match/:id', ProtectedSurface.payment, record: RecordKind.customer),
  RouteCoverage.excluded('/invoices/goods-proofs', ProtectedSurface.payment, title: 'goodsProofsWaitingTitle'),
  RouteCoverage.excluded('/invoice-register', ProtectedSurface.payment, title: 'invoiceRegisterTitle'),
  RouteCoverage.excluded('/einvoice-config', ProtectedSurface.payment, title: 'einvoiceConfigTitle'),
  RouteCoverage('/documents', CoverageStatus.planned, owner: '#1884', title: 'moneySectionDocuments'),
  RouteCoverage.excluded('/invoicing/wizard', ProtectedSurface.payment, title: 'wizardTitle'),
  RouteCoverage.excluded('/invoicing/standalone/new', ProtectedSurface.payment, title: 'invoiceCreate'),
  RouteCoverage('/member/:memberId', CoverageStatus.planned, owner: '#1884', record: RecordKind.member, list: '/members'),
  RouteCoverage('/report-editor', CoverageStatus.planned, owner: '#1884', title: 'reportEditorTitle'),
  RouteCoverage('/roles', CoverageStatus.recorded, title: 'rolesTitle'),
  RouteCoverage.excluded('/settings/personal-info', ProtectedSurface.identity, title: 'personalInfoTitle'),
  RouteCoverage(
    '/settings/payment-terms',
    CoverageStatus.planned,
    owner: '#1884', title: 'paymentTermsTitle',
  ),
  RouteCoverage('/settings/sites', CoverageStatus.planned, owner: '#1884', title: 'featureMultiSite'), RouteCoverage('/settings/retention-policies', CoverageStatus.planned, owner: '#1884', title: 'retentionPoliciesTitle'), RouteCoverage('/settings/data-stores', CoverageStatus.planned, owner: '#1884', title: 'dataStoresTitle'), // #4534
  RouteCoverage.excluded('/money/status', ProtectedSurface.payment, title: 'statusTitle'),
  // #2577 — the purchase and sales pages: doors to recorded screens.
  RouteCoverage('/money/purchases', CoverageStatus.planned, owner: '#1884', title: 'hubPurchasesTitle'),
  RouteCoverage('/money/purchases/doc/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.bill),
  RouteCoverage('/money/purchases/approvals', CoverageStatus.planned, owner: '#1884', title: 'purchaseApprovalsTitle'),
  RouteCoverage('/money/suppliers', CoverageStatus.planned, owner: '#1884', title: 'bookRoleSuppliers'),
  RouteCoverage('/money/suppliers/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.supplier),
  RouteCoverage('/money/customers', CoverageStatus.planned, owner: '#1884', title: 'billingCustomersTitle'), RouteCoverage('/money/customer-groups', CoverageStatus.planned, owner: '#1884', title: 'customerGroupsTitle'),
  RouteCoverage('/money/delivery-charges', CoverageStatus.planned, owner: '#1884', title: 'documentChargesTitle'),
  // #4161 — the stock records and one movement at its address.
  RouteCoverage('/stock', CoverageStatus.planned, owner: '#1884', title: 'permModuleStock'),
  RouteCoverage('/stock/movements', CoverageStatus.planned, owner: '#1884', title: 'stockTabMovements'),
  RouteCoverage('/stock/movements/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.movement),
  RouteCoverage('/stock/reorder', CoverageStatus.planned, owner: '#1884', title: 'stockReorderTitle'),
  RouteCoverage('/stock/value', CoverageStatus.planned, owner: '#1884', title: 'stockValueTitle'),
  RouteCoverage('/stock/transfers', CoverageStatus.planned, owner: '#1884', title: 'stockTransfersTitle'),
  RouteCoverage('/stock/counts', CoverageStatus.planned, owner: '#1884', title: 'stockCountsTitle'),
  RouteCoverage('/stock/groups', CoverageStatus.planned, owner: '#1884', title: 'itemGroupsTitle'),
  RouteCoverage('/stock/where/:itemId', CoverageStatus.planned, owner: '#1884', record: RecordKind.item, list: '/stock/items'),
  RouteCoverage('/stock/cycle-counts', CoverageStatus.planned, owner: '#1884', title: 'stockCycleTitle'),
  RouteCoverage('/stock/cycle-counts/:taskId', CoverageStatus.planned, owner: '#1884', record: RecordKind.count),
  RouteCoverage('/stock/opening', CoverageStatus.planned, owner: '#1884', title: 'stockOpeningTitle'),
  RouteCoverage('/stock/expiry', CoverageStatus.planned, owner: '#1884', title: 'stockExpiryTitle'),
  RouteCoverage('/stock/units', CoverageStatus.planned, owner: '#1884', title: 'stockUnitsTitle'),
  // #4442, #4485 -- Settings > Units of measure, and Master data.
  RouteCoverage('/settings/values', CoverageStatus.planned, owner: '#1884', title: 'settingsWorkspaceTitle'),
  RouteCoverage('/settings/master-data/files', CoverageStatus.planned, owner: '#1884', title: 'featureDataTakeOnTitle'),
  RouteCoverage('/settings/master-data/files/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.file),
  RouteCoverage('/settings/units', CoverageStatus.planned, owner: '#1884', title: 'featureUnitsOfMeasureTitle'),
  RouteCoverage('/settings/devices', CoverageStatus.planned, owner: '#1884', title: 'devicePairingTitle'), RouteCoverage('/settings/customer-links', CoverageStatus.planned, owner: '#1884', title: 'businessLinksAskedTitle'),
  RouteCoverage('/money/bank-accounts', CoverageStatus.planned, owner: '#1884', title: 'bankAccountsTitle'),
  RouteCoverage('/money/bank', CoverageStatus.planned, owner: '#1884', title: 'bankStatementsTitle'),
  RouteCoverage('/money/expense-categories', CoverageStatus.planned, owner: '#1884', title: 'expenseCategoriesTitle'), RouteCoverage('/money/supplier-contact-roles', CoverageStatus.planned, owner: '#1884', title: 'supplierContactRolesTitle'),
  RouteCoverage('/money/service-categories', CoverageStatus.planned, owner: '#1884', title: 'serviceCategoriesTitle'), RouteCoverage('/sessions/rooms', CoverageStatus.planned, owner: '#1884', title: 'sessionRoomsTitle'), RouteCoverage('/sessions/timetable', CoverageStatus.planned, owner: '#1884', title: 'sessionTimetableTitle'), RouteCoverage('/sessions/practitioners', CoverageStatus.planned, owner: '#1884', title: 'sessionPractitionersTitle'), RouteCoverage('/sessions/products', CoverageStatus.planned, owner: '#1884', title: 'sessionProductsTitle'), RouteCoverage('/sessions/book', CoverageStatus.planned, owner: '#1884', title: 'navBookClass'), RouteCoverage('/sessions/held', CoverageStatus.planned, owner: '#1884', title: 'sessionHoldingsTitle'), RouteCoverage('/sessions/appointment', CoverageStatus.planned, owner: '#1884', title: 'appointmentTitle'), RouteCoverage('/sessions/appointment/client', CoverageStatus.planned, owner: '#1884', title: 'appointmentForClientAction'), RouteCoverage('/sessions/roster', CoverageStatus.planned, owner: '#1884', title: 'sessionRosterTitle'), RouteCoverage('/sessions/my-rooms', CoverageStatus.planned, owner: '#1884', title: 'sessionMyRoomsTitle'), RouteCoverage('/sessions/my-fees', CoverageStatus.planned, owner: '#1884', title: 'mySessionFeesTitle'), RouteCoverage('/absences/mine', CoverageStatus.planned, owner: '#1884', title: 'absenceMine'), RouteCoverage('/absences/sessions', CoverageStatus.planned, owner: '#1884', title: 'absenceOpenTitle'), RouteCoverage('/absences/:absenceId', CoverageStatus.planned, owner: '#1884', record: RecordKind.absence, list: '/absences/mine'), RouteCoverage('/sessions/roster/:sessionId', CoverageStatus.planned, owner: '#1884', record: RecordKind.session), RouteCoverage('/sessions/customers', CoverageStatus.planned, owner: '#1884', title: 'deskCustomersTitle'), RouteCoverage('/money/payment-term-profiles', CoverageStatus.planned, owner: '#1884', title: 'paymentTermProfilesTitle'), RouteCoverage('/settings/master-data', CoverageStatus.planned, owner: '#1884', title: 'deploymentKindMasterData'),
  RouteCoverage('/stock/items', CoverageStatus.planned, owner: '#1884', title: 'stockItemsTitle'),
  // #4480 -- one item at its own address, beside the list on a wide window.
  RouteCoverage('/stock/items/:itemId', CoverageStatus.planned, owner: '#1884', record: RecordKind.item),
  RouteCoverage('/stock/places', CoverageStatus.planned, owner: '#1884', title: 'stockPlacesTitle'),
  RouteCoverage('/stock/settings', CoverageStatus.planned, owner: '#1884', title: 'stockSettingsTitle'),
  RouteCoverage('/till', CoverageStatus.planned, owner: '#1884', title: 'tillTitle'),
  RouteCoverage('/till/drawer', CoverageStatus.planned, owner: '#1884', title: 'tillDrawerManage'),
  // #4448 -- the till layout editor, opened from the drawer.
  RouteCoverage('/till/layout/:tillId', CoverageStatus.planned, owner: '#1884', record: RecordKind.till),
  RouteCoverage('/till/day', CoverageStatus.planned, owner: '#1884', title: 'tillDayTitle'), RouteCoverage('/till/journal', CoverageStatus.planned, owner: '#1884', title: 'tillDrawerJournal'), // #4371
  RouteCoverage('/till/reasons', CoverageStatus.planned, owner: '#1884', title: 'cashReasonsTitle'), RouteCoverage('/till/categories', CoverageStatus.planned, owner: '#1884', title: 'tillCategoriesTitle'),
  RouteCoverage('/till/bills', CoverageStatus.planned, owner: '#1884', title: 'tillBillsTitle'),
  RouteCoverage('/till/receipts', CoverageStatus.planned, owner: '#1884', title: 'counterSaleReceiptsTitle'),
  RouteCoverage('/money/quotes', CoverageStatus.planned, owner: '#1884', title: 'quotesTitle'),
  RouteCoverage('/money/quotes/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.quote),
  RouteCoverage('/money/quotes/:id/edit', CoverageStatus.planned, owner: '#1884', record: RecordKind.quote),
  RouteCoverage('/money/orders', CoverageStatus.planned, owner: '#1884', title: 'ordersTitle'), // #4623
  RouteCoverage('/money/orders/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.order),
  RouteCoverage('/money/orders/:id/edit', CoverageStatus.planned, owner: '#1884', record: RecordKind.order),
  RouteCoverage('/money/projects', CoverageStatus.planned, owner: '#1884', title: 'projectsMenu'), // #5012
  RouteCoverage('/money/projects/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.project),
  RouteCoverage('/money/projects/:id/schedule', CoverageStatus.planned, owner: '#1884', record: RecordKind.project),
  RouteCoverage('/time', CoverageStatus.planned, owner: '#1884', title: 'projectsKindTime'),
  RouteCoverage('/projects', CoverageStatus.planned, owner: '#1884', title: 'projectsMenu'),
  RouteCoverage('/money/engagements', CoverageStatus.planned, owner: '#1884', title: 'engagementsTitle'),
  RouteCoverage('/money/engagements/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.engagement),
  RouteCoverage('/money/guest-passes', CoverageStatus.planned, owner: '#1884', title: 'guestPassesTitle'),
  RouteCoverage('/money/recurring-costs', CoverageStatus.planned, owner: '#1884', title: 'recurringCostsTitle'),
  RouteCoverage('/money/recurring-costs/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.recurringCost),
  RouteCoverage('/money/fee-statements', CoverageStatus.planned, owner: '#1884', title: 'sessionFeesTitle'),
  RouteCoverage('/money/fee-statements/:supplierId', CoverageStatus.planned, owner: '#1884', record: RecordKind.supplier),
  RouteCoverage('/money/purchase-orders', CoverageStatus.planned, owner: '#1884', title: 'purchaseOrdersTitle'),
  RouteCoverage('/money/purchase-orders/new', CoverageStatus.planned, owner: '#1884', title: 'purchaseOrderNew'),
  RouteCoverage('/money/purchase-orders/order/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.purchaseOrder),
  RouteCoverage('/money/purchase-orders/:id/edit', CoverageStatus.planned, owner: '#1884', record: RecordKind.purchaseOrder),
  RouteCoverage('/suppliers', CoverageStatus.planned, owner: '#1884', title: 'bookRoleSuppliers'),
  RouteCoverage('/money/payments', CoverageStatus.planned, owner: '#1884', title: 'recordedPaymentsTitle'),
  RouteCoverage('/money/online-payments', CoverageStatus.planned, owner: '#1884', title: 'payRecordListTitle'),
  RouteCoverage('/money/online-payments/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.payment),
  RouteCoverage('/money/sales', CoverageStatus.planned, owner: '#1884', title: 'accountingJournalSales'),
  RouteCoverage('/money/cash', CoverageStatus.planned, owner: '#1884', title: 'hubCashTitle'),
  RouteCoverage('/money/accounting', CoverageStatus.planned, owner: '#1884', title: 'hubAccountingTitle'),
  RouteCoverage('/money/accounting/exports', CoverageStatus.planned, owner: '#1884', title: 'accountingExportsTitle'), RouteCoverage('/money/accounting/chart', CoverageStatus.planned, owner: '#1884', title: 'bookChartPageTitle'), RouteCoverage('/money/space-rental', CoverageStatus.planned, owner: '#1884', title: 'spaceRentalPageTitle'), RouteCoverage('/money/catalogue', CoverageStatus.planned, owner: '#1884', title: 'masterDataGroupCatalogue'), RouteCoverage('/money/accounting-export-profiles', CoverageStatus.planned, owner: '#1884', title: 'accountingExportProfilesTitle'), RouteCoverage('/money/vat-filing-profiles', CoverageStatus.planned, owner: '#1884', title: 'featureVatFilingProfilesTitle'),
  RouteCoverage('/accounting/connected', CoverageStatus.planned, owner: '#1884', title: 'hubAccountingTitle'),
  RouteCoverage.excluded('/money/repartition-wizard', ProtectedSurface.payment, title: 'repartitionWizardTitle'),
  RouteCoverage('/settings/wording', CoverageStatus.planned, owner: '#1884', title: 'wordingTitle'),
  RouteCoverage('/settings/colours', CoverageStatus.planned, owner: '#1884', title: 'coloursTitle'),
  RouteCoverage(
    '/settings/roles-of-this-space',
    CoverageStatus.recorded, title: 'rolesOfSpaceTitle',
  ),
  RouteCoverage('/settings/what-you-can-do', CoverageStatus.recorded, title: 'whatYouCanDoTitle'),
  RouteCoverage('/settings/questions', CoverageStatus.planned, owner: '#1884', title: 'questionsTitle'),
  RouteCoverage('/attention', CoverageStatus.planned, owner: '#1884', title: 'featureDecisionSurfaceTitle'),
  RouteCoverage(
    '/reservations/period',
    CoverageStatus.planned,
    owner: '#1884', title: 'calendarKindReservation',
  ),
  RouteCoverage(
    '/workspace-overview',
    CoverageStatus.planned,
    owner: '#1884', title: 'overviewTitle',
  ),
  RouteCoverage(
    '/setup',
    CoverageStatus.planned,
    owner: '#1884', title: 'configureWorkspaceTitle',
  ),
  RouteCoverage(
    '/setup/levels',
    CoverageStatus.planned,
    owner: '#1884', title: 'sitesLevels',
  ),
  RouteCoverage(
    '/setup/launch',
    CoverageStatus.planned,
    owner: '#1884', title: 'setupLaunchGroupLaunch',
  ),
  RouteCoverage(
    '/setup/step/:id',
    CoverageStatus.planned,
    owner: '#1884', record: RecordKind.step,
  ),
  RouteCoverage(
    '/settings/number-sequences',
    CoverageStatus.planned,
    owner: '#1884', title: 'numberSequencesTitle',
  ),
  RouteCoverage('/members/managed', CoverageStatus.planned, owner: '#1884', title: 'managedProfileTitle'),
  RouteCoverage('/members/privacy', CoverageStatus.planned, owner: '#1884', title: 'privacyAdminTitle'),
  RouteCoverage('/members/privacy/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.request),
  RouteCoverage('/members/client-records/disposal', CoverageStatus.planned, owner: '#1884', title: 'recordDisposalTitle'),
  RouteCoverage.excluded('/payment-methods', ProtectedSurface.payment, title: 'paymentInstructionsTitle'),
  RouteCoverage.excluded('/legal-identity', ProtectedSurface.identity, title: 'legalIdentityTitle'),
  RouteCoverage.excluded('/deployment', ProtectedSurface.secrets, title: 'deploymentTitle'),
  RouteCoverage.excluded('/vat-declarations', ProtectedSurface.payment, title: 'vatDeclTitle'),
  RouteCoverage.excluded('/vat-declarations/:id', ProtectedSurface.payment, record: RecordKind.vatReturn),
  RouteCoverage.excluded('/vat', ProtectedSurface.payment, title: 'vatRatesTile'),
  RouteCoverage('/services', CoverageStatus.planned, owner: '#1884', title: 'servicesTitle'),
  RouteCoverage('/accessories', CoverageStatus.planned, owner: '#1884', title: 'accessoriesTitle'),
  RouteCoverage('/features', CoverageStatus.recorded, title: 'featuresTitle'),
  RouteCoverage('/workspace-settings', CoverageStatus.planned, owner: '#1884', title: 'workspaceSettingsTitle'),
  RouteCoverage('/reports', CoverageStatus.planned, owner: '#1884', title: 'uxReportsTitle'),
  RouteCoverage('/validation', CoverageStatus.recorded, title: 'validationTitle'),
  RouteCoverage('/availability', CoverageStatus.planned, owner: '#1884', title: 'availabilityTitle'), RouteCoverage('/opening-days', CoverageStatus.planned, owner: '#1884', title: 'availabilityClosureDays'),
  RouteCoverage('/bi', CoverageStatus.planned, owner: '#1884', title: 'biTitle'),
  RouteCoverage('/site-figures', CoverageStatus.planned, owner: '#1884', title: 'siteFiguresTitle'),
  RouteCoverage('/bi/classes', CoverageStatus.planned, owner: '#1884', title: 'classesAheadTitle'),
  RouteCoverage('/bi/passes', CoverageStatus.planned, owner: '#1884', title: 'overviewPassesEnding'),
  RouteCoverage('/bi/report/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.report),
  RouteCoverage('/members', CoverageStatus.planned, owner: '#1884', title: 'membersTitle'),
  RouteCoverage('/members/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.member),
  RouteCoverage('/members/employees', CoverageStatus.planned, owner: '#1884', title: 'featureEmployeesTitle'),
  RouteCoverage('/members/employees/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.member),
  RouteCoverage('/members/plans', CoverageStatus.planned, owner: '#1884', title: 'plansTitle'),
  RouteCoverage('/members/plans/:id', CoverageStatus.planned, owner: '#1884', record: RecordKind.plan),
  RouteCoverage('/editor', CoverageStatus.planned, owner: '#1884', title: 'editorTitle'),
  RouteCoverage(
    '/editor/level/:levelId',
    CoverageStatus.planned,
    owner: '#1884', record: RecordKind.level,
  ),
];
