// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The configured prices of a quotation's or an order's lines while they are edited: when one is asked for, and what is
// done with the server's answer. The rules are the server's; the editor only asks again when something the price depends
// on changes, never replaces a price typed by hand unless told to, and says a price it could not read. A standalone
// invoice has no such pricing: its lines are filled in as before.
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
/// answer stands (nobody yet, today, the business's currency).
typedef PricedDocument = ({String? memberId, DateTime? onDate, String? currency});

/// Why the configured price of a line is not in its field.
enum LinePriceProblem {
  /// It could not be read.
  unread,

  /// It was asked for in place of a typed one, and none is configured.
  nothingToTake,
}

/// Asks for the configured prices of one document's lines and puts them into their forms.
class LinePricing {
  LinePricing({
    required this.read,
    required this.document,
    required this.format,
    required this.currency,
    required this.changed,
    this.keeps = _none,
  }) : _last = document();

  static bool _none(StandaloneLineForm line) => false;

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

  /// Whether a line keeps its price when the document changes: one the customer already accepted.
  final bool Function(StandaloneLineForm line) keeps;

  /// The document the prices were last asked for.
  PricedDocument _last;
  bool _closed = false;

  /// Ignores every answer still to come: the editor is gone.
  void close() => _closed = true;

  String get _currency => document().currency ?? currency;

  /// Asks again for every line of [lines] whose price is configured, when the customer, the date or the currency of the
  /// document changed since the last time.
  void documentChanged(List<StandaloneLineForm> lines) {
    final now = document();
    if (now == _last) return;
    _last = now;
    for (final line in lines) {
      if (line.sells && !keeps(line)) unawaited(ask(line));
    }
  }

  /// Puts the configured price of [line]'s item or service into it. A price typed by hand stays, unless [replaceTyped]:
  /// then it is replaced, or kept with [LinePriceProblem.nothingToTake] when none is configured.
  Future<void> ask(StandaloneLineForm line, {bool replaceTyped = false}) async {
    final item = line.itemId ?? line.serviceId;
    line.priceProblem = null;
    if (item == null) return;
    final typed = line.priced?.source == LinePriceSource.manual;
    if (typed && !replaceTyped) return;
    final about = document();
    final unit = line.goodsUnit?.code ?? line.unit;
    // what the price is for: another item, variant or unit makes the price in the field a wrong one
    final subject = (item, line.variantId, unit);
    final request = ++line.priceRequest;
    ConfiguredLinePrice? answer;
    try {
      answer = await read(
        LinePriceQuestion(
          itemId: item,
          unit: unit,
          memberId: about.memberId,
          variantId: line.variantId,
          quantity: line.quantityField.text.trim(),
          onDate: about.onDate,
          currency: about.currency,
        ),
      );
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'a configured line price could not be read', error: e, stackTrace: st);
    }
    // a later question, a price typed meanwhile or a line removed makes this answer out of date
    if (_closed || line.priceRequest != request) return;
    if (answer == null) {
      line.priceProblem = LinePriceProblem.unread;
      if (!typed && line.pricedFor != subject) line.dropConfiguredPrice();
    } else if (answer.unitPrice case final price?) {
      line.takeConfiguredPrice(_text(price), gross: answer.gross, price: answer.price, subject: subject);
    } else if (typed) {
      line.priceProblem = LinePriceProblem.nothingToTake;
    } else {
      line.dropConfiguredPrice();
    }
    changed();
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
      final same = line.gross == kept.grossPrice && num.tryParse(shown) == num.tryParse(kept.unitPrice);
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
      ?linePriceFact(l10n, format(), line.priced, unitPrice: _shown(line), currency: _currency, key: key),
  ];

  /// What to say of a save that kept the draft: which prices it changed, or that a price the server chose could not be
  /// read back (all of [saved], or one line of it); null when what is shown is what was saved.
  String? afterSave(AppLocalizations l10n, List<StandaloneLineForm> lines, List<StandaloneLine>? saved) {
    final read = {for (final s in saved ?? const <StandaloneLine>[]) ?s.lineId};
    final unseen = lines.any((l) => l.sells && l.priced?.source != LinePriceSource.manual && !read.contains(l.lineId));
    final moved = takeSaved(lines, saved ?? const []);
    if (unseen) return l10n.linePricesUnchecked;
    return moved.isEmpty ? null : l10n.linePricesTaken(linePriceChangesText(l10n, moved, format(), currency: _currency));
  }
}

/// Where a line's price comes from, with its list price and the percentage taken off it when they differ from
/// [unitPrice]; null when the server did not say.
LineFact? linePriceFact(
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
    LinePriceSource.promo => l10n.linePricePromo,
    LinePriceSource.list => l10n.linePriceList,
    LinePriceSource.manual => l10n.linePriceManual,
    LinePriceSource.none => l10n.linePriceNone,
  };
  final list = price.listBeside(unitPrice);
  final percent = num.tryParse(price.discountPercent ?? '');
  return LineFact(
    key: key,
    icon: Icons.sell_outlined,
    text: switch ((list, percent)) {
      (null, _) => source,
      (final list?, null) => l10n.linePriceBesideList(source, _money(list, format, currency)),
      (final list?, final percent?) => l10n.linePriceLessPercent(
        source,
        _money(list, format, currency),
        format.ratePercent(percent),
      ),
    },
  );
}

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
    ?linePriceFact(l10n, format, line.price, unitPrice: line.unitPrice, currency: currency, key: key),
];

/// The lines whose price moved, each with both prices as money.
String linePriceChangesText(
  AppLocalizations l10n,
  List<LinePriceChange> changes,
  AppFormat format, {
  String? currency,
}) {
  final code = currency ?? format.currencyCode;
  return [
    for (final c in changes)
      switch (c.now) {
        final now? => l10n.linePriceMoved('${c.line}', _money(c.saved, format, code), _money(now, format, code)),
        null => l10n.linePriceGone('${c.line}', _money(c.saved, format, code)),
      },
  ].join('; ');
}

/// The refusal of a confirmation or a sending whose configured prices moved, from the [facts] the server named.
String linePricesRefusalText(AppLocalizations l10n, List<String> facts, AppFormat format) =>
    l10n.linePricesChangedRefusal(linePriceChangesText(l10n, [for (final f in facts) ?LinePriceChange.parse(f)], format));

/// [decimal] as money of [currency]; a dash for a price that is none yet, and the text itself when it is no amount.
String _money(String decimal, AppFormat format, String currency) =>
    switch (currency.isEmpty ? null : textToMinor(decimal, currency)) {
      final minor? => format.money(minor, currency: currency),
      null => decimal.isEmpty ? '–' : decimal,
    };

/// Under a line's price: the way back from a typed price to the configured one, and what is wrong with reading it;
/// nothing at all while the price is the configured one.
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
  final LinePricing pricing;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final problem = line.priceProblem;
    final typed = line.priced?.source == LinePriceSource.manual;
    if (!line.sells || (!typed && problem == null)) return const SizedBox.shrink();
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
        TextButton.icon(
          key: ValueKey('standalone-line-$index-price-reset'),
          onPressed: enabled ? () => unawaited(pricing.ask(line, replaceTyped: true)) : null,
          icon: const Icon(Icons.restart_alt),
          label: Text(l10n.linePriceReset),
        ),
      ],
    );
  }
}
