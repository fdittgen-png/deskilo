// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2519 — why a PLATFORM feature ("asked for, never assumed") still starts
// ON in the registry.
//
// A platform entry with `defaultOn: true` is the registry's exception to
// its own tier. Normal workspace creation stores platform features off,
// except environmentPairs when creating a twin. Registry defaults feed
// the Demo fake, server choice, personal shell and workspace loading or
// no-workspace fallbacks (#2566). docs/AGENT_RULES.md allows it for a feature
// that is neither risky
// nor in need of owner setup, and the epic asks that the reason be written
// down. Each entry here is that reason in one sentence, taken from what the
// feature's own code or issue states: what OFF does (so that starting on
// costs nothing to undo), or the fact the manifest itself proves.
//
// Developer documentation, not user text. `platform_default_reason_test.dart`
// counts the platform default-on entries WITHOUT a reason and lets that
// count only fall: a new platform default-on entry has to come with its
// reason (or raise the count and be refused), and a reason is never invented
// for the sake of the count — an entry nobody can state a reason for stays
// counted.
import 'workspace_feature.dart';

/// The stated reasons, by feature. Only platform entries with `defaultOn:
/// true` may appear here; the test refuses any other, and an empty text.
const Map<WorkspaceFeature, String> platformDefaultReasons = {
  WorkspaceFeature.expenseRepartition:
      'A configured space can preview a shared expense distribution; '
      'validation precedes charges or credits (#828).',
  WorkspaceFeature.invoiceSettlement:
      'A configured space can explicitly consolidate open invoices while '
      'preserving their source and settlement lineage (#804).',
  WorkspaceFeature.priceNegotiations:
      'A configured space can propose individual terms; access is limited '
      'and a proposal goes through validation (#739).',
  WorkspaceFeature.scheduledExpenses:
      'A configured space can schedule expenses with validation; each '
      'occurrence is presented for confirmation (#767).',
  WorkspaceFeature.expenseCategories:
      'Off, the business keeps the categories it began with and the Master data page offers no editor for them; the pickers read the '
      'list either way (#4512).',
  WorkspaceFeature.supplierContacts:
      'Off, a supplier keeps its one contact text and an order types its recipient as before; no stored contact or default is read '
      '(#4518).',
  WorkspaceFeature.supplyExpenses:
      'A configured space can explicitly submit a supply expense; its '
      'validation reimburses the buyer and restocks a service (#731).',
  WorkspaceFeature.planMemberPhotos:
      'A configured space can show occupants’ profile photos on its '
      'reserve map; ordinary creation leaves the feature off (#620).',
  WorkspaceFeature.nfcSeatTags:
      'Seat tags need an explicitly assigned UID; NFC scanning is offered '
      'only on a capable device (#604).',
  WorkspaceFeature.qrBadges:
      'An authorised user explicitly issues a badge under the kiosk; camera '
      'scanning requires a supported device (#604).',
  WorkspaceFeature.invoiceAddressWindow:
      'Off disables window positioning; on uses the country side unless '
      'the owner chooses another, so invoices fit the envelope (#868).',
  WorkspaceFeature.managedProfiles:
      'Off hides the admin creation action; on creates nothing until an '
      'admin explicitly creates a managed profile (#887).',
  WorkspaceFeature.memberPaymentTerms:
      'Off hides the terms card; on changes no terms until an authorised '
      'request is validated, and absent overrides inherit workspace terms '
      '(#881).',
  WorkspaceFeature.paymentTermProfiles:
      'Off, an invoice is due after the days of the dunning settings and a bill after its supplier\'s days, as before; no profile '
      'is read or offered (#4522).',
  WorkspaceFeature.serviceCategories:
      'Off, the business keeps the categories its services hold and the Master data page offers no editor for them; the service editor '
      'and the services page read the list either way (#4529).',
  WorkspaceFeature.accountingExportProfiles:
      'Off, the DATEV export asks for the consultant and client numbers and the account structure on every run, as before; no profile is read or '
      'offered (#4532).',
  WorkspaceFeature.memberReports:
      'Off hides member report actions; on offers agreement and payments '
      'documents for a person to generate on request (#494).',
  WorkspaceFeature.reportTexts:
      'Off hides the text editor; on changes no text until the owner adds '
      'it, and absent language variants fall back to the default (#880).',
  WorkspaceFeature.vatReport:
      'Off hides the period PDF and CSV actions; on offers these exports '
      'on request and does not file the return (#878).',
  WorkspaceFeature.coOwner:
      'The owner explicitly appoints a successor; the server succession '
      'safeguard remains on even when this appointment UI is off (#341).',
  WorkspaceFeature.kioskMode:
      'The owner explicitly designates a kiosk account; enabling the '
      'feature does not configure a device (#341).',
  WorkspaceFeature.kioskEnrolment:
      'Badge sign-in works only on the devices a business enrolled as '
      'kiosks unless it allows any device; a business that already issued '
      'badges keeps any device until its owner switches, and turning this '
      'off lets badge sign-in work from any device (#3675).',
  WorkspaceFeature.nfcBadges:
      'Under the kiosk, authorised registration is explicit and NFC '
      'tapping needs a capable device (#341).',
  WorkspaceFeature.usageRecords:
      'Off hides the usage face records; on exposes the billing trail, '
      'while a correction still requires a request and validation (#833).',
  WorkspaceFeature.letterStandard:
      'Off leaves the existing bands or design; on supplies a standard '
      'window-envelope layout to an undesigned person-facing kind (#874).',
  WorkspaceFeature.vatDeclarations:
      'Off hides declaration entry points; on offers a registered workspace '
      'period preparation, while filing is a separate action (#534).',
  WorkspaceFeature.usageReport:
      'Off hides the consumption report action; on offers a generated '
      'report when usage records and member reports are enabled (#873).',
  WorkspaceFeature.dataAccessLog:
      'Off hides the row; the server-written log is still written, because '
      'the record is not optional (#719).',
  WorkspaceFeature.configurableSettings:
      'The stored values apply whether or not the editor shows (#2484).',
  WorkspaceFeature.vatManagement:
      'Off hides the configuration surfaces only: a VAT-registered '
      'workspace keeps taxing at its stored or default rates, because the '
      'legal arithmetic is never toggleable (#544).',
  WorkspaceFeature.dunning:
      'Off keeps the manual per-invoice reminder untouched (#472, #502).',
  WorkspaceFeature.demoMode:
      'Off hides the switch and nothing is invented (#970).',
  WorkspaceFeature.instanceWizard:
      'Off leaves the manual how-to alone (#977).',
  WorkspaceFeature.environmentPairs:
      'Off leaves two unrelated entries, as before (#987).',
  WorkspaceFeature.deployments:
      'Off leaves the twins as separate hands (#988, #990).',
  WorkspaceFeature.subscriptionInvoices:
      'Off keeps the fee on the whole-month invoice, as it always was (#802).',
  WorkspaceFeature.usageInvoices:
      'Off keeps the extras on the whole-month invoice (#802).',
  WorkspaceFeature.settlementFold:
      'Documentation only: a stamped PDF is the one affordance (#831).',
  WorkspaceFeature.supplyClassification:
      'Off hides the choice, and every new charge stays property-connected, '
      'the default (#2354).',
  WorkspaceFeature.recapitulativeStatement:
      'Available only where the manifest says (availableIn: the EU), and '
      'only a list filed beside the VAT return (#2354).',
  WorkspaceFeature.calendarValidations:
      'Off leaves the calendar as it was: the decisions are still taken, the '
      'calendar just carries none of them (#843).',
  WorkspaceFeature.configurationTransfer:
      'Off leaves the space file as it was: it carries settings and the floor '
      'plan only (#916).',
  WorkspaceFeature.inputVat:
      'Off leaves the VAT return as it was: it declares the VAT collected '
      'only (#2357).',
  WorkspaceFeature.paymentReminders:
      'Off keeps reminders a manual action, as before (#726).',
  WorkspaceFeature.invoicingWizard:
      'Off leaves the separate screens the guided month-close runs over '
      '(#827).',
  WorkspaceFeature.reportDesigner:
      'Off leaves the editor sheet the full-screen designer sits over (#822).',
  WorkspaceFeature.reportDesignExchange:
      'Off leaves designs editable in the designer, as before (#864).',
  WorkspaceFeature.validationScopes:
      'Off keeps who validates as before: the owner and the admins (#732).',
  WorkspaceFeature.validationChain:
      'Off keeps every validation asked at once, and nobody validating their '
      'own event, as before (#840).',
  WorkspaceFeature.salesTax:
      'Not an optional extra for a seller in the United States: with it off '
      'such a seller cannot issue, and it is an invoicing mode of that '
      'seller only (#2362).',
  WorkspaceFeature.viesVerification:
      'Off issues a general service reverse-charged to a business abroad '
      'outside the app: it is issued here only after a valid VIES check '
      '(#2354).',
  WorkspaceFeature.kioskMemberPhotos:
      'Off shows the name initial, like everywhere else; the photo is the one '
      'the member set on their own profile (#616).',
  WorkspaceFeature.reportLayouts:
      'A kind without a layout is drawn by its bands as before; only a kind '
      'the owner gave a layout changes (#875).',
  WorkspaceFeature.einvoiceCustomerDelivery:
      'A second leg beside the government platform that only shows on the '
      'send sheet of an issued invoice; the government channel and the VAT '
      'declarations are unchanged (#568).',
  WorkspaceFeature.invoiceJourney:
      'A presentation of the existing invoice lifecycle: nothing changes in '
      'the data or the RPCs (#812).',
  WorkspaceFeature.invoicePdfTemplate:
      'Owner-written intro and footer on the PDF only: the e-invoice XML '
      'never sees it (#454).',
  WorkspaceFeature.whatsappIntegration:
      'Members share a number on their own profile and one tap opens a chat '
      'with it; there is no server-side WhatsApp integration (#223).',
};
