// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rows of a records table as cards: on a phone, and in a window too
// narrow for the columns that stay to the last. There is one scroll, as over
// the rows of a table: the page's own part scrolls away with the cards, the
// filter and the actions on the selection stay above them.
import 'package:flutter/material.dart';

import '../../l10n/context_l10n.dart';
import '../../theme/app_spacing.dart';
import 'records_table_controller.dart';
import 'records_table_parts.dart';
import 'records_table_reveal.dart';
import 'records_table_served.dart';

/// The rows [controller] shows, each as a card.
class RecordsCards<T> extends StatelessWidget {
  const RecordsCards({
    required this.controller,
    required this.place,
    required this.cards,
    required this.above,
    required this.toolbar,
    required this.bar,
    required this.fills,
    required this.selectable,
    required this.cardOf,
    required this.actOf,
    required this.onOpen,
    this.end,
    super.key,
  });

  /// What stands under the last card of a table a server holds the rows of.
  final RecordsEnd? end;

  final RecordsController<T> controller;

  /// The keyboard of the table, which stands on the card of the row the arrows stood on, and what brings a card into view.
  final RecordsPlace place;
  final RowReveal cards;

  /// The page's own part above the records.
  final Widget? above;
  final Widget toolbar;

  /// The actions on the selection; null while nothing is selected.
  final Widget? bar;

  /// Whether the cards fill a height they are given, and scroll; otherwise they are as high as they are and the page
  /// around them scrolls.
  final bool fills;
  final bool selectable;
  final Widget Function(BuildContext context, T row) cardOf;
  final Widget Function(BuildContext context, T row)? actOf;
  final void Function(T row) onOpen;

  Widget _card(BuildContext context, int index, T row) {
    final key = controller.keyOf(row);
    return KeyedSubtree(
      key: cards.keyOf(key),
      child: RowAsCard(
        rowKey: key,
        words: cardOf(context, row),
        act: actOf?.call(context, row),
        onOpen: () => onOpen(row),
        selected: controller.selected.contains(key),
        onTick: selectable ? (on) => controller.tick(key, on: on) : null,
        focusNode: index == controller.focused ? place.focus : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = controller.shown;
    const padding = EdgeInsets.all(AppSpacing.md);
    if (!fills) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?above,
          toolbar,
          ?bar,
          Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.sm,
              children: [for (final (i, r) in shown.indexed) _card(context, i, r)],
            ),
          ),
          ?end,
        ],
      );
    }
    Widget between(BuildContext _, int _) => const SizedBox(height: AppSpacing.sm);
    // the end is the last of them, where there is one
    final count = shown.length + (end == null ? 0 : 1);
    Widget cardAt(BuildContext context, int i) => i == shown.length ? end! : _card(context, i, shown[i]);
    final page = above;
    if (page == null) {
      return Column(
        children: [
          toolbar,
          ?bar,
          Expanded(
            child: _watched(
              ListView.separated(
                padding: padding,
                itemCount: count,
                separatorBuilder: between,
                itemBuilder: cardAt,
              ),
            ),
          ),
        ],
      );
    }
    return _watched(CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: page),
        PinnedHeaderSliver(
          child: ColoredBox(
            color: recordsGround(context),
            child: Column(mainAxisSize: MainAxisSize.min, children: [toolbar, ?bar]),
          ),
        ),
        SliverPadding(
          padding: padding,
          sliver: SliverList.separated(itemCount: count, separatorBuilder: between, itemBuilder: cardAt),
        ),
      ],
    ));
  }

  /// The scroll of the [cards], which asks for the next part near its end.
  Widget _watched(Widget cards) => end?.watching(cards) ?? cards;
}

/// A row as a card, on a phone: its [words], which open it, its own [act]
/// under them, and its tick beside them where rows are selected.
class RowAsCard extends StatelessWidget {
  const RowAsCard({
    required this.rowKey,
    required this.words,
    required this.act,
    required this.onOpen,
    required this.selected,
    required this.onTick,
    this.focusNode,
    super.key,
  });

  final String rowKey;
  final Widget words;
  final Widget? act;
  final VoidCallback onOpen;
  final bool selected;

  /// Null in a table whose rows are not selected.
  final ValueChanged<bool>? onTick;

  /// The keyboard of the table, on the one card that takes it over from a row.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final tick = onTick;
    // The card's words name its tap; its tick is a visible box beside it.
    final tap = MergeSemantics(
      child: InkWell(
        key: ValueKey('records-card-$rowKey'),
        focusNode: focusNode,
        onTap: onOpen,
        // parity: records-card-tick
        onLongPress: tick == null ? null : () => tick(!selected),
        child: words,
      ),
    );
    final card = switch (act) {
      null => tap,
      final act => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tap,
          Align(alignment: AlignmentDirectional.centerEnd, child: act),
        ],
      ),
    };
    if (tick == null) return card;
    return Row(
      children: [
        Checkbox(
          key: ValueKey('records-card-tick-$rowKey'),
          semanticLabel: context.l10n.recordsSelectRow,
          value: selected,
          onChanged: (v) => tick(v ?? false),
        ),
        Expanded(child: card),
      ],
    );
  }
}
