// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the words of a link's state and of a link refusal, shared by the
// seller's dialog and the screen of the business asked.
import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/trace/server_answer_text.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/billing_party_link_commands.dart';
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

/// The sentence of an outcome that did not succeed; null when it did. A lost answer is not a refusal: the link may be
/// saved.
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
    null => causeUnknown(l10n, l10n.businessLinkFailed),
  },
  CommandHeld<T>() => causeUnknown(l10n, l10n.businessLinkFailed),
  CommandUnreached<T>(:final failure) => serverAnswerText(l10n, failure) ?? l10n.failureServerNoAnswer,
};

/// The words of a read that was refused, for [AsyncReadBody.refusal]; null
/// for a failure that is not a refusal (the banner words it by its kind).
String? billingPartyLinkReadRefusalText(AppLocalizations l10n, Object error) =>
    isBillingPartyLinkRefusal(error) ? l10n.businessLinkNotAllowed : null;
