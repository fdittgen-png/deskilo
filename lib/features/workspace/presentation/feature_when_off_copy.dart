// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an owner reads about a switch that is off: three general sentences for the three kinds of the table, and a
// sentence of its own where a general one would mislead. The table's own text is for developers and is never shown.
import '../../../l10n/app_localizations.dart';
import '../domain/feature_when_off.dart';
import '../domain/workspace_feature.dart';

/// What [feature] does when it is off, in the reader's language.
String featureWhenOff(AppLocalizations l10n, WorkspaceFeature feature) =>
    ownWhenOffSentence(l10n, feature) ??
    switch (whenOffOf(feature)) {
      Refuses() => l10n.featureWhenOffRefuses,
      ShownNoMore() || KeepsApplying() => l10n.featureWhenOffShown,
    };

/// The sentence of [feature] when it is off and its stored values keep applying, else null. A list shows this one only:
/// here "off" is not what an owner expects. [effective] is what is on, a switch whose parent is off left out.
String? featureKeptWhileOff(AppLocalizations l10n, WorkspaceFeature feature, Set<WorkspaceFeature> effective) =>
    whenOffOf(feature) is KeepsApplying && !effective.contains(feature) ? featureWhenOff(l10n, feature) : null;

/// The sentence written for [feature] alone, null for the switches a general one describes. The lint
/// feature_when_off_test.dart holds this list and the table together.
String? ownWhenOffSentence(AppLocalizations l10n, WorkspaceFeature feature) => switch (feature) {
      WorkspaceFeature.nfcBadges => l10n.featureWhenOffNfcBadges,
      WorkspaceFeature.workingHours => l10n.featureWhenOffWorkingHours,
      WorkspaceFeature.bookingPolicies => l10n.featureWhenOffBookingPolicies,
      WorkspaceFeature.deletionRequests => l10n.featureWhenOffDeletionRequests,
      WorkspaceFeature.planDecor => l10n.featureWhenOffPlanDecor,
      WorkspaceFeature.personalInfo => l10n.featureWhenOffPersonalInfo,
      WorkspaceFeature.managedProfileAccess => l10n.featureWhenOffManagedProfileAccess,
      WorkspaceFeature.coOwner => l10n.featureWhenOffCoOwner,
      WorkspaceFeature.roleManagement => l10n.featureWhenOffRoleManagement,
      WorkspaceFeature.validationScopes => l10n.featureWhenOffValidationScopes,
      WorkspaceFeature.validationChain => l10n.featureWhenOffValidationChain,
      WorkspaceFeature.multiSite => l10n.featureWhenOffMultiSite,
      WorkspaceFeature.publicHolidays => l10n.featureWhenOffPublicHolidays,
      WorkspaceFeature.numberSequences => l10n.featureWhenOffNumberSequences,
      WorkspaceFeature.vatGroups => l10n.featureWhenOffVatGroups,
      WorkspaceFeature.vatRateHistory => l10n.featureWhenOffVatRateHistory,
      WorkspaceFeature.vatCounterparty => l10n.featureWhenOffVatCounterparty,
      WorkspaceFeature.memberPaymentTerms => l10n.featureWhenOffMemberPaymentTerms,
      WorkspaceFeature.vatManagement => l10n.featureWhenOffVatManagement,
      WorkspaceFeature.supplyClassification => l10n.featureWhenOffSupplyClassification,
      _ => _unseenSentence(l10n, feature),
    };

/// The sentence of a switch that has no page or button which could go, null for every other.
String? _unseenSentence(AppLocalizations l10n, WorkspaceFeature feature) => switch (feature) {
      WorkspaceFeature.autoCheckInOut => l10n.featureWhenOffAutoCheckInOut,
      WorkspaceFeature.paymentReminders => l10n.featureWhenOffPaymentReminders,
      WorkspaceFeature.captureProtection => l10n.featureWhenOffCaptureProtection,
      WorkspaceFeature.adminInvoicing => l10n.featureWhenOffAdminInvoicing,
      WorkspaceFeature.businessesOnOtherServers => l10n.featureWhenOffBusinessesOnOtherServers,
      _ => null,
    };
