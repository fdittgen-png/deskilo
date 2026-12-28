// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- the till's quick keys: the items as a grid of keys, each in the colour its item settings give it, under the
// category chips the items' till categories make, in the order of the business's list (#4530). The keys without a
// category are under "All" only.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/edge_fade_scroll.dart';
import '../../../core/ui/loading_view.dart';
import '../domain/counter_till.dart';
import 'till_key_face.dart';
import 'till_text.dart';

export 'till_key_face.dart' show tillKeyLabel;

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
  const TillKeys({super.key, required this.items, required this.onTap, required this.nothing, this.header, this.scrollsWhole = false});

  /// What stands over the categories, such as the till's scan field.
  final Widget? header;

  /// Whether the header and the categories scroll with the keys: on a phone, whose keyboard leaves no room for both.
  final bool scrollsWhole;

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
      loading: () => _underHeader(const LoadingView()),
      error: (e, _) => _underHeader(Center(child: Text(tillProblemText(l10n, e), textAlign: TextAlign.center))),
      data: (list) {
        if (list.isEmpty) return _underHeader(Center(child: SingleChildScrollView(child: widget.nothing)));
        final categories = _tillCategories(list);
        // a category that went away (the keys were read again) is not kept
        final shown = categories.contains(_category) ? _category : null;
        final keys = [for (final k in list) if (shown == null || k.category?.trim() == shown) k];
        // the categories, and the quick keys' help symbol at the end of their row
        final chips = Row(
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
        );
        final empty = list.any((k) => k.canBeSold) ? null : widget.nothing;
        return LayoutBuilder(
          builder: (context, box) {
            final delegate = _grid(context, list, box.maxWidth);
            // recorder-key-exempt: hands the callback on; the button inside carries till-key-<id>
            Widget keyAt(BuildContext context, int i) => _Key(item: keys[i], onTap: widget.onTap);
            if (widget.scrollsWhole) {
              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: Column(children: [?widget.header, ?empty, chips])),
                  SliverPadding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    sliver: SliverGrid.builder(gridDelegate: delegate, itemCount: keys.length, itemBuilder: keyAt),
                  ),
                ],
              );
            }
            return Column(
              children: [
                ?widget.header,
                ?empty,
                chips,
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    gridDelegate: delegate,
                    itemCount: keys.length,
                    itemBuilder: keyAt,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// [child] in the place of the keys, under the header.
  Widget _underHeader(Widget child) => widget.header == null ? child : Column(children: [widget.header!, Expanded(child: child)]);

  /// The grid of the keys in [width] pixels: keys of 160 at most, and fewer of them in a row where the widest price of
  /// [list] needs it, so that every price stands whole on one line. They are taller at a larger text size.
  SliverGridDelegate _grid(BuildContext context, List<TillKey> list, double width) {
    const gap = AppSpacing.sm;
    final room = math.max(1.0, width - 2 * AppSpacing.md);
    var columns = math.max(1, (room / (_widest + gap)).ceil());
    // the longest amounts are the widest or nearly so: only they and the weighed ones are measured
    final sold = [for (final k in list) if (k.grossMinor != null) k];
    final longest = sold.fold(0, (n, k) => math.max(n, '${k.grossMinor}'.length));
    final price = [for (final k in sold) if (k.weighed || '${k.grossMinor}'.length >= longest) tillPriceWidth(context, k)].fold(0.0, math.max);
    while (columns > 1 && (room - (columns - 1) * gap) / columns < tillKeyWidthFor(price)) {
      columns--;
    }
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: columns,
      mainAxisExtent: math.max(_height, MediaQuery.textScalerOf(context).scale(_height)),
      mainAxisSpacing: gap,
      crossAxisSpacing: gap,
    );
  }
}

/// The widest a key is, and how high at the usual text size.
const double _widest = 160, _height = 64;

/// The key of [item] in the generated grid.
class _Key extends StatelessWidget {
  const _Key({required this.item, required this.onTap});

  final TillKey item;
  final void Function(TillKey) onTap;

  @override
  Widget build(BuildContext context) =>
      TillItemKey(buttonKey: ValueKey('till-key-${item.id}'), item: item, colour: _tillKeyColour(item.colour), onPressed: () => onTap(item));
}
