// SPDX-License-Identifier: AGPL-3.0-or-later

import 'help_anchor_index.dart';

export 'help_anchors_availability.dart';
export 'help_anchors_money.dart';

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

  /// The move of a business to another server: what its owner does.
  static const workspaceMove = 'user.workspace.settings.move';

  /// The date and time of a test business.
  static const workspaceClock = 'user.workspace.settings.clock';

  /// Where a business is that has moved to another server.
  static const workspaceMoved = 'user.workspace.moved';

  /// What the owner decides about the records that stayed on the old server.
  static const workspaceOldRecords = 'user.workspace.old-records';

  /// Confirming on the new server with the code of the old one.
  static const memberBefore = 'user.workspace.member-before';

  /// What an error report carries and where it goes (#4416).
  static const privacyErrorReports = 'user.privacy.error-reports';

  /// The error reports the installation's operator reads (#4416).
  static const advancedErrorReports = 'user.advanced.error-reports';
  static const advancedDiagnostics = 'user.advanced.diagnostics'; // #4731

  /// The jobs of the installation: what each state means and what its operator does about it.
  static const advancedJobs = 'user.advanced.jobs';

  /// Letting everybody look around in made-up businesses: the file, showing one, and why one stays closed.
  static const advancedVisitors = 'user.advanced.visitors';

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

  /// What a form says when the person or company is here already, and what its two buttons do.
  static const membersAlreadyHere = 'user.members.already-here';

  /// What one person is to the business: the roles on their page, how one is added and what stays when one ends.
  static const membersRolesHere = 'user.members.roles-here';

  /// How two records of one person or company are joined, what moves, what is refused, and how they are separated again.
  static const membersTwoRecords = 'user.members.two-records';

  /// What ends with a membership, what stays, and whether the person stays a customer.
  static const membersLeaving = 'user.members.leaving';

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

  /// #4466 — Settings › Devices: a board on this computer's cable installed from the app.
  static const settingsDevicesInstall = 'user.workspace.settings.devices-install';
  /// #4485 — the Master data page and its groups.
  static const masterData = 'user.workspace.settings.master-data';
  static const settingsPrivacyRecords = 'user.workspace.settings.privacy-records'; // #4534
  static const masterDataMeasures = 'user.workspace.master-data.measures';
  static const masterDataCatalogue = 'user.workspace.master-data.catalogue';
  static const masterDataPlaces = 'user.workspace.master-data.places';
  static const masterDataPartners = 'user.workspace.master-data.partners';
  static const masterDataOrganisation = 'user.workspace.master-data.organisation';

  /// #3630 -- the rooms sessions are given in, the practitioners, their hours, and a service offered as a session.
  static const sessionRooms = 'user.sessions.rooms';
  static const spacePlacePage = 'user.space.place-page';
  static const spaceSiteFigures = 'user.space.site-figures';
  static const sessionPractitioners = 'user.sessions.practitioners';
  static const sessionBooking = 'user.sessions.booking'; // #3632
  static const businessesSummary = 'user.businesses.summary'; // #4621
  static const sessionPractitionerHours = 'user.sessions.practitioners.hours';
  static const sessionPractitionerEngagements = 'user.sessions.practitioners.engagements'; // #4352
  static const sessionEngagementsWaiting = 'user.sessions.practitioners.waiting';
  static const sessionProducts = 'user.sessions.products'; // #3633
  static const sessionHoldings = 'user.sessions.held'; // #3633
  static const passWithdrawal = 'user.sessions.withdrawal';
  static const sessionNotices = 'user.sessions.notices'; // #3639
  static const sessionAppointments = 'user.sessions.appointments'; // #3637
  static const clientRecords = 'user.members.client-records'; // #4182
  static const clientRecordDisposal = 'user.members.client-record-disposal';
  static const employment = 'user.members.employment';
  static const sessionRoster = 'user.sessions.roster'; // #3635
  /// Reserving a room, on the day page and in the planner.
  static const sessionRoomReserve = 'user.sessions.reserve-room';
  /// What a room hired for a practitioner's own clients costs, and who is invoiced.
  static const sessionRoomHire = 'user.sessions.room-hire';
  /// A class joined on request: asking to join it, and the staff's accepting or declining.
  static const sessionRequests = 'user.sessions.requests';
  static const sessionRequestsDecide = 'user.sessions.requests.decide';
  static const sessionBookForClient = 'user.sessions.book-for-client'; // #4356
  /// The studio's customers table.
  static const sessionCustomers = 'user.sessions.customers';
  static const workspaceOverview = 'user.start.workspace-overview';
  /// What a freelance teacher earns, and the statement of a month.
  static const sessionFees = 'user.sessions.fees';
  /// A freelance teacher's own confirmed statements.
  static const mySessionFees = 'user.sessions.my-fees';
  /// Time away: asked for, reported, and the sessions it touches.
  static const absences = 'user.sessions.absences';
  static const serviceSession = 'user.money.services.session';
  /// #3631 -- the timetable of the weekly classes.
  static const sessionTimetable = 'user.sessions.timetable';
  /// A course put on the timetable: its title, its number of sessions and its price.
  static const sessionTimetableCourse = 'user.sessions.timetable.course';
  /// Who leads a class, on the timetable and on one date, and how many places that date has.
  static const sessionTimetableLeaders = 'user.sessions.timetable.leaders';
  /// A course booked whole by the person who comes.
  static const sessionCourse = 'user.sessions.course';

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

  /// The library: what comes with the app, what others offer and what was saved here.
  static const exportLibrary = 'user.workspace.export.library';

  /// Whom a configuration is shared with, who reads it there, and taking it back.
  static const exportLibraryShare = 'user.workspace.export.library-share';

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

  /// Connecting the French platform and receiving suppliers' invoices through it.
  static const einvoiceReceive = 'user.money.einvoice.receive';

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
  /// What needs you: the list of the work waiting for the person.
  static const collaborateAttention = 'user.collaborate.attention';

  /// Every anchor the app points at — the lint's left-hand side. The list
  /// lives in help_anchor_index.dart (#3527), so this file holds the
  /// anchors and their meaning only.
  static const all = helpAnchorIndex;

  /// The screenshot that documents [anchor], by the naming rule.
  static String imageFor(String anchor) => '${anchor.replaceAll('.', '-')}.jpg';
}
