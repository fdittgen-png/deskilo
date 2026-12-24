// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words for how a business knows a person: the capacity, its days, and the short line of a business's row.
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/business_capacities.dart';

/// What the business is to the person in this capacity.
String businessCapacityWord(AppLocalizations l10n, BusinessCapacityKind kind) =>
    switch (kind) {
      BusinessCapacityKind.member => l10n.meKnownMember,
      BusinessCapacityKind.request => l10n.meKnownRequest,
      BusinessCapacityKind.practitioner => l10n.meKnownPractitioner,
      BusinessCapacityKind.billing => l10n.meKnownBilling,
      BusinessCapacityKind.guest => l10n.meKnownGuest,
      BusinessCapacityKind.unknown => l10n.meKnownOther,
    };

/// The days of [capacity]; a day the business does not keep is said to be missing, never guessed.
String businessCapacityDays(
  AppLocalizations l10n,
  AppFormat format,
  BusinessCapacity capacity,
) {
  final since = switch (capacity.since) {
    final day? => format.calendarDay(day),
    null => null,
  };
  final until = switch (capacity.until) {
    final day? => format.calendarDay(day),
    null => null,
  };
  return switch ((capacity.state, since, until)) {
    (BusinessCapacityState.ended, final from?, final to?) =>
      l10n.meKnownEndedFrom(from, to),
    (BusinessCapacityState.ended, null, final to?) => l10n.meKnownEnded(to),
    (BusinessCapacityState.ended, _, null) => l10n.meKnownEndedNoDay,
    (BusinessCapacityState.ahead, final from?, _) => l10n.meKnownBegins(from),
    (_, final from?, final to?) => l10n.meKnownSinceUntil(from, to),
    (_, final from?, null) => l10n.meKnownSince(from),
    (_, null, final to?) => l10n.meKnownUntil(to),
    (_, null, null) => l10n.meKnownNoDay,
  };
}

/// The capacities of [business] in one line, each kind once: as it holds today where one of them does, else as still to
/// begin, else as ended.
String businessCapacitySummary(AppLocalizations l10n, KnowingBusiness business) {
  final states = <BusinessCapacityKind, Set<BusinessCapacityState>>{};
  for (final c in business.capacities) {
    states.putIfAbsent(c.kind, () => {}).add(c.state);
  }
  return [
    if (business.testSide) l10n.meTestBusiness,
    for (final MapEntry(key: kind, value: held) in states.entries)
      if (held.contains(BusinessCapacityState.holds) ||
          held.contains(BusinessCapacityState.unknown))
        businessCapacityWord(l10n, kind)
      else if (held.contains(BusinessCapacityState.ahead))
        l10n.meKnownAhead(businessCapacityWord(l10n, kind))
      else
        l10n.meKnownOver(businessCapacityWord(l10n, kind)),
  ].join(' · ');
}
