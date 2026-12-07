// SPDX-License-Identifier: AGPL-3.0-or-later
import 'workspace_feature.dart';

// #2386, #4408 — the feature registry in display order, last of three: a new flag ends this map; a stock flag goes in the stock one.
const Map<WorkspaceFeature, FeatureManifestEntry> lateFeatureManifest = {
  // #1277 — the words themselves, so `everywhere`: the legend, the shell
  // destinations and the booking sheet all read them. Off by default —
  // a space that never renames anything is not shown the control, and
  // with no overrides every screen renders exactly as before.
  WorkspaceFeature.workspaceVocabulary: FeatureManifestEntry(
    feature: WorkspaceFeature.workspaceVocabulary,
    surface: FeatureSurface.everywhere,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #1279 — selling prepaid half-days is an offer a workspace makes on
  // purpose, and it bills through the invoices: Platform, off.
  WorkspaceFeature.carnets: FeatureManifestEntry(
    feature: WorkspaceFeature.carnets,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    defaultOn: false,
    requires: WorkspaceFeature.invoicing,
  ),
  // #1289 — colours are a statement a workspace makes on purpose; the
  // product's own palette is the default and needs no switch: Platform,
  // off. Everywhere, because the theme is the whole app.
  WorkspaceFeature.publicListings: FeatureManifestEntry(
    feature: WorkspaceFeature.publicListings,
    surface: FeatureSurface.settings,
    tier: FeatureTier.core,
    defaultOn: false,
  ),
  WorkspaceFeature.workspaceBranding: FeatureManifestEntry(
    feature: WorkspaceFeature.workspaceBranding,
    surface: FeatureSurface.everywhere,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #1287 — a space with four roles is the product's answer and needs no
  // switch; a bureau with a trésorier asks for this one. Platform, off,
  // and it requires nothing: custom roles are additive, so they work on
  // top of whatever the space already has.
  WorkspaceFeature.customRoles: FeatureManifestEntry(
    feature: WorkspaceFeature.customRoles,
    surface: FeatureSurface.settings,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #1288 — it requires nothing: a space with no questions defined
  // renders the identity form it always rendered, and the flag only
  // decides whether the section can exist at all.
  WorkspaceFeature.customFields: FeatureManifestEntry(
    feature: WorkspaceFeature.customFields,
    surface: FeatureSurface.settings,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #1247 — `requires` is deliberately empty. Each row's own capability
  // already gates its data, and a surface that needs every feature
  // switched on to be useful is the wrong surface: a space with only
  // membership still has join requests to answer.
  WorkspaceFeature.decisionSurface: FeatureManifestEntry(
    feature: WorkspaceFeature.decisionSurface,
    surface: FeatureSurface.settings,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #1514 — `requires` is deliberately empty and the surface is
  // `everywhere`: the substitution happens at the data seam, so it
  // reaches every screen that shows a person at once, and there is no
  // parent feature whose absence would make it meaningless. A space
  // with nothing but a floor plan still has members to protect.
  WorkspaceFeature.recordingPrivacy: FeatureManifestEntry(
    feature: WorkspaceFeature.recordingPrivacy,
    surface: FeatureSurface.everywhere,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #1598 — `requires` is deliberately empty: the gear it renames is
  // unconditional, so there is no parent whose absence would make the
  // choice meaningless. Settings, because Settings is what it renames.
  WorkspaceFeature.memberAccountMenu: FeatureManifestEntry(
    feature: WorkspaceFeature.memberAccountMenu,
    surface: FeatureSurface.settings,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #1607 — `requires` is deliberately empty: availability of the MCP
  // interface depends on no other functionality, and what a connected
  // assistant may DO is decided per call by the feature and permission
  // it touches, never by this flag. Settings, because the owner's
  // grant configuration is a setting.
  WorkspaceFeature.mcpAccess: FeatureManifestEntry(
    feature: WorkspaceFeature.mcpAccess,
    surface: FeatureSurface.settings,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #1643 — `requires` is empty on purpose: the file is built from the
  // reservation the member already sees, on every surface that opens
  // the detail sheet, so no tab or hub is its prerequisite. Reserve,
  // because that is where a booking is looked at.
  WorkspaceFeature.calendarFileExport: FeatureManifestEntry(
    feature: WorkspaceFeature.calendarFileExport,
    surface: FeatureSurface.reserve,
    tier: FeatureTier.core,
  ),
  // #1654 — `requires` is empty on purpose: the card suggests only what
  // the features already on support, so no tab is its prerequisite.
  // Reserve, because that is where a newly joined member lands.
  WorkspaceFeature.memberGettingStarted: FeatureManifestEntry(
    feature: WorkspaceFeature.memberGettingStarted,
    surface: FeatureSurface.reserve,
    tier: FeatureTier.core,
  ),
  // #2185 — favourites and ratings need no other feature: they decorate
  // the places the Reserve hub already shows.
  WorkspaceFeature.placeFeedback: FeatureManifestEntry(
    feature: WorkspaceFeature.placeFeedback,
    requires: WorkspaceFeature.placeBooking,
    surface: FeatureSurface.reserve,
    tier: FeatureTier.core,
  ),
  // #1824 — an inquiry needs a published page to be asked from, and the
  // server refuses one without it; the flag carries no `requires`, because
  // publicListings is off by default and a default-on child of a
  // default-off parent is a contradiction every builtin template would
  // inherit. The hosts it reaches are named before writing.
  WorkspaceFeature.spaceInquiries: FeatureManifestEntry(
    feature: WorkspaceFeature.spaceInquiries,
    surface: FeatureSurface.messages,
    tier: FeatureTier.core,
  ),
  // #1824 — forwarding and the capture guard are parts of the messenger.
  WorkspaceFeature.messageForwarding: FeatureManifestEntry(
    feature: WorkspaceFeature.messageForwarding,
    surface: FeatureSurface.messages,
    tier: FeatureTier.core,
    requires: WorkspaceFeature.memberNotifications,
  ),
  WorkspaceFeature.captureProtection: FeatureManifestEntry(
    feature: WorkspaceFeature.captureProtection,
    surface: FeatureSurface.messages,
    tier: FeatureTier.core,
    requires: WorkspaceFeature.memberNotifications,
  ),
  // #2051 — closure days written from an open-data list change what a
  // subscription includes, like publicHolidays: asked for, Platform, off.
  WorkspaceFeature.holidayImport: FeatureManifestEntry(
    feature: WorkspaceFeature.holidayImport,
    surface: FeatureSurface.settings,
    tier: FeatureTier.platform,
    defaultOn: false,
    requires: WorkspaceFeature.publicHolidays,
  ),
  // #1918 — a management figure, asked for: Platform, off.
  WorkspaceFeature.capacityKpi: FeatureManifestEntry(
    feature: WorkspaceFeature.capacityKpi,
    requires: WorkspaceFeature.placeBooking,
    surface: FeatureSurface.settings,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #1869 — who keeps the official books is a finance decision nobody
  // makes by default: asked for, Platform, off.
  WorkspaceFeature.accountingBook: FeatureManifestEntry(
    feature: WorkspaceFeature.accountingBook,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    defaultOn: false,
    requires: WorkspaceFeature.invoicing,
  ),
  // #2085 — the place a role is given, and what it gives. Off, the
  // member page keeps its single "Administrator" row.
  WorkspaceFeature.roleAssignment: FeatureManifestEntry(
    feature: WorkspaceFeature.roleAssignment,
    surface: FeatureSurface.members,
    tier: FeatureTier.core,
    requires: WorkspaceFeature.roleManagement,
  ),
  // #1865 — recording a task is something a space offers its people
  // deliberately: asked for, Platform, off.
  WorkspaceFeature.taskRecorder: FeatureManifestEntry(
    feature: WorkspaceFeature.taskRecorder,
    surface: FeatureSurface.everywhere,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #1835 — admitting guests is a decision a space takes, not a default
  // that follows from being a space: Core, off, no parent (a visit needs
  // no published page; the server refuses what it cannot host).
  WorkspaceFeature.guestParticipation: FeatureManifestEntry(
    feature: WorkspaceFeature.guestParticipation,
    requires: WorkspaceFeature.placeBooking,
    surface: FeatureSurface.members,
    tier: FeatureTier.core,
    defaultOn: false,
  ),
  // #2216 — a mention is part of a message: nothing without the messenger.
  WorkspaceFeature.messageMentions: FeatureManifestEntry(
    feature: WorkspaceFeature.messageMentions,
    surface: FeatureSurface.messages,
    tier: FeatureTier.core,
    requires: WorkspaceFeature.memberNotifications,
  ),
  // #2354 — a classification is VAT configuration: under VAT management.
  WorkspaceFeature.supplyClassification: FeatureManifestEntry(
    feature: WorkspaceFeature.supplyClassification,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.vatManagement,
  ),
  // #2354 — evidence for the reverse charge a general service allows.
  WorkspaceFeature.viesVerification: FeatureManifestEntry(
    feature: WorkspaceFeature.viesVerification,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.supplyClassification,
  ),
  // #2354 — a list filed beside the VAT return: under the declarations.
  WorkspaceFeature.recapitulativeStatement: FeatureManifestEntry(
    feature: WorkspaceFeature.recapitulativeStatement,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.vatDeclarations,
    // #2454 — the EC Sales List is an EU obligation: a seller outside the
    // Union files none (evidence: place_of_supply.dart, 0405).
    availableIn: {featureCountriesEu},
  ),
  // #2357 — deductible VAT only matters to a space that files returns.
  WorkspaceFeature.inputVat: FeatureManifestEntry(
    feature: WorkspaceFeature.inputVat,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.vatDeclarations,
  ),
  // #2484 — the settings editor; the stored values apply whether or not it shows.
  WorkspaceFeature.configurableSettings: FeatureManifestEntry(
    feature: WorkspaceFeature.configurableSettings,
    surface: FeatureSurface.settings,
    tier: FeatureTier.platform,
  ),
  // #2362 — sales tax is an invoicing mode of a seller in the United States.
  WorkspaceFeature.salesTax: FeatureManifestEntry(
    feature: WorkspaceFeature.salesTax,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.invoicing,
  ),
  // #2631 — a meeting room is a bookable resource of the plan with its own slot.
  WorkspaceFeature.meetingRooms: FeatureManifestEntry(
    feature: WorkspaceFeature.meetingRooms,
    requires: WorkspaceFeature.placeBooking,
    surface: FeatureSurface.reserve,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #2631 — a parking area holds slots booked per day.
  WorkspaceFeature.parking: FeatureManifestEntry(
    feature: WorkspaceFeature.parking,
    requires: WorkspaceFeature.placeBooking,
    surface: FeatureSurface.reserve,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #2504 — WebMCP tools of the web app; the MCP interface must be open.
  WorkspaceFeature.webMcp: FeatureManifestEntry(
    feature: WorkspaceFeature.webMcp,
    surface: FeatureSurface.settings,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.mcpAccess,
    defaultOn: false,
  ),
  // #2573 — the purchase document: supplier bills captured beside the
  // member receipts the expense flow already files.
  WorkspaceFeature.purchases: FeatureManifestEntry(
    feature: WorkspaceFeature.purchases,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.moneyTab,
    defaultOn: false,
  ),
  // #2569 — the lease the space holds as tenant: its rent terms generate the
  // scheduled expenses.
  WorkspaceFeature.premisesLease: FeatureManifestEntry(
    feature: WorkspaceFeature.premisesLease,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.scheduledExpenses,
    defaultOn: false,
  ),
  // #2576 — the equipment the space buys: acquisitions kept apart from
  // day-to-day purchases, each reviewed for its accounting treatment.
  WorkspaceFeature.assetRegister: FeatureManifestEntry(
    feature: WorkspaceFeature.assetRegister,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.purchases,
    defaultOn: false,
  ),
  // #2568 — a room the space rents from a lessor, bookable inside its window
  // by the audience the owner chose.
  WorkspaceFeature.externalRooms: FeatureManifestEntry(
    feature: WorkspaceFeature.externalRooms,
    surface: FeatureSurface.reserve,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.levelBooking,
    defaultOn: false,
  ),
  // #2365 — a closed book period refuses voids and matches dated inside it,
  // and every accounting export is logged.
  WorkspaceFeature.accountingPeriods: FeatureManifestEntry(
    feature: WorkspaceFeature.accountingPeriods,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.accountingBook,
    defaultOn: false,
  ),
  // #2579 — authoring analytical reports is cross-cutting (capacity, people,
  // finance): a root on purpose, never a child of a finance feature.
  WorkspaceFeature.biReportDesigner: FeatureManifestEntry(
    feature: WorkspaceFeature.biReportDesigner,
    surface: FeatureSurface.reports,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #2582 — the purchase side of the figures: what is owed, to reimburse,
  // to review and paid out. A purchases feature, never a BI root.
  WorkspaceFeature.purchaseAnalytics: FeatureManifestEntry(
    feature: WorkspaceFeature.purchaseAnalytics,
    surface: FeatureSurface.reports,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.purchases,
    defaultOn: false,
  ),
  // #2583 — the workspace overview: what needs the person and the figures
  // they may read, on one page. A root; asked for, never assumed.
  WorkspaceFeature.workspaceOverview: FeatureManifestEntry(
    feature: WorkspaceFeature.workspaceOverview,
    surface: FeatureSurface.reports,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // #2869 (ADR 0047 §7) — the setup guide: one task list from creation to
  // go-live at the completeness the owner chooses. Core and on: off, the
  // settings cards and the get-started line stay exactly as they were.
  WorkspaceFeature.setupGuide: FeatureManifestEntry(
    feature: WorkspaceFeature.setupGuide,
    surface: FeatureSurface.settings,
    tier: FeatureTier.core,
  ),
  // The workspace's data as a readable PDF: the workbook's rows on paper.
  // A read-only convenience beside the export it reads, so on by default.
  WorkspaceFeature.dataReport: FeatureManifestEntry(
    feature: WorkspaceFeature.dataReport,
    surface: FeatureSurface.settings,
    tier: FeatureTier.core,
    requires: WorkspaceFeature.dataExport,
  ),
  // Me as five route-owned destinations (Overview, My spaces, Discover,
  // Messages, My data) in the personal layer's own tokens. The person's own
  // layer is the installation's decision, read from the feature set the
  // installation serves: a root of its own, asked for, never assumed. Off,
  // Me keeps its four-tab shell and its `/me?tab=` addresses exactly.
  WorkspaceFeature.personalShell: FeatureManifestEntry(
    feature: WorkspaceFeature.personalShell,
    surface: FeatureSurface.everywhere,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // A supplier's bill in another currency than the space's: the rate is
  // recorded with the document, and the books read the space's currency.
  WorkspaceFeature.foreignCurrencyPurchases: FeatureManifestEntry(
    feature: WorkspaceFeature.foreignCurrencyPurchases,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.purchases,
    defaultOn: false,
  ),
  // The systems the books are handed to: a connection per issuer and
  // target, what each key is called there, and every file and delivery
  // that carried a document. Asked for, beside the books it hands out.
  WorkspaceFeature.accountingConnectors: FeatureManifestEntry(
    feature: WorkspaceFeature.accountingConnectors,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.accountingBook,
    defaultOn: false,
  ),
  // The bank's own statements read into the space: each movement once,
  // matched to an invoice by the reference the payer typed and confirmed
  // by a person, or kept in a work list. Asked for: it needs the space's
  // bank files and someone who reconciles them.
  WorkspaceFeature.bankImport: FeatureManifestEntry(
    feature: WorkspaceFeature.bankImport,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.invoicing,
    defaultOn: false,
  ),
  // #3074 — the owner draws the real room on the plan: walls, doors,
  // windows, pillars, tables, couches, WC and kitchen. OFF hides the
  // Shapes tool; the symbols already drawn keep painting.
  WorkspaceFeature.planDecor: FeatureManifestEntry(
    feature: WorkspaceFeature.planDecor,
    requires: WorkspaceFeature.placeBooking,
    surface: FeatureSurface.reserve,
    tier: FeatureTier.core,
  ),
  // #2470 — the prepared UK VAT return goes to HMRC from the app, through
  // the MTD VAT API, and HMRC's receipt is kept on the return. Asked for: it
  // needs the installation's HMRC application and a connected VRN.
  WorkspaceFeature.mtdSubmission: FeatureManifestEntry(
    feature: WorkspaceFeature.mtdSubmission,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.vatDeclarations,
    defaultOn: false,
    // #3300 — HMRC's MTD VAT API serves UK VAT registrations only.
    availableIn: {'GB'},
  ),
  // #3307 — the space orders from its suppliers: a numbered order with its
  // lines and delivery date, printed or sent, and what arrived of it. Asked
  // for, beside the purchases it precedes.
  WorkspaceFeature.purchaseOrders: FeatureManifestEntry(
    feature: WorkspaceFeature.purchaseOrders,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.purchases,
    defaultOn: false,
  ),
  // #3308 — a pass sold at the desk to a guest who is not a member: its
  // booking, its charge and its invoice. Asked for, under invoicing.
  WorkspaceFeature.guestPasses: FeatureManifestEntry(
    feature: WorkspaceFeature.guestPasses,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.invoicing,
    defaultOn: false,
  ),
  // #3550 — the business has places people book: seats, desks, rooms, a
  // floor plan. Every place-specific flag sits under it, so a business
  // without places (a studio, a practice, a salon) never meets a seat. Core
  // and on: every existing workspace keeps its places.
  WorkspaceFeature.placeBooking: FeatureManifestEntry(
    feature: WorkspaceFeature.placeBooking,
    surface: FeatureSurface.reserve,
    tier: FeatureTier.core,
  ),
  // #4690 — an office or a level of the business rented out to a billing customer, as a booking priced by the
  // place's rental fees. Under the places; the rental also needs the billing customers, which the command and the
  // app check themselves (one parent per flag). Asked for.
  WorkspaceFeature.spaceRental: FeatureManifestEntry(
    feature: WorkspaceFeature.spaceRental,
    surface: FeatureSurface.reserve,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.placeBooking,
    defaultOn: false,
    since: 1108,
  ),
  // #3673 — a payment reminder sent by e-mail too, from the server, with the
  // business's own sender: a third channel beside the feed and the push.
  // Asked for, under dunning.
  WorkspaceFeature.reminderEmail: FeatureManifestEntry(
    feature: WorkspaceFeature.reminderEmail,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.dunning,
    defaultOn: false,
  ),
  // #3673 — an issued invoice sent by e-mail from the server, with the
  // business's own sender: the document the customer reads, in their
  // language. Asked for, under invoicing.
  WorkspaceFeature.invoiceEmail: FeatureManifestEntry(
    feature: WorkspaceFeature.invoiceEmail,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.invoicing,
    defaultOn: false,
  ),
  // #4165 — a standalone customer invoice, drafted and issued without a
  // member-month. Asked for, under invoicing.
  WorkspaceFeature.standaloneInvoicing: FeatureManifestEntry(
    feature: WorkspaceFeature.standaloneInvoicing,
    surface: FeatureSurface.money,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.invoicing,
    defaultOn: false,
  ),
  // #3675 — the devices a business enrolled as kiosks, and badge sign-in
  // limited to them. On by default, so a new business that turns badge
  // sign-in on has the setting's default (enrolled kiosks only) in force.
  // Under kioskMode, not badgeSignIn: a default-on child of a default-off
  // parent contradicts every builtin template. It matters only where badge
  // sign-in is on, which badge_auth_verify asks itself. Turning it off is
  // an owner's choice: badge sign-in then works from any device.
  WorkspaceFeature.kioskEnrolment: FeatureManifestEntry(
    feature: WorkspaceFeature.kioskEnrolment,
    surface: FeatureSurface.kiosk,
    tier: FeatureTier.platform,
    requires: WorkspaceFeature.kioskMode,
  ),
  // #3610 — search and the app's keys: a page, an action or a record
  // found from anywhere, among what the person may open. On by default.
  WorkspaceFeature.quickSearch: FeatureManifestEntry(
    feature: WorkspaceFeature.quickSearch,
    surface: FeatureSurface.everywhere,
    tier: FeatureTier.core,
  ),
};
