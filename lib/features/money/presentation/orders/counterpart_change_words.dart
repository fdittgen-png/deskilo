// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What changed between two versions of a proposal, in plain words. The server names the lines; their words before and
// after come from the terms of the two versions.
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/counterpart.dart';

/// What [now] changed against [before], one sentence for each thing; empty for a first version.
List<String> counterpartChangeWords(
  AppLocalizations l10n,
  AppFormat format,
  CounterpartVersion before,
  CounterpartVersion now,
) {
  final change = now.change;
  if (change == null) return const [];
  final (was, terms) = (before.terms, now.terms);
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
    if (change.netCentsBefore != terms.netCents)
      l10n.counterpartTotalChanged(money.formatMinor(terms.netCents), money.formatMinor(change.netCentsBefore)),
  ];
  return words.isEmpty ? [l10n.counterpartSameTerms] : words;
}

/// What is different in one line, from [before] to [now]; a detail the page does not show is said as such.
List<String> _lineWords(
  AppLocalizations l10n,
  AppFormat format,
  MoneyFormat money,
  CounterpartLine before,
  CounterpartLine now,
) {
  String quantity(CounterpartLine l) => format.quantityText('${l.quantity}', unit: l.unit);
  final words = [
    if (before.description != now.description) l10n.counterpartWordsChanged(now.description, before.description),
    if (before.quantity != now.quantity || before.unit != now.unit)
      l10n.counterpartQuantityChanged(now.description, quantity(now), quantity(before)),
    if (before.unitPriceCents != now.unitPriceCents)
      l10n.counterpartPriceChanged(
        now.description,
        money.formatMinor(now.unitPriceCents),
        money.formatMinor(before.unitPriceCents),
      ),
  ];
  return words.isEmpty ? [l10n.counterpartLineChanged(now.description)] : words;
}
