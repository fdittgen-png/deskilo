// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands under the lines of "Enter what is on your shelves": what the last Confirm did, what is entered now, and
// Confirm; and what stands there instead of lines when nothing can be entered yet.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/inline_banner.dart';
import '../domain/stock_opening.dart';
import 'stock_opening_line.dart';

/// One sentence about the last Confirm: something was booked ([good]), or something was not.
typedef StockOpeningSaid = ({String text, bool good});

/// The sum of the page and Confirm.
class StockOpeningFoot extends StatelessWidget {
  const StockOpeningFoot({
    super.key,
    required this.said,
    required this.drafts,
    required this.typed,
    required this.currency,
    required this.onConfirm,
  });

  final List<StockOpeningSaid> said;
  final List<StockOpeningDraft> drafts;

  /// Tells that a field changed: the sum is made again.
  final Listenable typed;
  final String currency;

  /// Books what was entered; null while a request is on its way.
  final VoidCallback? onConfirm;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
    ),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, s) in said.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: InlineBanner(
                key: ValueKey('stock-opening-said-$i'),
                icon: s.good ? Icons.check_circle_outline : Icons.error_outline,
                text: s.text,
                severity: s.good ? InlineBannerSeverity.info : InlineBannerSeverity.error,
              ),
            ),
          if (drafts.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: ListenableBuilder(listenable: typed, builder: (context, _) => _sum(context)),
                ),
                const SizedBox(width: AppSpacing.md),
                FilledButton(
                  key: const ValueKey('stock-opening-confirm'),
                  onPressed: onConfirm,
                  child: Text(context.l10n.stockOpeningConfirm),
                ),
              ],
            ),
        ],
      ),
    ),
  );

  /// How many items are entered, what they are worth, and how many have no known cost.
  Widget _sum(BuildContext context) {
    final l10n = context.l10n;
    final fmt = appFormatOf(context);
    var entered = 0, unknown = 0, total = 0;
    for (final d in drafts) {
      final worth = stockOpeningWorth(d.item, d.typed, locale: fmt.locale, currency: currency);
      if (!worth.entered) continue;
      entered++;
      final minor = worth.totalMinor;
      minor == null ? unknown++ : total += minor;
    }
    return Wrap(
      spacing: AppSpacing.md,
      children: [
        Text(l10n.stockOpeningEntered(entered), key: const ValueKey('stock-opening-count')),
        if (entered > unknown)
          Text(
            l10n.stockOpeningValue(fmt.moneyIn(currency).formatMinor(total)),
            key: const ValueKey('stock-opening-value'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        if (unknown > 0) Text(l10n.stockOpeningWithoutCost(unknown), key: const ValueKey('stock-opening-unknown')),
      ],
    );
  }
}

/// What stands on the page when nothing can be entered yet: why, and the way on where there is one.
class StockOpeningInstead extends StatelessWidget {
  const StockOpeningInstead({super.key, required this.text, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    key: const ValueKey('stock-opening-instead'),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          if (action case final words?)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: FilledButton(
                key: const ValueKey('stock-opening-instead-action'),
                onPressed: onAction,
                child: Text(words),
              ),
            ),
        ],
      ),
    ),
  );
}
