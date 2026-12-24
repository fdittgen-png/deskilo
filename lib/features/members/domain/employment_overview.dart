// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the pages work out from an employment: how much of it a person reads, what changes next, what the end of it takes
// back, and what all employees cost a month, each currency on its own. Pure Dart.
import 'employment.dart';

/// How much of somebody's employment a person reads, as the server decides it again.
enum EmploymentReach {
  /// Nothing: no section, and nothing is asked.
  none,

  /// Only whether a bank account is given.
  accountGiven,

  /// The terms, and whether a bank account is given.
  terms,

  /// The terms and the account.
  whole;

  /// Whether the terms are read.
  bool get seesTerms => this == terms || this == whole;
}

/// How much the reader sees of a member's employment: their own whole, [managePay] all of everybody's, [viewPay] the
/// terms, and the owner's side without either right only whether an account is given.
EmploymentReach employmentReach({
  required bool featureOn,
  required bool isSelf,
  required bool viewPay,
  required bool managePay,
  required bool ownerSide,
}) {
  if (!featureOn) return EmploymentReach.none;
  if (isSelf || managePay) return EmploymentReach.whole;
  if (viewPay) return EmploymentReach.terms;
  return ownerSide ? EmploymentReach.accountGiven : EmploymentReach.none;
}

/// The day before [day], on the calendar.
DateTime dayBefore(DateTime day) => DateTime(day.year, day.month, day.day - 1);

/// The day after [day], on the calendar.
DateTime dayAfter(DateTime day) => DateTime(day.year, day.month, day.day + 1);

/// What changes next in an employment: other terms begin, or it ends.
class EmploymentNextChange {
  const EmploymentNextChange.begins(EmploymentTerm this.term) : lastDay = null;
  const EmploymentNextChange.ends(DateTime this.lastDay) : term = null;

  /// The terms that begin; null when the employment ends.
  final EmploymentTerm? term;

  /// The last day of the employment; null when other terms begin.
  final DateTime? lastDay;
}

/// What the pages read out of the terms that count.
extension EmploymentOverview on Employment {
  /// The terms in force today, or null.
  EmploymentTerm? get inForce => terms?.where((t) => t.standing == EmploymentStanding.inForce).firstOrNull;

  /// The next thing that changes, or null when nothing is planned.
  EmploymentNextChange? get nextChange {
    final coming = terms?.where((t) => t.standing == EmploymentStanding.coming).firstOrNull;
    final until = inForce?.validUntil;
    // a gap before the coming terms is an end first
    if (until != null && (coming?.validFrom?.isAfter(until) ?? true)) return EmploymentNextChange.ends(dayBefore(until));
    return coming == null ? null : EmploymentNextChange.begins(coming);
  }

  /// The open terms that new terms from [from] would end, or null.
  EmploymentTerm? openBefore(DateTime from) =>
      terms?.where((t) => t.validUntil == null && (t.validFrom?.isBefore(from) ?? true)).firstOrNull;

  /// The terms that an end after [lastDay] takes back, because they would begin later.
  List<EmploymentTerm> takenBackAfter(DateTime lastDay) => [
    for (final t in terms ?? const <EmploymentTerm>[]) // empty-ok: whoever ends an employment has read its terms
      if (t.validFrom?.isAfter(lastDay) ?? false) t,
  ];
}

/// What the terms in force today come to, a sum for each currency, and who has no amount.
class EmploymentTotals {
  const EmploymentTotals({required this.byCurrency, required this.withoutAmount});

  /// The totals of [all]; somebody without an amount is named and never counted as zero.
  factory EmploymentTotals.of(Iterable<Employment> all) {
    final sums = <String, int>{};
    final without = <String>[];
    for (final e in all) {
      final pay = e.inForce?.pay;
      if (pay == null) continue;
      final (amount, currency) = (pay.monthlyAmountMinor, pay.currencyCode);
      if (amount == null || currency == null) {
        without.add(e.memberId);
      } else {
        sums[currency] = (sums[currency] ?? 0) + amount;
      }
    }
    return EmploymentTotals(byCurrency: sums, withoutAmount: without);
  }

  /// Currency → minor units a month.
  final Map<String, int> byCurrency;

  /// The members employed today whose amount is not given.
  final List<String> withoutAmount;
}
