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
