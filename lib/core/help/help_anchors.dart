// SPDX-License-Identifier: AGPL-3.0-or-later

import 'help_anchor_index.dart';

export 'help_anchors_availability.dart';

/// #1016 — the identity a help symbol, a guide heading, a screenshot and its crops all share.
///
/// Each dotted id names a guide heading comment and its screenshot.
/// `tool/build_help.dart` compiles the comments into the help anchor map.
///
/// `test/lint/help_anchor_test.dart` refuses an anchor that is missing
/// from any of the five guides, a duplicate, and a malformed id.
abstract final class HelpAnchor {
  /// Owner-authored public facts and inherited opening hours.
  static const workspacePublicPage = 'user.workspace.settings.public-page';

  /// #3549/#3550 — the kind of business and what it proposes.
  static const workspaceBusinessKind = 'user.workspace.settings.business-kind';

  /// #4496 -- Master data › Bank accounts.
  static const moneyBankAccounts = 'user.money.bank.accounts';

  /// #4512 — the categories an expense is filed under; #4522 — the payment-term profiles; #4529 — the service categories: all kept on the Master data page.
  static const moneyExpenseCategories = 'user.money.expense.categories';
  static const moneyPaymentTermProfiles = 'user.money.payment.term.profiles';
  static const moneyServiceCategories = 'user.money.service.categories'; static const moneyAccountingExportProfiles = 'user.money.accounting.export.profiles'; static const moneyVatFilingProfiles = 'user.money.vat.filing.profiles';
  /// #4518 — the contacts of a supplier, their roles and the terms agreed with it.
  static const moneySupplierContacts = 'user.money.supplier.contacts';
  static const moneySupplierBalance = 'user.money.suppliers.balance'; static const moneyUseCatalogue = 'user.money.use.catalogue'; // #4718

  /// #4164 — the billing customers: whom the business invoices, with or without an account.
  static const moneyBillingCustomers = 'user.money.customers.billing';

  /// #4164 B2 — a billing customer's access to their own invoices: the
  /// seller's invitation and the account's code.
  static const moneyBillingAccess = 'user.money.customers.access';

  /// #4168 — a billing customer linked to the business it is: the id a
  /// business gives a supplier, the supplier's request, and the answer.
  static const moneyBillingLink = 'user.money.customers.link';
  static const moneyBilledToYou = 'user.money.finances.billed';

  /// #4165 — a customer invoice without a month: issued by the business, paid by the customer apart from monthly invoices.
  static const moneyStandaloneInvoice = 'user.money.invoices.standalone';
  static const moneyStandalonePayment = 'user.money.finances.standalone';

  /// #4558 — the credit note of an issued invoice without a month, and how it differs from marking it erroneous.
  static const moneyInvoiceCreditNote = 'user.money.invoices.credit-note';

  /// #4166 — the customer quotes: an offer to a billing customer, sent and amended as revisions.
  static const moneyQuotes = 'user.money.quotes';
  static const moneyOrders = 'user.money.orders'; // #4623 — the sales orders: taken, confirmed, amended, never an invoice

  /// #4510 — a line of a quote or an invoice picked from the service catalogue.
  static const moneyLineService = 'user.money.lines.service';
  static const moneyEngagements = 'user.money.engagements';
  static const moneyStock = 'user.money.stock';
  static const moneyStockPlaces = 'user.money.stock.places';
  static const moneyStockReorder = 'user.money.stock.reorder';
  static const moneyStockValue = 'user.money.stock.value';
  static const moneyStockRegistry = 'user.money.stock.registry';
  static const moneyStockItem = 'user.money.stock.item';

  /// #4483 — acting on an item from the list: the phone's chips, the desk's toolbar.
  static const moneyStockActions = 'user.money.stock.actions';
  static const moneyStockGroups = 'user.money.stock.groups';
  /// #4523 -- shelf labels and price tags: the formats and Print labels.
  static const moneyStockLabels = 'user.money.stock.labels';
  static const moneyStockReversals = 'user.money.stock.reversals';
  static const moneyStockCycleCounts = 'user.money.stock.cycle';
  static const moneyStockScanning = 'user.money.stock.scanning';
  static const moneyStockNfc = 'user.money.stock.nfc';
  static const moneyStockRfid = 'user.money.stock.rfid';
  static const moneyStockWhereIs = 'user.money.stock.whereis';
  static const moneyStockExpiry = 'user.money.stock.expiry';
  static const moneyStockUnits = 'user.money.stock.units';
  static const moneyStockBulkRead = 'user.money.stock.bulkread';
  static const moneyTill = 'user.money.till';
  static const moneyTillBasket = 'user.money.till.basket'; // #4366
  static const moneyTillKeys = 'user.money.till.keys';
  static const moneyTillWeighed = 'user.money.till.weighed';
  static const moneyTillPay = 'user.money.till.pay';
  static const moneyGoodsDelivery = 'user.money.goods-delivery'; // #4561 goods delivered apart from the invoice
  static const moneyTillDrawer = 'user.money.till-drawer';
  static const moneyTillDrawerOpen = 'user.money.till-drawer.open'; // #4367 the float
  static const moneyTillDrawerCount = 'user.money.till-drawer.count';
  static const moneyTillDrawerDifference = 'user.money.till-drawer.difference';
  static const moneyTillDrawerDayClose = 'user.money.till-drawer.day-close';
  static const moneyTillDrawerTse = 'user.money.till-drawer.tse'; // #4369 the German TSE
  static const moneyTillJournal = 'user.money.till-journal'; // #4371 the French till journal
  static const moneyTillLayout = 'user.money.till-layout';
  static const moneyTillLayoutCanvas = 'user.money.till-layout.canvas';
  static const moneyTillLayoutCatalogue = 'user.money.till-layout.catalogue';
  static const moneyTillLayoutPreview = 'user.money.till-layout.preview';
  static const moneyTillCategories = 'user.money.till-categories'; // #4530
  static const moneyTillOffline = 'user.money.till-offline';
  static const moneyTillPrinter = 'user.money.till-printer';
  static const moneyTillReceipts = 'user.money.till.receipts';

  /// #3527 — the Sales, Purchases and Cash pages.
  static const moneySales = 'user.money.sales';
  static const moneyPurchases = 'user.money.purchases';
  static const moneyCash = 'user.money.cash';

  /// #3470 — the business's accounting journals, every export's codes.
  static const moneyAccountingJournals = 'user.money.accounting-journals';

  /// #3527 — an expense's VAT: rate, deductible share, fixed asset and a
  /// purchase from a supplier abroad.
  static const moneyExpenseVat = 'user.money.expenses.vat';
  // ── money · VAT ────────────────────────────────────────────────────
  /// The rate table: names, percentages, groups, the default star.
  static const moneyVatRates = 'user.money.vat.rates';

  /// The fiscal group a rate carries and what falls in each.
  static const moneyVatGroups = 'user.money.vat.groups';

  /// The periodic declaration built from the period's invoices.
  static const moneyVatDeclaration = 'user.money.vat.declaration';

  /// Out of scope, exempt or charging — what the norm then demands.
  static const moneyVatRegime = 'user.money.vat.regime';

  /// The intra-community number, checked for its country's shape.
  static const moneyVatNumber = 'user.money.vat.number';

  /// The account collected VAT is posted to.
  static const moneyVatAccount = 'user.money.vat.account';

  /// The statutory sentence a seller who charges no VAT prints.
  static const moneyVatExemptionReason = 'user.money.vat.exemption-reason';

  // ── money · legal identity and invoice mentions ────────────────────
  /// SIREN, SIRET, HRB, CIF — the seller's registration number.
  static const legalLegalId = 'user.money.legal.legal-id';

  /// Street, post code and city — what the e-invoice carries.
  static const legalAddress = 'user.money.legal.address';

  /// Company or association — which clause defaults a document prints.
  static const legalSellerKind = 'user.money.legal.seller-kind';

  /// What the organisation legally is, printed under its name.
  static const legalForm = 'user.money.legal.legal-form';

  /// The register a reader can check the seller with.
  static const legalRegistration = 'user.money.legal.registration';

  /// When the money is due, and what the reminders count from.
  static const legalPaymentTerms = 'user.money.legal.payment-terms';

  /// The interest a late payment carries.
  static const legalLatePenalty = 'user.money.legal.late-penalty';

  /// The fixed indemnity for collection costs.
  static const legalRecovery = 'user.money.legal.recovery';

  /// Whether paying early earns a discount.
  static const legalEscompte = 'user.money.legal.escompte';

  /// Insurer, policy and geographical cover.
  static const legalInsurance = 'user.money.legal.insurance';

  /// Anything else the trade or the country demands.
  static const legalSpecialMentions = 'user.money.legal.special-mentions';

  // ── money · billing ────────────────────────────────────────────────
  /// The price ladder behind percentage subscriptions.
  static const billingFeeBands = 'user.money.billing.fee-bands';

  /// Which percentages a member may pick.
  static const billingLevels = 'user.money.billing.levels';

  /// Days sold for a price, bought rather than subscribed.
  static const billingPackages = 'user.money.billing.packages';

  /// Name, days and price, then add.
  static const billingPackageNew = 'user.money.billing.package-new';

  /// Which design an invoice prints with, per kind and per language.
  static const reportsInvoiceTemplate = 'user.money.reports.invoice-template';

  /// How many reminders, how long after the term, and what they say.
  static const remindersRules = 'user.money.reminders.rules';

  /// When the month is billed — the subscription line goes ahead of it.
  static const billingSchedule = 'user.money.billing.schedule';

  // ── the remaining surfaces ─────────────────────────────────────────
  /// The sheet only proposes; the server checks on confirm.
  static const reservationsBookingSheet = 'user.reservations.booking-sheet';

  /// The readable name and the walk-in invite, in one.
  static const workspaceCode = 'user.workspace.code';

  /// Which service takes the money, and what is still missing.
  static const paymentsProvider = 'user.money.payments.provider';

  /// What a document calls each way of paying.
  static const paymentsMethods = 'user.money.payments.methods';

  /// The card's UID is stored as a hash, never as itself.
  static const badgesNfc = 'user.badges.nfc';

  /// One account, several spaces; a pair is one card.
  static const profileProfiles = 'user.profile.profiles';

  /// Number and date conventions, per device.
  static const profileRegionalFormats = 'user.profile.settings.regional-formats';

  /// Twelve or twenty-four hours.
  static const profileClock = 'user.profile.settings.clock';

  /// Times as the space's, or converted to yours.
  static const profileDeviceZone = 'user.profile.settings.device-zone';

  /// Which Supabase project the app talks to.
  static const backendServer = 'user.backend.server';

  /// The bundle that makes a self-host identical, not a fork.
  static const backendHow = 'user.backend.how';

  /// What the server enforces, not a set of switches.
  static const privacyVisibility = 'user.privacy.visibility';

  /// Produced on request, so it says what is true then.
  static const privacyExport = 'user.privacy.export';

  /// What the law requires the space to keep cannot go.
  static const privacyErase = 'user.privacy.erase';

  /// What is collected, why, and on what basis.
  static const privacyConsent = 'user.privacy.consent';

  /// What a business a person joins can see of them (#3594).
  static const privacyBusinessSees = 'user.privacy.business-sees';

  /// What an error report carries and where it goes (#4416).
  static const privacyErrorReports = 'user.privacy.error-reports';

  /// The error reports the installation's operator reads (#4416).
  static const advancedErrorReports = 'user.advanced.error-reports'; static const advancedDiagnostics = 'user.advanced.diagnostics'; // #4731

  /// Since when each app is available on each promised channel (#3732).
  static const advancedAppAvailability = 'user.advanced.app-availability';

  /// Bands, or a positioned layout that wins over them.
  static const reportsEditor = 'user.money.reports.editor';

  /// A level already reached is never sent twice.
  static const remindersAutomatic = 'user.money.reminders.automatic';

  // ── members, roles and features ────────────────────────────────────
  /// The percentage that picks the fee band.
  static const membersSubscription = 'user.members.subscription';

  /// What happens past the allowance, per member.
  static const membersOveragePolicy = 'user.members.overage-policy';

  /// How many OPEN reservations; bounds the backlog.
  static const membersReservationLimit = 'user.members.reservation-limit';

  /// How many OVERLAP in time; never your own.
  static const membersSimultaneous = 'user.members.simultaneous';

  /// What the counterparty makes of the tax.
  static const membersVatTreatment = 'user.members.vat-treatment';

  /// A price recorded as agreed, not typed over the tariff.
  static const membersNegotiation = 'user.members.negotiation';

  /// A co-owner counts as an owner wherever a rule asks.
  static const membersCoOwnership = 'user.members.co-ownership';

  /// Everything an administrator can do for one member.
  static const membersActions = 'user.members.actions';

  /// One function asks it, so revoking a cell revokes it everywhere.
  static const rolesMatrix = 'user.roles.matrix';

  /// The roles a space defines for itself.
  static const rolesSpace = 'user.roles.space';

  /// All of a feature or none — but never the arithmetic already applied.
  static const featuresSwitch = 'user.features.switch';

  // ── validation and the document library ────────────────────────────
  /// Each act has its own rule, and every decision is an event.
  static const validationOverview = 'user.validation.overview';

  /// How many must confirm; more than can is refused.
  static const validationRequiredCount = 'user.validation.required-count';

  /// Any administrator, or a named list.
  static const validationWhoMay = 'user.validation.who-may';

  /// At least one confirmation from an owner.
  static const validationOwnerRequired = 'user.validation.owner-required';

  /// Whether a one-person space works at all.
  static const validationOwnerSelf = 'user.validation.owner-self';

  /// Confirmations collected in list order.
  static const validationSequential = 'user.validation.sequential';

  /// An owner's own request, born settled.
  static const validationAutoOwner = 'user.validation.auto-validate-owner';

  /// The same for admins, independently.
  static const validationAutoAdmin = 'user.validation.auto-validate-admin';

  /// What the library shows and a member searches by.
  static const featureDocuments = 'user.documents.title';

  /// The link, not the file.
  static const documentsUrl = 'user.documents.url';

  /// A label for the reader, not a connection.
  static const documentsProvider = 'user.documents.provider';

  /// How the library groups the entry.
  static const documentsCategory = 'user.documents.category';

  /// Enforced by the server, not hidden in the list.
  static const documentsRole = 'user.documents.role';

  // ── profile · personal settings ────────────────────────────────────
  /// Your number in the member directory.
  static const profileWhatsapp = 'user.profile.settings.whatsapp';

  /// One line beside your name; yours alone to set.
  static const profileStatus = 'user.profile.settings.status';

  /// Which half of the day a booking assumes.
  static const profileDefaultPeriod = 'user.profile.settings.default-period';

  /// What a document naming you as the buyer prints.
  static const profilePersonalInfo = 'user.profile.settings.personal-info';

  /// The free-text address on your invoices.
  static const profileAddress = 'user.profile.settings.address';

  /// What decides a cross-border reverse charge.
  static const profileVatId = 'user.profile.settings.vat-id';

  /// Terms negotiated for you specifically.
  static const profilePaymentTerms = 'user.profile.settings.payment-terms';

  /// Brings back every dismissed hint.
  static const profileRestoreHints = 'user.profile.settings.restore-hints';

  /// The badge, stored only as a hash.
  static const profileBadge = 'user.profile.settings.badge';

  /// The second factor beside the badge.
  static const profileBadgePin = 'user.profile.settings.badge-pin';

  /// The app's language on this device.
  static const profileLanguage = 'user.profile.settings.language';

  /// Light, dark or the signature blend, per device.
  static const profileTheme = 'user.profile.settings.theme';

  /// Bottom bar or side rail.
  static const profileNavigation = 'user.profile.settings.navigation';

  /// Plausible names and amounts, display only.

  /// The front lens, for a wall tablet.
  static const profileFrontCamera = 'user.profile.settings.front-camera';

  // ── workspace · settings and exports ───────────────────────────────
  /// Where the organisation is established.
  static const workspaceCountry = 'user.workspace.settings.country';

  /// The currency, and the zone the space's own clock runs on.
  static const workspaceCurrencyTimezone =
      'user.workspace.settings.currency-timezone';

  /// The language the space speaks by default.
  static const workspaceLanguage = 'user.workspace.settings.language';

  /// #4006 — the organisation this business is a house of.
  static const organisation = 'user.workspace.settings.organisation';

  /// The paper the space's documents are printed on (#3852).
  static const workspacePaper = 'user.workspace.settings.paper';
  static const settingsUnits = 'user.workspace.settings.units';

  /// #4466 — Settings › Devices: a till board connected by its QR code or its typed code.
  static const settingsDevices = 'user.workspace.settings.devices';
  /// #4485 — the Master data page and its groups.
  static const masterData = 'user.workspace.settings.master-data'; static const settingsPrivacyRecords = 'user.workspace.settings.privacy-records'; // #4534
  static const masterDataMeasures = 'user.workspace.master-data.measures';
  static const masterDataCatalogue = 'user.workspace.master-data.catalogue';
  static const masterDataPlaces = 'user.workspace.master-data.places';
  static const masterDataPartners = 'user.workspace.master-data.partners';
  static const masterDataOrganisation = 'user.workspace.master-data.organisation';

  /// #3630 -- the rooms sessions are given in, the practitioners, their hours, and a service offered as a session.
  static const sessionRooms = 'user.sessions.rooms';
  static const sessionPractitioners = 'user.sessions.practitioners';
  static const sessionBooking = 'user.sessions.booking'; // #3632
  static const businessesSummary = 'user.businesses.summary'; // #4621
  static const sessionPractitionerHours = 'user.sessions.practitioners.hours';
  static const sessionProducts = 'user.sessions.products'; // #3633
  static const sessionHoldings = 'user.sessions.held'; // #3633
  static const sessionRoster = 'user.sessions.roster'; // #3635
  static const serviceSession = 'user.money.services.session';
  /// #3631 -- the timetable of the weekly classes.
  static const sessionTimetable = 'user.sessions.timetable';

  /// The free-text address a paper document prints.
  static const workspaceAddress = 'user.workspace.settings.address';

  /// The group a notice can be posted to.
  static const workspaceWhatsappGroup =
      'user.workspace.settings.whatsapp-group';

  /// The text an invitation carries, per language.
  static const workspaceInvitationMessage =
      'user.workspace.settings.invitation-message';

  /// The words this space uses for the product's own terms.
  static const workspaceWording = 'user.workspace.settings.wording';

  /// The colour this space gives the app.
  static const workspaceColours = 'user.workspace.settings.colours';

  /// How much background shows through a desk on the plan.
  static const workspaceDeskTransparency =
      'user.workspace.settings.desk-transparency';

  /// The whole space as one file, and what is never in it.
  static const exportSpaceXml = 'user.workspace.export.space-xml';

  /// Applying that file here, and what an existing booking refuses.
  static const exportSpaceImport = 'user.workspace.export.space-import';

  /// Every parameter as a readable document.
  static const exportConfigPdf = 'user.workspace.export.config-pdf';

  /// The space itself as a document.
  static const exportWorkspaceReport =
      'user.workspace.export.workspace-report';

  /// One printable QR per place.
  static const exportSpaceQr = 'user.workspace.export.space-qr';

  /// The operational data as a spreadsheet.
  static const exportExcel = 'user.workspace.export.excel';

  // ── money · scheduled expenses ─────────────────────────────────────
  /// A cost that comes back, raised on its own due days.
  static const expenseSchedule = 'user.money.expenses.schedule';

  // ── money · services ───────────────────────────────────────────────
  /// Anything sold that is not a seat.
  static const serviceOverview = 'user.money.services.overview';

  // ── money · electronic invoicing ───────────────────────────────────
  /// Where a structured invoice goes, and with which credentials.
  static const einvoiceOverview = 'user.money.einvoice.overview';

  /// Sending an issued invoice, and settling a send whose outcome is unknown.
  static const einvoiceSend = 'user.money.einvoice.send';

  /// The address the document is posted to.
  static const einvoiceEndpoint = 'user.money.einvoice.endpoint';

  /// The secret, never shown again once saved.
  static const einvoiceToken = 'user.money.einvoice.token';

  /// The HTTP header the token travels in.
  static const einvoiceAuthHeader = 'user.money.einvoice.auth-header';

  /// The multipart field name the document is uploaded under.
  static const einvoiceFileField = 'user.money.einvoice.file-field';

  /// The platform's acceptance environment.
  static const einvoiceUat = 'user.money.einvoice.uat';

  /// The endpoint a development workspace uses, which reaches no state.
  static const einvoiceDev = 'user.money.einvoice.dev';

  /// Deploying between the two sides of a space.
  static const advancedDeploy = 'user.advanced.deploy';

  /// The trace, the developer screen and what to do when something fails.
  static const advancedTroubleshooting = 'user.advanced.troubleshooting';

  /// The accountant exports and what each format may claim.
  static const invoicingAccountingExport = 'user.invoicing.accounting-export';
  static const invoicingAccountingState = 'user.invoicing.accounting-state';
  /// Every anchor the app points at — the lint's left-hand side. The list
  /// lives in help_anchor_index.dart (#3527), so this file holds the
  /// anchors and their meaning only.
  static const all = helpAnchorIndex;

  /// The screenshot that documents [anchor], by the naming rule.
  static String imageFor(String anchor) => '${anchor.replaceAll('.', '-')}.jpg';
}
