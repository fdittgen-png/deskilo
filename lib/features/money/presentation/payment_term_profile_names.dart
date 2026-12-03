// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4522 -- a payment-term profile as a person reads it: its name (the app's words for the built-in one that keeps no label of its
// own) and one line of what it says (the days, the end of the month, the discount).
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/payment_term_profile.dart';

/// The name of [profile]: its label, else the app's words for a built-in one -- `net_<days>` (1060) by its days, the business's
/// own clauses (workspace_default) as the business's terms.
String paymentTermProfileName(
  AppLocalizations l10n,
  PaymentTermProfile profile,
) => profile.label.trim().isNotEmpty
    ? profile.label
    : profile.code.startsWith('net_')
    ? l10n.paymentTermProfileNet(profile.dueDays)
    : l10n.paymentTermProfileWorkspaceDefault;

/// What [profile] says, in one line: when a document falls due, and its discount.
String paymentTermProfileSummary(
  AppLocalizations l10n,
  AppFormat format,
  PaymentTermProfile profile,
) {
  final due = profile.endOfMonth
      ? l10n.paymentTermProfileDueEndOfMonth(profile.dueDays)
      : l10n.paymentTermProfileDue(profile.dueDays);
  final pct = profile.discountPercent;
  final days = profile.discountDays;
  if (pct == null || days == null) return due;
  return l10n.labelWithValue(
    due,
    l10n.paymentTermProfileDiscount(format.ratePercent(pct), days),
  );
}

/// The active profiles of [all], in the business's order.
List<PaymentTermProfile> activePaymentTermProfiles(
  List<PaymentTermProfile> all,
) => [
  for (final p in all)
    if (!p.retired) p,
];
