// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What changed between two versions of a proposal, in plain words. The server names the lines; their words before and
// after come from the terms of the two versions.
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/counterpart.dart';
import '../widgets/purchase_labels.dart';

/// What [now] changed against [before], one sentence for each thing; empty for a first version.
List<String> counterpartChangeWords(
  AppLocalizations l10n,
  AppFormat format,
  CounterpartVersion before,
  CounterpartVersion now,
) {
  final change = now.change;
  return change == null ? const [] : counterpartTermsWords(l10n, format, before.terms, now.terms, change);
}

/// What [terms] say otherwise than [was], the lines and amounts named by [change]; one sentence for each thing.
List<String> counterpartTermsWords(
  AppLocalizations l10n,
  AppFormat format,
  CounterpartTerms was,
  CounterpartTerms terms,
  CounterpartChange change,
) {
  final money = format.moneyIn(terms.currency);
  final old = {for (final l in was.lines) l.id: l}, current = {for (final l in terms.lines) l.id: l};
  String day(DateTime? d) => d == null ? l10n.counterpartNoDay : format.dates(DateShape.date).format(d);
  final words = [
    for (final id in change.changed)
      if ((old[id], current[id]) case (final o?, final n?)) ..._lineWords(l10n, format, money, o, n),
    for (final id in change.added)
      if (current[id] case final l?) l10n.counterpartLineAdded(l.description),
    for (final id in change.removed)
      if (old[id] case final l?) l10n.counterpartLineRemoved(l.description),
    if (was.wantedOn != terms.wantedOn) l10n.counterpartWantedChanged(day(terms.wantedOn), day(was.wantedOn)),
    if (was.validUntil != terms.validUntil) l10n.counterpartValidChanged(day(terms.validUntil), day(was.validUntil)),
    // a total without the price of every line is no total
    if (change.netCentsBefore != terms.netCents && was.priced && terms.priced)
      l10n.counterpartTotalChanged(money.formatMinor(terms.netCents), money.formatMinor(change.netCentsBefore)),
  ];
  return words.isEmpty ? [l10n.counterpartSameTerms] : words;
}

/// The price of one of [line] as its business typed it: with the words that say so where the VAT is in it.
String counterpartPriceText(AppLocalizations l10n, MoneyFormat money, CounterpartLine line) => switch (line.priceWithVat) {
  final price? => l10n.rosterPriceVat(money.formatMinor(price.cents)),
  null => money.formatMinor(line.unitPriceCents),
};

/// What is different in one line, from [before] to [now]; a detail the page does not show is said as such.
List<String> _lineWords(
  AppLocalizations l10n,
  AppFormat format,
  MoneyFormat money,
  CounterpartLine before,
  CounterpartLine now,
) {
  String quantity(CounterpartLine l) => quantityTextInUnit(l10n, format, '${l.quantity}', l.unit);
  final words = [
    if (before.description != now.description) l10n.counterpartWordsChanged(now.description, before.description),
    if (before.quantity != now.quantity || before.unit != now.unit)
      l10n.counterpartQuantityChanged(now.description, quantity(now), quantity(before)),
    if (!before.samePrice(now) && before.priced && now.priced)
      l10n.counterpartPriceChanged(
        now.description,
        counterpartPriceText(l10n, money, now),
        counterpartPriceText(l10n, money, before),
      ),
  ];
  return words.isEmpty ? [l10n.counterpartLineChanged(now.description)] : words;
}
