// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- how a session product is named: its kind, and what it gives in one line (its sessions and days,
// or a membership's quota). The editor and "what I hold" say it the same way.
import '../../../l10n/app_localizations.dart';
import '../domain/session_products.dart';

/// The words of a kind.
String sessionProductKindName(AppLocalizations l10n, SessionProductKind kind) => switch (kind) {
  SessionProductKind.sessionPass => l10n.sessionProductKindPass,
  SessionProductKind.trial => l10n.sessionProductKindTrial,
  SessionProductKind.singleSession => l10n.sessionProductKindSingle,
  SessionProductKind.membership => l10n.sessionProductKindMembership,
};

/// The price of [p] as a person reads it: [amount], and "a month" where it is asked every month. A membership without a
/// price is asked never.
String sessionProductPriceText(AppLocalizations l10n, SessionProduct p, String amount) =>
    p.kind == SessionProductKind.membership && p.priceMinor > 0 ? l10n.sessionSubscriptionPrice(amount) : amount;

/// What a product of [kind] gives, in one line: its [sessions] and [validityDays], or a membership's [quota] per
/// [quotaPeriod] (unlimited without one).
String sessionProductTerms(
  AppLocalizations l10n, {
  required SessionProductKind kind,
  int? sessions,
  int? validityDays,
  SessionQuotaPeriod? quotaPeriod,
  int? quota,
}) => switch ((kind, quotaPeriod, quota)) {
  (SessionProductKind.membership, SessionQuotaPeriod.week, final int q) => l10n.sessionProductTermsWeekly(q),
  (SessionProductKind.membership, SessionQuotaPeriod.month, final int q) => l10n.sessionProductTermsMonthly(q),
  (SessionProductKind.membership, _, _) => l10n.sessionProductTermsUnlimited,
  _ => l10n.sessionProductTermsCounted(sessions ?? 0, validityDays ?? 0),
};

/// #4799 -- what product [p] gives, with the catalogue's terms (1116): a membership's [share] of the month's open half
/// days (a formatted percent, when it has one), a pass valid for months, to the end of the month or without end.
String sessionProductLineTerms(AppLocalizations l10n, SessionProduct p, {String? share}) {
  if (p.kind == SessionProductKind.membership && share != null) return l10n.useCatalogueShare(share);
  final sessions = l10n.priceUnitSessions(p.sessions ?? 0);
  return switch ((p.kind, p.validity)) {
    (SessionProductKind.membership, _) || (_, Validity.days) => sessionProductTerms(
      l10n,
      kind: p.kind,
      sessions: p.sessions,
      validityDays: p.validityDays,
      quotaPeriod: p.quotaPeriod,
      quota: p.quota,
    ),
    (_, Validity.months) => l10n.labelWithValue(sessions, l10n.useCatalogueValidMonths(p.validityMonths ?? 0)),
    (_, Validity.calendarMonth) => l10n.labelWithValue(sessions, l10n.useCatalogueValidMonth),
    (_, Validity.none) => l10n.labelWithValue(sessions, l10n.useCatalogueNoEnd),
  };
}
