// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a monthly subscription is read: the days its first price covers, at the sale and at a client's own purchase, and
// where a subscription held stands, the same for its holder and for the desk.
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/membership_month.dart';
import '../domain/session_holdings.dart';
import '../domain/session_products.dart';
import 'session_product_words.dart';

/// Which days the first price of a membership that starts on [start] covers, and from when the price is asked again.
String membershipFirstPriceText(AppLocalizations l10n, AppFormat format, DateTime start) {
  final month = firstMonthFrom(start);
  return l10n.membershipFirstPrice(
    format.calendarDay(month.from),
    format.calendarDay(month.to),
    format.calendarDay(month.next),
  );
}

/// What is said of [s] on the business's day [today], a line each: its price and what it gives, the month that runs, how
/// far it is invoiced ahead, a pause or an end, and the next month that will be invoiced.
List<String> heldSubscriptionLines(AppLocalizations l10n, AppFormat format, HeldSubscription s, DateTime today) {
  final month = format.dates(DateShape.monthYear);
  final next = s.nextBilledMonth(today);
  return [
    l10n.sessionSubscriptionPrice(format.money(s.priceMinor, currency: s.currency)),
    sessionProductTerms(l10n, kind: SessionProductKind.membership, quotaPeriod: s.quotaPeriod, quota: s.quota),
    if (s.runsOn(today)) l10n.sessionSubscriptionRunning(month.format(today)),
    if (s.invoicedUntil case final until? when until.isAfter(monthEndOf(today)))
      l10n.sessionSubscriptionInvoicedUntil(format.calendarDay(until)),
    if (s.stateFrom case final from? when s.state == HeldSubscriptionState.paused)
      l10n.sessionSubscriptionPausedFrom(format.calendarDay(from))
    else if (s.stateFrom case final from?)
      l10n.sessionSubscriptionCancelledFrom(format.calendarDay(from)),
    if (s.endDate case final end?) l10n.sessionSubscriptionEndsOn(format.calendarDay(end)),
    if (next != null) l10n.sessionSubscriptionNext(month.format(next)) else l10n.sessionSubscriptionNoNext,
  ];
}
