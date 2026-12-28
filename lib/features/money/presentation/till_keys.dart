// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- the till's quick keys: the items as a grid of keys, each in the colour its item settings give it, under the
// category chips the items' till categories make, in the order of the business's list (#4530). The keys without a
// category are under "All" only.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/item_price.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/edge_fade_scroll.dart';
import '../../../core/ui/loading_view.dart';
import '../domain/counter_till.dart';
import 'standalone/line_unit_text.dart' show lineUnitName;
import 'till_text.dart';

/// A colour typed `#rrggbb` as the settings keep it, or null when it is not one.
Color? _tillKeyColour(String? hex) {
  final m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(hex ?? '');
  if (m == null) return null;
  final rgb = int.parse(m[1]!, radix: 16);
  return Color.fromARGB(255, (rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF);
}

/// The categories of [keys], each once: in the order of the business's list, then the ones it does not order by name.
List<String> _tillCategories(List<TillKey> keys) {
  final order = <String, int?>{};
  for (final k in keys) {
    final c = k.category?.trim();
    if (c != null && c.isNotEmpty) order[c] ??= k.categoryOrder;
  }
  return order.keys.toList()
    ..sort((a, b) {
      final (x, y) = (order[a], order[b]);
      if (x != null && y != null && x != y) return x.compareTo(y);
      if ((x == null) != (y == null)) return x == null ? 1 : -1;
      return a.compareTo(b);
    });
}

/// The items as a grid of keys under their categories; [nothing] stands in its place where there is no item, and over it
/// where no key can be sold.
class TillKeys extends StatefulWidget {
  const TillKeys({super.key, required this.items, required this.onTap, required this.nothing});

  /// What the till says while nothing can be sold.
  final Widget nothing;

  final AsyncValue<List<TillKey>> items;
  final void Function(TillKey) onTap;

  @override
  State<TillKeys> createState() => _TillKeysState();
}

class _TillKeysState extends State<TillKeys> {
  /// The category shown; null is every key.
  String? _category;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return widget.items.when(
      loading: () => const LoadingView(),
      error: (e, _) => Center(child: Text(tillProblemText(l10n, e), textAlign: TextAlign.center)),
      data: (list) {
        if (list.isEmpty) return Center(child: SingleChildScrollView(child: widget.nothing));
        final categories = _tillCategories(list);
        // a category that went away (the keys were read again) is not kept
        final shown = categories.contains(_category) ? _category : null;
        final keys = [for (final k in list) if (shown == null || k.category?.trim() == shown) k];
        return Column(
          children: [
            if (!list.any((k) => k.canBeSold)) widget.nothing,
            // the categories, and the quick keys' help symbol at the end of their row
            Row(
              children: [
                Expanded(
                  child: categories.isEmpty
                      ? const SizedBox.shrink()
                      : EdgeFadeScroll(
                          key: const ValueKey('till-categories'),
                          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                          child: Row(
                            children: [
                              for (final c in [null, ...categories])
                                Padding(
                                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                                  child: ChoiceChip(
                                    key: ValueKey('till-category-${c ?? 'all'}'),
                                    label: Text(c ?? l10n.tillCategoryAll),
                                    selected: shown == c,
                                    onSelected: (_) => setState(() => _category = c),
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
                HelpDot(l10n.tillKeysTitle, anchor: MoneyHelpAnchor.moneyTillKeys),
              ],
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(AppSpacing.md),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 160,
                  mainAxisExtent: 64,
                  mainAxisSpacing: AppSpacing.sm,
                  crossAxisSpacing: AppSpacing.sm,
                ),
                itemCount: keys.length,
                // recorder-key-exempt: hands the callback on; the button inside carries till-key-<id>
                itemBuilder: (context, i) => _Key(item: keys[i], onTap: widget.onTap),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// #4520 -- a till key's words: the item's name and, for an item that shows its stock, how many are in stock; #4820 --
/// its price for one unit when the till knows it, and "By weight" on an item weighed before it is rung up. A line each.
Widget tillKeyLabel(BuildContext context, TillKey item) {
  final l10n = context.l10n;
  final small = Theme.of(context).textTheme.labelSmall;
  final name = Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center);
  final stock = item.inStock;
  final parsed = stock == null ? null : ExactQuantity.tryParse(stock).value;
  final price = item.grossMinor;
  final priced = price != null && item.currency.isNotEmpty;
  if (parsed == null && !priced && !item.weighed && !item.hasVariants) return name;
  final amount = priced ? appFormatOf(context).moneyIn(item.currency).formatMinor(price) : '';
  // a key keeps its height: its lines get smaller rather than spill out of it
  return LayoutBuilder(builder: (context, box) => FittedBox(
    fit: BoxFit.scaleDown,
    child: SizedBox(width: box.maxWidth.isFinite ? box.maxWidth : null, child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      name,
      if (priced)
        Text(
          ItemPrice.cell(
            l10n,
            price,
            (_) => item.weighed ? l10n.tillKeyPrice(amount, lineUnitName(l10n, code: item.unit)) : amount,
          ),
          key: ValueKey('till-key-price-${item.id}'),
          style: small,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        ),
      if (item.hasVariants)
        Text(l10n.tillKeyVariants, key: ValueKey('till-key-variants-${item.id}'), style: small, textAlign: TextAlign.center),
      if (item.weighed)
        Text(l10n.tillWeighByWeight, key: ValueKey('till-key-weighed-${item.id}'), style: small, textAlign: TextAlign.center),
      if (parsed != null)
      Text(
        context.l10n.tillKeyInStock(appFormatOf(context).shownQuantity(parsed, unit: lineUnitName(l10n, code: item.unit))),
        key: ValueKey('till-key-stock-${item.id}'),
        style: Theme.of(context).textTheme.labelSmall,
        textAlign: TextAlign.center,
      ),
    ],
  ),
  )));
}

class _Key extends StatelessWidget {
  const _Key({required this.item, required this.onTap});

  final TillKey item;
  final void Function(TillKey) onTap;

  @override
  Widget build(BuildContext context) {
    final colour = _tillKeyColour(item.colour);
    final text = tillKeyLabel(context, item);
    final key = ValueKey('till-key-${item.id}');
    if (colour == null) return FilledButton.tonal(key: key, onPressed: () => onTap(item), child: text);
    // the label stays readable on whatever colour the item was given
    final on = ThemeData.estimateBrightnessForColor(colour) == Brightness.dark ? Colors.white : Colors.black;
    return FilledButton(
      key: key,
      style: FilledButton.styleFrom(backgroundColor: colour, foregroundColor: on),
      onPressed: () => onTap(item),
      child: text,
    );
  }
}
