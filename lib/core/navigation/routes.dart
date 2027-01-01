// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4422 — a route path is a symbol. A screen that opens a page names it
// here instead of spelling `'/…'` where it calls `context.go` or
// `context.push`; test/lint/route_registry_test.dart checks every symbol
// against the paths the live router registers, so a link to a page that
// no longer exists fails there, and test/lint/route_symbols_test.dart
// holds the inline spellings that remain to a budget that only falls.
//
// A fixed path is a `static const`; a path with a parameter is a
// `static String` builder whose body is the path with the parameter
// interpolated. A query a page reads (`?tab=`, `?join=`) is part of the
// symbol.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import 'project_tab.dart';

export 'project_tab.dart';

/// The bare address, the way into the business that is open: the router answers it with the start page of the person in
/// that business, or with the page they asked for before. Whoever opens a business goes here and names no page of it.
const kHomeAddress = '/';

/// #4418 -- the id a quote's editor is opened with for a quote not yet made (`Routes.moneyQuoteNew`).
const newQuoteId = 'new';

/// #4623 -- the id an order's editor is opened with for an order not yet made (`Routes.moneyOrderNew`).
const newOrderId = 'new';

/// The query that names, in the address of a page or of a new document, the customer it is about: an id, never a name.
const customerQuery = 'customer';

/// The query that names the supplier a new purchase order goes to: an id, never a name.
const supplierQuery = 'supplier';

/// The query key of the project a new purchase order is for.
const projectQuery = 'project';

/// The locations the app opens, by name.
abstract final class Routes {
  /// The task wizard: guides, recordings and tools in one place.
  static const taskWizard = '/task-wizard';

  static const accessories = '/accessories';
  static const accountActivity = '/account-activity';
  static const accountMessages = '/account-messages';
  static const applications = '/applications';
  static const assistants = '/assistants';
  static const auth = '/auth';
  static const demo = '/demo';

  /// The made-up businesses this server shows to anybody.
  static const look = '/look';
  static const availability = '/availability';
  /// #3631 -- the closure days and public holidays, for a business that books places or gives sessions.
  static const openingDays = '/opening-days';
  static const badgeKiosks = '/badge-kiosks';

  /// The move of the business to another server, for its owner.
  static const businessMove = '/settings/business-move';

  /// The chosen date of a test business, for its owner.
  static const systemDate = '/settings/system-date';

  /// Where a business is that this server has let go, for each of its members.
  static const businessMoved = '/moved';

  /// The same for the business with this number on the server with the number [server], which need not be the selected one.
  static String businessMovedOf(String business, {required String server}) => '/moved/$business?server=${Uri.encodeQueryComponent(server)}';

  /// The question about the old records of a business that moved, for its owner.
  static const oldRecords = '/settings/old-records';

  /// Where somebody confirms with the code of the old server that they were a member of a business that came here.
  static const memberBefore = '/member-before';
  static const bi = '/bi';
  // the figures of the sites side by side; outside the analytics, because rentals and goods ask for other rights
  static const siteFigures = '/site-figures';
  static const billing = '/billing';
  static const calendar = '/calendar';
  /// #3636 -- the calendar on its sessions board (the planner of the classes).
  static const calendarSessions = '/calendar?board=sessions';
  static const connections = '/connections';
  static const consentReview = '/consent?review=1';
  static const databaseAssistantApprovals = '/database/assistant-approvals';
  static const deployment = '/deployment';
  static const developer = '/developer';
  static const discover = '/discover';
  static const discoverAvailability = '/discover-availability';
  static const documents = '/documents';
  static const editor = '/editor';
  static const einvoiceConfig = '/einvoice-config';
  static const events = '/events';
  static const features = '/features';
  static const installationAssistants = '/installation/assistants';
  static const installationDiagnostics = '/installation/diagnostics'; // #4731

  /// The same page at the businesses of the server and the other servers.
  static const installationBusinesses = '/installation/diagnostics?tab=businesses';
  /// The values of the whole installation, for its operator.
  static const installationSettings = '/installation/settings';
  static const invoiceRegister = '/invoice-register';
  static const invoices = '/invoices';
  static const invoicingStandaloneNew = '/invoicing/standalone/new';
  static const legalIdentity = '/legal-identity';
  static const library = '/library';
  static const linkedAccounts = '/linked-accounts';
  static const mePersonalInfo = '/me/account/personal';
  static const mePrivacy = '/me/account/privacy';
  static const meFormats = '/me/formats';
  static const me = '/me';

  /// The download of what is stored about the person.
  static const meDataProfile = '/me/data?view=profile';
  static const meTabMe = '/me?tab=me';
  static const meTabMessages = '/me?tab=messages';
  static const meSpaces = '/me/spaces';
  static const members = '/members';
  static const membersManaged = '/members/managed';
  static const membersPrivacy = '/members/privacy';
  static const membersEmployees = '/members/employees';
  static const membersRecordDisposal = '/members/client-records/disposal';
  static const messages = '/messages';
  static const money = '/money';
  static const moneyAccounting = '/money/accounting';
  static const bookChart = '/money/accounting/chart'; // #4645
  static const spaceRental = '/money/space-rental'; // #4690
  static const moneyCash = '/money/cash';
  static const moneyCustomers = '/money/customers';
  static const moneyCustomerGroups = '/money/customer-groups';

  /// The kinds of delivery charge a quote or an order can carry.
  static const moneyChargeCodes = '/money/delivery-charges';
  static const moneyOrders = '/money/orders';
  static const moneyOrderNew = '/money/orders/$newOrderId/edit';
  static const moneyProjects = '/money/projects'; // #5012
  static const memberTime = '/time'; // a member's own time on projects
  static const moneyProjectsAdd = '/money/projects?add=1'; // the page with a new project already asked
  static const moneyPurchases = '/money/purchases';

  /// The online payments their provider reported a refund, a dispute or a fee of.
  static const moneyOnlinePayments = '/money/online-payments';

  /// The page of the online payment [id].
  static String moneyOnlinePayment(String id) => '/money/online-payments/${Uri.encodeComponent(id)}';
  static const purchaseOrderNew = '/money/purchase-orders/new';
  static const moneyQuotes = '/money/quotes';
  static const moneyQuoteNew = '/money/quotes/$newQuoteId/edit';
  static const moneyRepartitionWizard = '/money/repartition-wizard';
  static const moneyStatus = '/money/status';
  static const moneySuppliers = '/money/suppliers';

  /// What the business pays its suppliers again and again.
  static const moneyRecurringCosts = '/money/recurring-costs';

  /// What the business owes its freelance teachers, by month.
  static const moneyFeeStatements = '/money/fee-statements';
  /// #4496 -- the bank accounts statements are imported into.
  static const moneyBankAccounts = '/money/bank-accounts';

  /// #5136 -- the bank statements: load a file, map its movements.
  static const moneyBank = '/money/bank';

  /// The same page asked for the movements still to match: what a count of them opens.
  static const moneyBankToMatch = '/money/bank?match=1';
  static const guestPasses = '/money/guest-passes'; // #3308
  static const useCatalogue = '/money/catalogue'; // #4718
  /// #4512 -- the categories an expense is filed under.
  static const moneyExpenseCategories = '/money/expense-categories';
  /// #4522 -- the payment-term profiles.
  static const moneyPaymentTermProfiles = '/money/payment-term-profiles';
  /// #4529 -- the categories a service is listed under.
  static const moneyServiceCategories = '/money/service-categories';
  /// #4532 -- the numbers an accountant's file needs, kept per issuer.
  static const moneyAccountingExportProfiles = '/money/accounting-export-profiles';

  /// #4533 -- who files the VAT returns, dated per country.
  static const moneyVatFilingProfiles = '/money/vat-filing-profiles';
  // #3630 -- the rooms and the practitioners of a business that gives sessions (Master data)
  static const sessionRooms = '/sessions/rooms';

  /// The page of one place of the plan or of a site: what kind it is and its id.
  static String place(String kind, String id) => '/place/$kind/$id';
  static const sessionPractitioners = '/sessions/practitioners';
  /// #3631 -- the timetable of the weekly classes.
  static const sessionTimetable = '/sessions/timetable';
  // #4621 — the summary of every business a person runs, the page they open on
  static const businesses = '/businesses';
  static const sessionProducts = '/sessions/products'; // #3633
  // #3632 — the classes of the next two weeks, to book
  static const sessionBooking = '/sessions/book';
  static const sessionHoldings = '/sessions/held'; // #3633 what a person holds
  static const sessionAppointment = '/sessions/appointment'; // #3637 an appointment in a practitioner's free time
  static const sessionAppointmentForClient = '/sessions/appointment/client'; // #4356 booked for a client
  /// #3635 -- the roster of the day, and one session's people with their check-in.
  static const sessionRoster = '/sessions/roster';
  static const sessionRosterOne = '/sessions/roster/:sessionId';
  /// The rooms its reader reserved or was given: a practitioner's own.
  static const sessionMyRooms = '/sessions/my-rooms';

  /// [sessionMyRooms] on the reservation [reservationId], in the week of [at] when it is known.
  static String sessionMyRoomsOn(String reservationId, DateTime? at) => Uri(
    path: sessionMyRooms,
    queryParameters: {'reservation': reservationId, 'at': ?at?.toUtc().toIso8601String()},
  ).toString();

  /// The confirmed fee statements of the teacher who reads them.
  static const sessionMyFees = '/sessions/my-fees';

  /// The reader's own time away, opened from Me; it needs no classes.
  static const myAbsences = '/absences/mine';

  /// The sessions an absence left without a teacher.
  static const openSessions = '/absences/sessions';

  /// One absence and the sessions it touches.
  static const absenceOne = '/absences/:absenceId';

  /// The studio's customers at the desk: what each holds, their visits, their late cancellations and no-shows.
  static const sessionCustomers = '/sessions/customers';
  // #1247 — one place that answers "does anything need me?"
  static const attention = '/attention';
  /// #4518 -- the roles of a supplier's contacts.
  static const moneySupplierContactRoles = '/money/supplier-contact-roles';
  static const nfcConfig = '/nfc-config';
  static const onboarding = '/onboarding';
  static const onboardingJoin = '/onboarding?join=1';
  static const paymentConfig = '/payment-config';
  static const paymentMethods = '/payment-methods';
  static const plan = '/plan';
  static const privacy = '/privacy';
  static const profiles = '/profiles';
  static const reports = '/reports';
  static const reportsDocuments = '/reports?section=documents';
  static const reserve = '/reserve';
  static const roles = '/roles';
  static const scanJoin = '/scan-join';
  static const server = '/server';
  static const serverNewInstance = '/server/new-instance';
  static const services = '/services';
  static const settings = '/settings';
  static const settingsAssistantSetup = '/settings/assistant-setup';
  static const settingsAssistants = '/settings/assistants';
  static const settingsColours = '/settings/colours';
  static const settingsDevices = '/settings/devices';
  static const settingsMasterData = '/settings/master-data';

  /// The page that brings records from the files of another system.
  static const takeOn = '/settings/master-data/files';

  /// #4534 -- the retention policies and data stores the business keeps on record.
  static const settingsRetentionPolicies = '/settings/retention-policies';
  static const settingsDataStores = '/settings/data-stores';
  /// #4168 -- the customer links other businesses asked of this one.
  static const settingsCustomerLinks = '/settings/customer-links';
  static const settingsNumberSequences = '/settings/number-sequences';
  static const settingsPaymentTerms = '/settings/payment-terms';
  static const settingsPersonalInfo = '/settings/personal-info';
  static const settingsPublicPage = '/settings/public-page';
  static const settingsQuestions = '/settings/questions';
  static const settingsRolesOfThisSpace = '/settings/roles-of-this-space';
  static const settingsSites = '/settings/sites';
  static const settingsUnits = '/settings/units';
  /// The values of the business, in sections and with a filter.
  static const settingsValues = '/settings/values';
  static const settingsWhatYouCanDo = '/settings/what-you-can-do';
  static const setup = '/setup';
  static const setupLaunch = '/setup/launch';
  static const setupLevels = '/setup/levels';
  static const stock = '/stock';
  static const stockItems = '/stock/items';
  static const stockItemsAdd = '/stock/items?add=1';

  /// The items that are sold for nothing: the list with its filter "Free of charge".
  static const stockItemsFree = '/stock/items?free=1';
  static const stockGroups = '/stock/groups';
  static const stockPlaces = '/stock/places';
  static const stockPlacesAdd = '/stock/places?add=1';
  static const stockSettings = '/stock/settings';
  static const stockOpening = '/stock/opening'; // what is on the shelves on the first day

  /// The page of the opening stock, at the line of [itemId].
  static String stockOpeningAt(String itemId) =>
      Uri(path: stockOpening, queryParameters: {'item': itemId}).toString();
  static const stockCountsAdd = '/stock/counts?add=1'; // the page with a new count already asked
  static const stockTransfers = '/stock/transfers'; // #5225 -- the loads on the road, from "Where is it"
  static const tillReceipts = '/till/receipts';
  static const tillDrawer = '/till/drawer';

  /// #4514 -- the business's cash reasons, from the Master data page.
  static const tillCashReasons = '/till/reasons';
  static const tillCategories = '/till/categories'; // #4530

  /// The bills paid from the drawer that wait for their payment.
  static const tillBills = '/till/bills';
  static const tillJournal = '/till/journal'; // #4371

  /// #4448 -- the layout editor of one till (`?name=` its name); [tillLayoutOf] fills in the till.
  static const tillLayout = '/till/layout/:tillId';

  static String tillLayoutOf(String tillId, String name) =>
      Uri(path: tillLayout.replaceFirst(':tillId', tillId), queryParameters: {'name': name}).toString();
  static const validation = '/validation';
  static const vat = '/vat';
  static const vatDeclarations = '/vat-declarations';
  static const workspaceCode = '/workspace-code';

  /// The page behind the QR code of a WhatsApp group of a business; [whatsappGroupOf] fills both in.
  static const whatsappGroup = '/whatsapp-group/:workspaceId/:groupId';

  static String whatsappGroupOf(String groupId, {required String workspaceId}) =>
      whatsappGroup.replaceFirst(':workspaceId', Uri.encodeComponent(workspaceId)).replaceFirst(':groupId', Uri.encodeComponent(groupId));
  static const workspaceOverview = '/workspace-overview';
  static const workspaceSettings = '/workspace-settings';

  static String biReport(String id) => '/bi/report/$id';
  static String conversation(String id) => '/conversation/$id';
  static String editorLevel(String levelId) => '/editor/level/$levelId';
  static String invoice(String id) => '/invoices/$id';

  /// The page of purchases with the delivered invoice [id] of a linked business opened over it.
  static String deliveredInvoice(String id) => '/money/purchases?invoice=${Uri.encodeQueryComponent(id)}';

  /// The page of the purchase order [id].
  static String purchaseOrder(String id) => '/money/purchase-orders/order/${Uri.encodeComponent(id)}';

  /// The page of the purchase document [id]: a supplier's bill, a credit note or a receipt.
  static String purchase(String id) => '/money/purchases/doc/${Uri.encodeComponent(id)}';

  /// The invoices for goods without VAT that lack transport papers.
  static const goodsProofsWaiting = '/invoices/goods-proofs';

  /// The payments of [customerId] that wait for an invoice.
  static String paymentsToMatch(String customerId) => '/invoices/to-match/$customerId';

  /// A new invoice of [customerId] with their rentals that no invoice has taken: those of [reservationIds], or without any
  /// named every one up to today.
  static String invoicingRentalsOf(String customerId, {List<String> reservationIds = const []}) => Uri(
    path: invoicingStandaloneNew,
    queryParameters: {'customer': customerId, 'rental': reservationIds.isEmpty ? 'due' : reservationIds},
  ).toString();

  /// The customers with the record of [customerId] open.
  static String moneyCustomer(String customerId) => _about(moneyCustomers, customerQuery, customerId);

  /// The sales orders of [customerId] alone.
  static String moneyOrdersOf(String customerId) => _about(moneyOrders, customerQuery, customerId);

  /// A new quote, for [customerId] when somebody is named.
  static String moneyQuoteNewFor(String? customerId) => _about(moneyQuoteNew, customerQuery, customerId);

  /// A new sales order, for [customerId] when somebody is named.
  static String moneyOrderNewFor(String? customerId) => _about(moneyOrderNew, customerQuery, customerId);

  /// A new invoice for goods or services, for [customerId] when somebody is named.
  static String invoicingStandaloneNewFor(String? customerId) =>
      _about(invoicingStandaloneNew, customerQuery, customerId);

  /// A new purchase order, to [supplierId] and for [projectId] when they are named.
  static String purchaseOrderNewFor(String? supplierId, {String? projectId}) => projectId == null
      ? _about(purchaseOrderNew, supplierQuery, supplierId)
      : Uri(path: purchaseOrderNew, queryParameters: {supplierQuery: ?supplierId, projectQuery: projectId}).toString();

  /// [path] with [id] under [key]; the plain path when nobody is named.
  static String _about(String path, String key, String? id) =>
      id == null ? path : Uri(path: path, queryParameters: {key: id}).toString();

  static String mcpConfirm(String id) =>
      '/mcp/confirm/${Uri.encodeComponent(id)}';
  static String member(String memberId) => '/member/$memberId';
  static String membersManagedFor(String memberId) =>
      '/members/managed?member=$memberId';
  static String moneyEngagement(String id) => '/money/engagements/$id';
  static String moneyOrder(String id) => '/money/orders/$id';
  static String moneyOrderEdit(String id) => '/money/orders/$id/edit';

  /// The editor of the order [id], opened at the first part the draft still lacks.
  static String moneyOrderEditMissing(String id) => '/money/orders/$id/edit?show=missing';
  /// The page of the project [id], open at [tab].
  static String moneyProject(String id, {ProjectTab tab = ProjectTab.overview}) => '/money/projects/$id${tab.query}';

  /// The work of the project [id] between the days [from] and [to], `yyyy-mm-dd` and both included.
  static String moneyProjectWork(String id, {required String from, required String to}) =>
      '/money/projects/$id${ProjectTab.work.query}&from=$from&to=$to';
  static String projectSchedule(String id) => '/money/projects/$id/schedule';
  static String moneyQuote(String id) => '/money/quotes/$id';
  static String moneyQuoteEdit(String id) => '/money/quotes/$id/edit';

  /// The editor of the quote [id], opened at the first part the draft still lacks.
  static String moneyQuoteEditMissing(String id) => '/money/quotes/$id/edit?show=missing';

  /// Whether [address] asks its editor to open at the first part the draft still lacks.
  static bool showsMissing(Uri address) => address.query == 'show=missing';

  /// Whether [address] asks its page to open with the form of a new record.
  static bool asksNew(Uri address) => address.query == 'add=1';

  /// #3636 -- the calendar's sessions board on [day].
  static String calendarSessionsOn(DateTime day) => '/calendar?day=${isoDay(day)}&board=sessions';
  static String sessionRosterOf(String sessionId) => '/sessions/roster/$sessionId';
  static String absenceOf(String absenceId) => '/absences/${Uri.encodeComponent(absenceId)}';
  static String reservation(String id) => '/res/$id';
  static String setupStep(String id) => '/setup/step/$id';
  static String stockCycleCount(String taskId) => '/stock/cycle-counts/$taskId';
  /// [takeOn] with the card of [kind] in sight.
  static String takeOnOf(String kind) => '/settings/master-data/files?kind=${Uri.encodeQueryComponent(kind)}';

  /// The page of the file [id] that was brought from another system.
  static String takeOnFile(String id) => '/settings/master-data/files/${Uri.encodeComponent(id)}';
  static String stockMovement(String id) => '/stock/movements/$id';
  static String stockWhere(String itemId, {String? lotId}) =>
      '/stock/where/$itemId${lotId == null ? '' : '?lot=$lotId'}';
}
