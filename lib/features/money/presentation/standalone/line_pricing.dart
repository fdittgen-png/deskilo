// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The configured prices of a quotation's or an order's lines while they are edited: when one is asked for, and what is
// done with the server's answer. The rules are the server's; the editor only asks again when something the price depends
// on changes, never replaces a price typed by hand or one the customer accepted unless told to, and says a price it could
// not read. A standalone invoice has no such pricing: its lines are filled in as before.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show textToMinor;
import 'package:flutter/material.dart';

import '../../../../core/format/amount_input.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/standalone_invoice.dart';
import 'line_facts.dart';
import 'standalone_line_form.dart';

/// What of the document a price depends on: its customer, its date and its currency, each null where the server's own
/// answer stands (nobody yet, today, the business's currency), and the discount on an order (null: none, as on every
/// quotation).
typedef PricedDocument = ({String? memberId, DateTime? onDate, String? currency, String? discount});

/// Why the configured price of a line is not in its field.
enum LinePriceProblem {
  /// It could not be read.
  unread,

  /// It was asked for in place of a typed or an accepted one, and none is configured.
  nothingToTake,
}

/// A price the customer accepted, as the line showed it: in the quote the line came from, in the confirmed revision an
/// amendment changes, or in the order a return takes back from. [subject] is what the line sold at it, and [discount]
/// the discount on the order as the draft stores it.
typedef AcceptedLinePrice = ({Object? subject, String text, bool gross, LinePrice? price, String? discount});

/// What of a line's form its configured price is for, and how that price is put into it.
extension LinePriceFields on StandaloneLineForm {
  /// What the line sells now: the item or service, the variant and the unit.
  Object get subject => (itemId ?? serviceId, variantId, goodsUnit?.code ?? unit);

  /// Whether the line still sells what the customer accepted its price for.
  bool get sellsAccepted => sells && accepted?.subject == subject;

  /// Remembers the price now in the field as the one the customer accepted, on an order stored with [discount], or, not
  /// [kept], that there is none.
  void acceptPrice({required bool kept, String? discount}) => accepted = kept
      ? (subject: subject, text: price.text, gross: gross, price: priced, discount: discount)
      : null;

  /// Puts the configured [text] into the price field, with where it comes from and what it is for.
  void takeConfiguredPrice(String text, {required bool gross, required LinePrice price, required Object? subject}) {
    this.price.text = text;
    this.gross = gross;
    autoPrice = text;
    priced = price;
    pricedFor = subject;
  }

  /// Empties a price that was configured for something else: it is no price of what the line sells now.
  void dropConfiguredPrice() {
    if (price.text.trim() == autoPrice || (priced?.source.configured ?? false)) price.clear();
    priced = LinePrice.none;
    pricedFor = null;
  }
}

/// Remembers which of [lines] keep a price the customer accepted: those the server names in [ids], as their forms show
/// them, with the [discount] stored on the order. Called once the forms hold the draft as it is stored.
void acceptPrices(List<StandaloneLineForm> lines, Set<String> ids, {String? discount}) {
  for (final line in lines) {
    line.acceptPrice(kept: ids.contains(line.lineId), discount: discount);
  }
}

/// Asks for the configured prices of one document's lines and puts them into their forms.
class LinePricing {
  LinePricing({
    required this.read,
    required this.document,
    required this.format,
    required this.currency,
    required this.changed,
  }) : _last = document();

  /// What the trace says of a price the server did not answer.
  static const _unreadTrace = 'a configured line price could not be read';

  /// Reads one configured price from the server.
  final Future<ConfiguredLinePrice> Function(LinePriceQuestion question) read;

  /// The document as it stands.
  final PricedDocument Function() document;

  /// How the person reads and writes numbers.
  final AppFormat Function() format;

  /// The business's currency, which the document's prices are in unless it states its own.
  final String currency;

  /// Told after a line changed.
  final VoidCallback changed;

  /// The document the prices were last asked for.
  PricedDocument _last;
  bool _closed = false;

  /// Ignores every answer still to come: the editor is gone.
  void close() => _closed = true;

  String get _currency => document().currency ?? currency;

  /// Whether [line] keeps the price the customer accepted: it still sells the same, and the discount on the order is the
  /// one it was accepted with. Another discount is the seller asking for other prices.
  bool keepsAccepted(StandaloneLineForm line) => line.sellsAccepted && line.accepted?.discount == document().discount;

  /// Asks again for every line of [lines] whose price is configured, when the customer, the date, the currency or the
  /// discount of the document changed since the last time. Only the discount moves a price the customer accepted, and
  /// the accepted price comes back with the discount it was accepted with.
  void documentChanged(List<StandaloneLineForm> lines) {
    final now = document();
    if (now == _last) return;
    final discountChanged = now.discount != _last.discount;
    _last = now;
    for (final line in lines) {
      if (line.sells && (discountChanged || !keepsAccepted(line))) unawaited(ask(line));
    }
  }

  /// Puts the configured price of [line]'s item or service into it. A price typed by hand stays, and a line that sells
  /// again what the customer accepted a price for has that price again, unless [replace]: then either is replaced, or
  /// kept with [LinePriceProblem.nothingToTake] when none is configured.
  Future<void> ask(StandaloneLineForm line, {bool replace = false}) async {
    final item = line.itemId ?? line.serviceId;
    line.priceProblem = null;
    if (item == null) return;
    final typed = line.priced?.source == LinePriceSource.manual;
    if (typed && !replace) return;
    final accepted = keepsAccepted(line) ? line.accepted : null;
    if (accepted != null && !replace) {
      // an answer still to come is for what the line sold a moment ago
      line
        ..priceRequest += 1
        ..price.text = accepted.text
        ..gross = accepted.gross
        ..priced = accepted.price
        ..pricedFor = accepted.subject;
      changed();
      return;
    }
    final about = document();
    // what the price is for: another item, variant or unit makes the price in the field a wrong one
    final subject = line.subject;
    final request = ++line.priceRequest;
    ConfiguredLinePrice? answer;
    try {
      answer = await read(
        LinePriceQuestion(
          itemId: item,
          unit: line.goodsUnit?.code ?? line.unit,
          memberId: about.memberId,
          variantId: line.variantId,
          quantity: line.quantityField.text.trim(),
          onDate: about.onDate,
          currency: about.currency,
          orderDiscount: about.discount,
        ),
      );
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', _unreadTrace, error: e, stackTrace: st);
    }
    // a later question, a price typed meanwhile or a line removed makes this answer out of date
    if (_closed || line.priceRequest != request) return;
    if (answer == null) {
      _markUnread(line, subject);
    } else if (answer.unitPrice case final price?) {
      line
        ..takeConfiguredPrice(_text(price), gross: answer.gross, price: answer.price, subject: subject)
        // asked for in its place: the accepted price does not come back
        ..accepted = replace ? null : line.accepted;
    } else if (typed || accepted != null) {
      line.priceProblem = LinePriceProblem.nothingToTake;
    } else {
      line.dropConfiguredPrice();
    }
    changed();
  }

  /// Says under [line]'s price that it could not be read, when what is asked for first (the units and the rate of the
  /// item picked) failed with [error]: the price would otherwise stay empty without a word. A typed price needs none.
  void unread(StandaloneLineForm line, Object error, StackTrace stackTrace) {
    TraceLogger.instance.warn('money', _unreadTrace, error: error, stackTrace: stackTrace);
    if (_closed || line.priced?.source == LinePriceSource.manual) return;
    line.priceRequest++;
    _markUnread(line, line.subject);
    changed();
  }

  /// Marks [line]'s price as unread; a configured price of something else than [subject] leaves the field.
  void _markUnread(StandaloneLineForm line, Object subject) {
    line.priceProblem = LinePriceProblem.unread;
    if (line.priced?.source != LinePriceSource.manual && line.pricedFor != subject) line.dropConfiguredPrice();
  }

  /// Takes the prices of [saved], the lines as the server kept them, into [lines], matched by identity, and gives the
  /// lines whose price is no longer the one shown, by their position. Any answer still to come is out of date.
  List<LinePriceChange> takeSaved(List<StandaloneLineForm> lines, List<StandaloneLine> saved) {
    final byId = {for (final s in saved) ?s.lineId: s};
    final moved = <LinePriceChange>[];
    for (final (i, line) in lines.indexed) {
      line.priceRequest++;
      final kept = byId[line.lineId];
      final price = kept?.price;
      if (kept == null || price == null) continue;
      line.priceProblem = null;
      final shown = _shown(line);
      final same = line.gross == kept.grossPrice && samePrice(shown, kept.unitPrice);
      if (!price.source.configured || same) {
        line.priced = price;
        continue;
      }
      moved.add(LinePriceChange(line: i + 1, saved: shown, now: kept.unitPrice));
      line.takeConfiguredPrice(_text(kept.unitPrice), gross: kept.grossPrice, price: price, subject: line.pricedFor);
    }
    return moved;
  }

  /// The price in [line]'s field as decimal text.
  String _shown(StandaloneLineForm line) => line.priceText(format().locale);

  /// [decimal] as the price field shows it to the person.
  String _text(String decimal) => switch (textToMinor(decimal, _currency)) {
    final minor? => amountInputText(minor, currency: _currency, locale: format().locale),
    null => decimal,
  };

  /// The fact of [line]'s price for its facts area; none for a line that sells nothing of the catalogue.
  List<LineFact> facts(AppLocalizations l10n, StandaloneLineForm line, {required String key}) => [
    if (line.sells)
      ?_linePriceFact(l10n, format(), line.priced, unitPrice: _shown(line), currency: _currency, key: key),
    // what the discount on the order replaced, also when it was the better price for the customer
    if (line.priced?.negotiatedUnitPrice case final agreed? when line.sells)
      LineFact(
        key: '$key-negotiated',
        icon: Icons.handshake_outlined,
        text: l10n.linePriceNegotiatedWouldBe(_amountText(agreed, format(), _currency)),
      ),
  ];

  /// What to say of a save that kept the draft: which prices it changed, or that a price the server chose could not be
  /// read back (all of [saved], or one line of it); null when what is shown is what was saved.
  String? afterSave(AppLocalizations l10n, List<StandaloneLineForm> lines, List<StandaloneLine>? saved) {
    final read = {for (final s in saved ?? const <StandaloneLine>[]) ?s.lineId};
    final unseen = lines.any((l) => l.sells && l.priced?.source != LinePriceSource.manual && !read.contains(l.lineId));
    final moved = takeSaved(lines, saved ?? const []);
    if (unseen) return l10n.linePricesUnchecked;
    return moved.isEmpty ? null : l10n.linePricesTaken(_linePriceChangesText(l10n, moved, format(), currency: _currency));
  }
}

/// Where a line's price comes from, with its list price and the percentage taken off it when they differ from
/// [unitPrice]; null when the server did not say.
LineFact? _linePriceFact(
  AppLocalizations l10n,
  AppFormat format,
  LinePrice? price, {
  required String unitPrice,
  required String currency,
  required String key,
}) {
  if (price == null) return null;
  final source = switch (price.source) {
    LinePriceSource.negotiatedPrice => l10n.linePriceNegotiated,
    LinePriceSource.negotiatedDiscount => l10n.linePriceNegotiatedDiscount,
    LinePriceSource.orderDiscount => l10n.linePriceOrderDiscount,
    LinePriceSource.promo => l10n.linePricePromo,
    LinePriceSource.list => l10n.linePriceList,
    LinePriceSource.manual => l10n.linePriceManual,
    LinePriceSource.none => l10n.linePriceNone,
  };
  final list = price.listBeside(unitPrice);
  return LineFact(
    key: key,
    icon: Icons.sell_outlined,
    text: switch ((list, price.percent)) {
      (null, _) => source,
      (final list?, null) => l10n.linePriceBesideList(source, _amountText(list, format, currency)),
      (final list?, final percent?) => l10n.linePriceLessPercent(
        source,
        _amountText(list, format, currency),
        format.ratePercent(percent),
      ),
    },
    explanation: price.source.configured ? _whyText(l10n, format, price, unitPrice: unitPrice, currency: currency) : null,
  );
}

/// What a tap on a configured price explains, read from what the line itself keeps and never worked out again: the
/// price used, the list price it replaced, and since when it is agreed with the customer.
String _whyText(
  AppLocalizations l10n,
  AppFormat format,
  LinePrice price, {
  required String unitPrice,
  required String currency,
}) => [
  l10n.linePriceWhyUsed(_amountText(unitPrice, format, currency)),
  if (price.listBeside(unitPrice) case final list?) l10n.linePriceWhyList(_amountText(list, format, currency)),
  if (price.agreedFrom case final day?) l10n.linePriceWhySince(format.calendarDay(day)),
].join('\n');

/// The price fact of a saved [line] on its document's page; none for a line that names nothing of the catalogue and
/// has no configured price.
List<LineFact> savedLinePriceFacts(
  AppLocalizations l10n,
  AppFormat format,
  StandaloneLine line, {
  required String currency,
  required String key,
}) => [
  if (line.isGoods || line.price?.source != LinePriceSource.none)
    ?_linePriceFact(l10n, format, line.price, unitPrice: line.unitPrice, currency: currency, key: key),
];

/// The lines whose price moved, each with both prices as money.
String _linePriceChangesText(
  AppLocalizations l10n,
  List<LinePriceChange> changes,
  AppFormat format, {
  String? currency,
}) {
  final code = currency ?? format.currencyCode;
  return [
    for (final c in changes)
      switch (c.now) {
        final now? => l10n.linePriceMoved('${c.line}', _amountText(c.saved, format, code), _amountText(now, format, code)),
        null => l10n.linePriceGone('${c.line}', _amountText(c.saved, format, code)),
      },
  ].join('; ');
}

/// The refusal of a confirmation or a sending whose configured prices moved, from the [facts] the server named.
String linePricesRefusalText(AppLocalizations l10n, List<String> facts, AppFormat format) =>
    l10n.linePricesChangedRefusal(_linePriceChangesText(l10n, [for (final f in facts) ?LinePriceChange.parse(f)], format));

/// [decimal] as money of [currency]; a dash for a price that is none yet, and the text itself when it is no amount.
String _amountText(String decimal, AppFormat format, String currency) =>
    switch (currency.isEmpty ? null : textToMinor(decimal, currency)) {
      final minor? => format.money(minor, currency: currency),
      null => decimal.isEmpty ? '–' : decimal,
    };

/// Under a line's price: the way from a typed or an accepted price to the configured one, and what is wrong with reading
/// it; nothing at all while the price is the configured one. An invoice line has no configured price, so there only the
/// problem is said.
class LinePriceNote extends StatelessWidget {
  const LinePriceNote({
    super.key,
    required this.index,
    required this.line,
    required this.pricing,
    required this.enabled,
  });

  final int index;
  final StandaloneLineForm line;
  final LinePricing? pricing;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final problem = line.priceProblem;
    final typed = line.priced?.source == LinePriceSource.manual;
    final prices = pricing;
    final offersReset = prices != null && (typed || prices.keepsAccepted(line) || problem != null);
    if (!line.sells || (!offersReset && problem == null)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (problem != null)
          Text(
            switch (problem) {
              LinePriceProblem.unread => l10n.linePriceUnread,
              LinePriceProblem.nothingToTake => l10n.linePriceNothingToTake,
            },
            key: ValueKey('standalone-line-$index-price-problem'),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
          ),
        if (offersReset)
          TextButton.icon(
            key: ValueKey('standalone-line-$index-price-reset'),
            onPressed: enabled ? () => unawaited(prices.ask(line, replace: true)) : null,
            icon: const Icon(Icons.restart_alt),
            label: Text(l10n.linePriceReset),
          ),
      ],
    );
  }
}
