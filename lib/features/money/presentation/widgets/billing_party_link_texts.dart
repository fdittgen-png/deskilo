// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the words of a link's state and of a link refusal, shared by the
// seller's dialog and the screen of the business asked.
import '../../../../core/data/app_failure_from.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_party_link.dart';

String billingPartyLinkStateText(
  AppLocalizations l10n,
  BillingPartyLinkState state,
) => switch (state) {
  BillingPartyLinkState.requested => l10n.businessLinkStateRequested,
  BillingPartyLinkState.confirmed => l10n.businessLinkStateConfirmed,
  BillingPartyLinkState.refused => l10n.businessLinkStateRefused,
  BillingPartyLinkState.revoked => l10n.businessLinkStateRevoked,
};

/// The sentence of an outcome that did not succeed; null when it did.
String? billingPartyLinkProblemText<T>(
  AppLocalizations l10n,
  CommandOutcome<T> outcome,
) => switch (outcome) {
  CommandDone<T>() => null,
  CommandRefused<T>(:final refusal) => switch (billingPartyLinkRefusalKindOf(
    refusal,
  )) {
    BillingPartyLinkRefusalKind.notAllowed => l10n.businessLinkNotAllowed,
    BillingPartyLinkRefusalKind.unknownBusiness =>
      l10n.billingCustomerLinkTarget,
    BillingPartyLinkRefusalKind.unknown => l10n.businessLinkGone,
    BillingPartyLinkRefusalKind.alreadyDecided =>
      l10n.businessLinkAlreadyDecided,
    BillingPartyLinkRefusalKind.conflict => l10n.billingCustomerLinkConflict,
    null => l10n.businessLinkFailed,
  },
  _ => l10n.businessLinkFailed,
};

/// The words of a read that was refused, for [AsyncReadBody.refusal]; null
/// for a failure that is not a refusal (the banner words it by its kind).
String? billingPartyLinkReadRefusalText(AppLocalizations l10n, Object error) =>
    switch (appFailureFrom(error)) {
      final Refusal r when billingPartyLinkRefusalKindOf(r) != null =>
        l10n.businessLinkNotAllowed,
      _ => null,
    };
