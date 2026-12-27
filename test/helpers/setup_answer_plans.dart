// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the setup answers change for a business of a kind, as the tests ask it: in France, which has a till.
import 'package:deskilo/core/demo/data/business_kind_profiles.g.dart';
import 'package:deskilo/features/workspace/domain/business_kind_proposal.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/setup_answer_plan.dart';
import 'package:deskilo/features/workspace/domain/setup_level_change.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/setup_opening.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';

/// The features a new business of [kind] has once it confirmed what its kind proposes.
Set<WorkspaceFeature> newBusinessOf(KnownBusinessKind kind) => resolveEnabledFeatures(
  proposalFor(
    profile: businessKindProfiles[kind.code]!,
    raw: resolveEnabledFeatures(const {}),
    country: 'FR',
  ).flags,
);

/// The plan of a business of [kind] with the [stored] features that says [yes] and [no] to what it opened with, or that
/// gives exactly [answers]. Every answer named, and every one in [confirmed], is given now.
SetupAnswerPlan planOfKind(
  Set<WorkspaceFeature> stored,
  KnownBusinessKind kind, {
  Set<String> yes = const {},
  Set<String> no = const {},
  SetupAnswers? answers,
  Set<String> confirmed = const {},
}) {
  final opening = setupOpeningOf(saved: null, stored: stored, kinds: {kind}, country: 'FR');
  return planSetupAnswers(
    stored: stored,
    opening: opening,
    answers: answers ?? SetupAnswers({...opening.answers.yes, ...yes}..removeAll(no)),
    kinds: {kind},
    country: 'FR',
    byHand: (
      confirmed: {...confirmed, ...?answers?.yes, ...yes, ...no},
      levels: const {},
      additions: const {},
      everything: false,
    ),
  );
}

/// The usual answers of [kind], every one of them given: what a new owner who agrees with all of them asks for.
SetupAnswerPlan usualPlanOf(Set<WorkspaceFeature> stored, KnownBusinessKind kind) => planOfKind(
  stored,
  kind,
  answers: SetupAnswers({
    for (final q in setupQuestionTable)
      if (q.usualYes.contains(kind)) q.id,
  }),
  confirmed: {
    for (final q in setupQuestionTable)
      if (q.askedOf.contains(kind)) q.id,
  },
);

/// [stored] after [change] was applied.
Set<WorkspaceFeature> featuresAfter(Set<WorkspaceFeature> stored, SetupLevelChange change) =>
    {...stored, ...change.switchOn}..removeAll(change.switchOff);

/// What every kind gets: the rest of the invoices and of the purchases it already had the first half of.
const _everyKind = {
  'accessorySupplements', 'adminInvoicing', 'invoicePdfTemplate', 'invoiceAddressWindow',
  'memberReports', 'dataAccessLog', 'numberSequences', 'priceNegotiations',
  'scheduledExpenses', 'invoiceSettlement', 'invoiceJourney', 'invoicingWizard',
  'purchaseAnalytics', 'foreignCurrencyPurchases', 'invoiceEmail', 'expenseCategories',
  'unitsOfMeasure', 'supplierContacts', 'paymentTermProfiles', 'promotions',
};

/// What a business registered for VAT gets.
const _vat = {
  'vatDeclarations', 'vatGroups', 'vatRateHistory', 'vatCounterparty', 'vatReport',
  'supplyClassification', 'viesVerification', 'recapitulativeStatement', 'inputVat',
  'salesTax', 'vatFilingProfiles',
};

/// What members who owe money get beside the invoices.
const _members = {
  'usageRecords', 'expenseRepartitionWizard', 'memberPaymentTerms', 'usageReport',
  'subscriptionInvoices', 'usageInvoices', 'expenseRepartition', 'settlementFold',
  'useCatalogue',
};

/// What a public page gets.
const _page = {'workspaceVocabulary', 'workspaceBranding'};

/// What the usual answers of each kind add to what the kind itself proposed.
const Map<KnownBusinessKind, Set<String>> usualSetupFeatures = {
  KnownBusinessKind.coworking: {..._everyKind, ..._vat, ..._members, 'purchaseOrders'},
  KnownBusinessKind.studio: {..._everyKind, ..._vat, ..._members, ..._page, 'purchaseOrders'},
  KnownBusinessKind.practice: {..._everyKind, ..._page, 'purchaseOrders', 'clientRecords', 'sessionRequests'},
  KnownBusinessKind.salon: {..._everyKind, ..._vat, ..._page, 'purchaseOrders', 'sessionRequests'},
  KnownBusinessKind.freelancer: {..._everyKind, 'purchaseOrders', 'projectSchedule', 'projectTime', 'projectMilestones'},
  KnownBusinessKind.shop: {
    ..._everyKind,
    ..._vat,
    'stockReturns', 'stockCycleCounts', 'stockTags', 'stockTagReads', 'stockExpiryReport',
    'stockHandlingUnits', 'counterOfflineCash', 'counterTillLayout', 'counterReceiptPrinter',
    'counterEmbeddedTerminal', 'counterCashReasons', 'stockLabels', 'counterStockOnKeys',
    'tillCategories', 'stockCountReasons', 'counterTagSales', 'goodsDelivery',
    'stockRecipes', // a shop that keeps goods also packs sets of them: it comes with the addition for the stock
    'counterIscaFr',
  },
  KnownBusinessKind.service: {..._everyKind, ..._vat, ..._page, 'purchaseOrders', 'projectSchedule', 'projectTime', 'projectMilestones'},
  KnownBusinessKind.association: {..._everyKind, ..._members, 'purchaseOrders'},
};
