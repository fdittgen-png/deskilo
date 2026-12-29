// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../../core/i18n/app_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/link_auto_limit.dart';

/// [limit] in words, such as "5 % and €50.00" with the amount in [currency]; empty when nothing is limited.
String linkLimitWords(AppLocalizations l10n, AppFormat fmt, LinkAutoLimit limit, {String? currency}) {
  final percent = switch (limit.percent) {
    final value? => fmt.ratePercent(value),
    null => null,
  };
  final amount = limit.cents == null ? null : fmt.money(limit.cents!, currency: currency);
  if (percent != null && amount != null) return l10n.linkAutoLimitBoth(percent, amount);
  return percent ?? amount ?? '';
}

/// Why the change [weighed] asks a person, with amounts in [currency]; null where it was within the limit.
String? limitReasonWords(AppLocalizations l10n, AppFormat fmt, WeighedChange weighed, {required String currency}) {
  // the one of the two limits that the change passes
  final passed = linkLimitWords(
    l10n,
    fmt,
    weighed.overAmount
        ? LinkAutoLimit(cents: weighed.limit.cents)
        : LinkAutoLimit(percentTenths: weighed.limit.percentTenths),
    currency: currency,
  );
  final (was, now) = weighed.asks == LimitReason.quantity
      ? (fmt.number(weighed.was), fmt.number(weighed.now))
      : (fmt.money(weighed.was.round(), currency: currency), fmt.money(weighed.now.round(), currency: currency));
  return switch (weighed.asks) {
    null => null,
    LimitReason.noLimit => l10n.counterpartWhyNoLimit,
    LimitReason.currency => l10n.counterpartWhyCurrency,
    LimitReason.lineNew => l10n.counterpartWhyLineNew(weighed.line),
    LimitReason.lineGone => l10n.counterpartWhyLineGone(weighed.line),
    LimitReason.thing => l10n.counterpartWhyThing(weighed.line),
    LimitReason.total when weighed.now < weighed.was => l10n.counterpartWhyTotalDown(was, now, passed),
    LimitReason.total => l10n.counterpartWhyTotalUp(was, now, passed),
    LimitReason.price when weighed.overAmount => l10n.counterpartWhyPriceCost(weighed.line, was, now, passed),
    LimitReason.price => l10n.counterpartWhyPrice(weighed.line, was, now, passed),
    LimitReason.quantity when weighed.overAmount => l10n.counterpartWhyQuantityCost(weighed.line, was, now, passed),
    LimitReason.quantity => l10n.counterpartWhyQuantity(weighed.line, was, now, passed),
    LimitReason.unknown => l10n.counterpartWhyUnknown,
  };
}
