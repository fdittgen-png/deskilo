// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 B2 -- the words of a billing-access refusal (DKH01 to DKH05 and the
// seller's right), shared by the seller's invitation dialog and the account's
// code dialog.
import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/trace/server_answer_text.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_access.dart';

String _refusalText(AppLocalizations l10n, BillingAccessRefusalKind kind) =>
    switch (kind) {
      BillingAccessRefusalKind.notAllowed => l10n.billingAccessNotAllowed,
      BillingAccessRefusalKind.codeUnusable => l10n.billingAccessCodeUnusable,
      BillingAccessRefusalKind.notACustomer => l10n.billingAccessNotACustomer,
      BillingAccessRefusalKind.unknownGrant => l10n.billingAccessUnknownGrant,
      BillingAccessRefusalKind.reasonTooLong => l10n.billingAccessReasonTooLong,
      BillingAccessRefusalKind.requestReused => l10n.billingAccessRequestReused,
      BillingAccessRefusalKind.other => causeUnknown(l10n, l10n.billingAccessNotChanged),
    };

/// The sentence of an outcome that did not succeed; null when it did.
String? billingAccessProblemText<T>(
  AppLocalizations l10n,
  CommandOutcome<T> outcome,
) => switch (outcome) {
  CommandDone<T>() => null,
  CommandRefused<T>(refusal: Refusal(cause: final BillingAccessRefusal r)) =>
    _refusalText(l10n, r.kind),
  CommandRefused<T>() || CommandHeld<T>() => causeUnknown(l10n, l10n.billingAccessNotChanged),
  CommandUnreached<T>(:final failure) => serverAnswerText(l10n, failure) ?? l10n.billingAccessFailed,
};
