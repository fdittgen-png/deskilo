// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands on a key of the till, painted whole. The price of an item is never cut: the padding of its key gives way
// first, then the name gets shorter, then the amount and its unit take a line each, and only then its letters get smaller,
// never under ten pixels. The words of a function or a tool break between words and not inside one.
import 'dart:math' as math;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/item_price.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../domain/counter_till.dart';
import '../domain/till_pay_place.dart';
import 'standalone/line_unit_text.dart' show lineUnitName;
import 'widgets/purchase_labels.dart';

/// The smallest letters a price or a key's words are painted in.
const double _smallest = 10;

/// The padding left at each side of a key once it has given way.
const double _leastPadding = 4;

/// The padding of a phone's keys: a phone has no room for the wide one of a button.
const double _phonePadding = 8;

/// The width of [text] on one line.
double _widthOf(String text, TextStyle style, TextScaler scaler, TextDirection direction) {
  final painter = TextPainter(text: TextSpan(text: text, style: style), textScaler: scaler, textDirection: direction, maxLines: 1)..layout();
  final width = painter.width;
  painter.dispose();
  return width.ceilToDouble();
}

/// Whether the window is a phone's.
bool _onPhone(BuildContext context) {
  final window = MediaQuery.sizeOf(context);
  return tillOnPhone(width: window.width, height: window.height);
}

/// The style of a key [width] wide whose content needs [needed]: the button's own while that leaves the room, else with
/// less padding at the sides.
ButtonStyle? _roomFor(BuildContext context, double width, double needed) {
  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
  final own = ButtonStyleButton.scaledPadding(
    const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
    const EdgeInsets.symmetric(horizontal: AppSpacing.md),
    const EdgeInsets.symmetric(horizontal: AppSpacing.xs + AppSpacing.xxs),
    scale,
  ).horizontal / 2;
  final most = _onPhone(context) ? math.min(own, _phonePadding) : own;
  final side = ((width - needed) / 2).clamp(_leastPadding, most);
  if (side >= own) return null;
  return ButtonStyle(padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: side)));
}

/// The price of [item] in words, whole and as its amount and its unit apart; null for an item without a price.
({String whole, List<String> parts})? _priceOf(BuildContext context, TillKey item) {
  final price = item.grossMinor;
  if (price == null || item.currency.isEmpty) return null;
  final l10n = context.l10n;
  final amount = appFormatOf(context).moneyIn(item.currency).formatMinor(price);
  final whole = ItemPrice.cell(l10n, price, (_) => item.weighed ? l10n.tillKeyPrice(amount, lineUnitName(l10n, code: item.unit)) : amount);
  final at = whole.indexOf(amount);
  if (at < 0 || whole == amount) return (whole: whole, parts: [whole]);
  final parts = [whole.substring(0, at).trim(), amount, whole.substring(at + amount.length).trim()];
  return (whole: whole, parts: [for (final p in parts) if (p.isNotEmpty) p]);
}

/// The style a price is measured and painted in: the small one of the theme, in the colour of its key.
TextStyle _priceStyle(BuildContext context) {
  final on = DefaultTextStyle.of(context).style;
  return on.merge(Theme.of(context).textTheme.labelSmall).copyWith(color: on.color);
}

/// How wide the price of [item] is on one line, as the reader sees it; 0 for an item without one.
double tillPriceWidth(BuildContext context, TillKey item) {
  final price = _priceOf(context, item);
  return price == null ? 0 : _widthOf(price.whole, _priceStyle(context), MediaQuery.textScalerOf(context), Directionality.of(context));
}

/// The least width of a generated key whose widest price is [price] wide.
double tillKeyWidthFor(double price) => price + 2 * _leastPadding;

/// The white space between a currency's sign and its figures, before or after them.
final _beforeOrAfterFigures = RegExp(r'(?<=\d)\s+(?=\D)|(?<=\D)\s+(?=\d)');

/// The lines of a price in [width] pixels, and how much smaller its letters are: whole on one line where that fits, else
/// the amount and the unit apart; an amount still too wide in the smallest letters stands apart from its currency.
({List<String> lines, double factor}) _priceLines(({String whole, List<String> parts}) price, double width, TextStyle style, TextScaler scaler, TextDirection direction) {
  double widest(List<String> lines) => lines.fold(0.0, (w, l) => math.max(w, _widthOf(l, style, scaler, direction)));
  if (widest([price.whole]) <= width) return (lines: [price.whole], factor: 1);
  final floor = math.min(1.0, _smallest / scaler.scale(style.fontSize!));
  double fits(List<String> lines) => math.min(1.0, width / widest(lines));
  final two = fits(price.parts);
  if (two >= floor) return (lines: price.parts, factor: two);
  final apart = [for (final p in price.parts) ...RegExp(r'\d').hasMatch(p) ? p.split(_beforeOrAfterFigures) : [p]];
  return (lines: apart, factor: math.max(floor, fits(apart)));
}

/// A till key's words: the item's name and, for an item that shows its stock, how many are in stock; its price for one unit
/// when the till knows it, and "By weight" on an item weighed before it is rung up. A line each, the price always whole.
Widget tillKeyLabel(BuildContext context, TillKey item) {
  final l10n = context.l10n;
  final small = Theme.of(context).textTheme.labelSmall;
  final stock = item.inStock;
  final parsed = stock == null ? null : ExactQuantity.tryParse(stock).value;
  final price = _priceOf(context, item);
  // a line each, smaller where the key is too narrow for it
  Widget line(String text, String key) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, key: ValueKey('$key-${item.id}'), style: small, maxLines: 1, softWrap: false, textAlign: TextAlign.center),
  );
  final more = [
    if (item.hasVariants) line(l10n.tillKeyVariants, 'till-key-variants'),
    if (item.weighed) line(l10n.tillWeighByWeight, 'till-key-weighed'),
    if (parsed != null)
      line(l10n.tillKeyInStock(quantityWithUnit(l10n, parsed, item.unit, shown: appFormatOf(context).shownQuantity(parsed))), 'till-key-stock'),
  ];
  return _ItemFace(item: item, price: price, more: more);
}

/// The face of an item key ([tillKeyLabel]) in the room its key leaves.
class _ItemFace extends StatelessWidget {
  const _ItemFace({required this.item, required this.price, required this.more});

  final TillKey item;
  final ({String whole, List<String> parts})? price;

  /// The lines under the price.
  final List<Widget> more;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scaler = MediaQuery.textScalerOf(context);
      final direction = Directionality.of(context);
      final own = DefaultTextStyle.of(context).style;
      final width = box.maxWidth;
      Widget name(int lines) => Text(item.name, maxLines: lines, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center);
      if (price == null && more.isEmpty) return name(2);
      Widget? priced;
      var priceHeight = 0.0;
      if (price case final p?) {
        final style = _priceStyle(context);
        final (:lines, :factor) = width.isFinite ? _priceLines(p, width, style, scaler, direction) : (lines: [p.whole], factor: 1.0);
        final fitted = factor == 1 ? style : style.apply(fontSizeFactor: factor);
        final text = lines.join('\n');
        final painter = TextPainter(text: TextSpan(text: text, style: fitted), textScaler: scaler, textDirection: direction)..layout();
        priceHeight = painter.height.ceilToDouble();
        painter.dispose();
        priced = Text(
          text,
          key: ValueKey('till-key-price-${item.id}'),
          semanticsLabel: p.whole,
          style: fitted,
          maxLines: lines.length,
          softWrap: false,
          overflow: TextOverflow.visible,
          textAlign: TextAlign.center,
        );
      }
      double lineOf(TextStyle? style) => scaler.scale(style?.fontSize ?? 14) * (style?.height ?? 1.4);
      final nameLine = lineOf(own), moreHeight = more.length * lineOf(Theme.of(context).textTheme.labelSmall);
      final room = box.maxHeight - priceHeight - moreHeight;
      if (!box.maxHeight.isFinite || room >= nameLine) {
        // the name takes a second line only where the rest of the key keeps its size
        return Column(mainAxisSize: MainAxisSize.min, children: [name(room >= 2 * nameLine ? 2 : 1), ?priced, ...more]);
      }
      // too low for all: the price keeps its letters, the lines around it get smaller
      Widget smaller(List<Widget> lines) => Flexible(
        flex: lines.length,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(width: width.isFinite ? width : null, child: Column(mainAxisSize: MainAxisSize.min, children: lines)),
        ),
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [smaller([name(1)]), ?priced, if (more.isNotEmpty) smaller(more)],
      );
    },
  );
}

/// The key that rings up [item], coloured as its settings say: as wide as it is given, with as much padding as its price
/// leaves.
class TillItemKey extends StatelessWidget {
  const TillItemKey({super.key, required this.buttonKey, required this.item, required this.onPressed, this.colour});

  /// The key of the button itself, which the recorder and the tests know it by.
  final Key buttonKey;
  final TillKey item;
  final VoidCallback? onPressed;

  /// The colour the item was given, if any.
  final Color? colour;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final style = _roomFor(context, box.maxWidth, tillPriceWidth(context, item));
      final face = Builder(builder: (context) => tillKeyLabel(context, item));
      final fill = colour;
      if (fill == null) return FilledButton.tonal(key: buttonKey, style: style, onPressed: onPressed, child: face);
      // the label stays readable on whatever colour the item was given
      final on = ThemeData.estimateBrightnessForColor(fill) == Brightness.dark ? Colors.white : Colors.black;
      final coloured = FilledButton.styleFrom(backgroundColor: fill, foregroundColor: on);
      return FilledButton(key: buttonKey, style: style?.merge(coloured) ?? coloured, onPressed: onPressed, child: face);
    },
  );
}

/// How a key with words looks.
enum TillWordsLook { filled, tonal, outlined }

/// A key of the till with [words] on it, whole: a function, a page, a tool.
class TillWordsKey extends StatelessWidget {
  const TillWordsKey({super.key, required this.buttonKey, required this.words, required this.onPressed, this.look = TillWordsLook.filled, this.under});

  /// The key of the button itself, which the recorder and the tests know it by.
  final Key buttonKey;
  final String words;
  final VoidCallback? onPressed;
  final TillWordsLook look;

  /// A line under the words, such as what is typed on the keypad.
  final Widget? under;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final longest = _longestWord(context, words, Theme.of(context).textTheme.labelLarge ?? DefaultTextStyle.of(context).style);
      final style = _roomFor(context, box.maxWidth, longest);
      final face = under == null
          ? TillWords(words)
          : Column(mainAxisSize: MainAxisSize.min, children: [Flexible(child: TillWords(words)), under!]);
      return switch (look) {
        TillWordsLook.filled => FilledButton(key: buttonKey, style: style, onPressed: onPressed, child: face),
        TillWordsLook.tonal => FilledButton.tonal(key: buttonKey, style: style, onPressed: onPressed, child: face),
        TillWordsLook.outlined => OutlinedButton(key: buttonKey, style: style, onPressed: onPressed, child: face),
      };
    },
  );
}

/// The width of the widest word of [words] in [style].
double _longestWord(BuildContext context, String words, TextStyle style) => words
    .split(RegExp(r'\s+'))
    .fold(0.0, (w, word) => math.max(w, _widthOf(word, style, MediaQuery.textScalerOf(context), Directionality.of(context))));

/// [words] painted whole in the room of a key: on two lines at most where that fits, broken between words, in letters
/// that get smaller down to ten pixels before a word is broken.
class TillWords extends StatelessWidget {
  const TillWords(this.words, {super.key});

  final String words;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (!box.maxWidth.isFinite) return Text(words, textAlign: TextAlign.center);
      final style = DefaultTextStyle.of(context).style;
      final scaler = MediaQuery.textScalerOf(context);
      final longest = _longestWord(context, words, style);
      final own = style.fontSize ?? 14;
      final floor = math.min(1.0, _smallest / scaler.scale(own));
      bool fits(double factor, int lines) {
        if (longest * factor > box.maxWidth) return false;
        final painter = TextPainter(
          text: TextSpan(text: words, style: style.apply(fontSizeFactor: factor)),
          textAlign: TextAlign.center, textScaler: scaler, textDirection: Directionality.of(context), maxLines: lines,
        )..layout(maxWidth: box.maxWidth);
        final whole = !painter.didExceedMaxLines && painter.height <= box.maxHeight;
        painter.dispose();
        return whole;
      }

      final steps = [for (var f = 1.0; f > floor; f -= 0.05) f, floor];
      final factor = steps.where((f) => fits(f, 2)).firstOrNull ?? steps.where((f) => fits(f, 4)).firstOrNull ?? floor;
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: box.maxWidth),
          child: Text(words, textAlign: TextAlign.center, style: factor == 1 ? null : style.apply(fontSizeFactor: factor)),
        ),
      );
    },
  );
}
