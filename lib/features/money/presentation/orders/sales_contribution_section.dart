// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The closed line "Estimated contribution" of a quote's and an order's page. Closed it holds no figure, because a
// customer may stand beside the screen, and nothing was asked; opened it says what the document is estimated to earn
// and how that is made up, or what has no cost. Whoever may not see costs finds nothing.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/sales_contribution.dart';
import '../../providers/sales_contribution_providers.dart';
import '../widgets/purchase_labels.dart' show purchaseQuantityInUnit;

/// The unit that needs no word: a number alone is so many of the item.
const _piece = 'piece';

/// The estimate of the document [id]; the page shows it only where the document sells goods.
class SalesContributionSection extends ConsumerStatefulWidget {
  SalesContributionSection({required this.workspaceId, required this.source, required this.id})
    // another document in the same pane is another line, and starts closed
    : super(key: ValueKey('sales-contribution-${source.name}-$id'));

  final String workspaceId;
  final SalesContributionSource source;
  final String id;

  @override
  ConsumerState<SalesContributionSection> createState() => _SalesContributionSectionState();
}

class _SalesContributionSectionState extends ConsumerState<SalesContributionSection> {
  /// Its own memory: the tile would otherwise keep itself open in the page's and show the figures on the next visit.
  final _bucket = PageStorageBucket();
  bool _open = false;

  SalesContributionKey get _key => (workspaceId: widget.workspaceId, source: widget.source, id: widget.id);

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(maySeeContributionProvider)) return const SizedBox.shrink();
    // read only while it is open: closing lets the figures go, and opening asks again
    final read = _open ? ref.watch(salesContributionProvider(_key)) : null;
    if (read != null && read.hasValue && !read.hasError && read.value == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: KitCard(
        key: const ValueKey('sales-contribution'),
        padding: EdgeInsets.zero,
        child: PageStorage(
          bucket: _bucket,
          child: ExpansionTile(
            title: Text(l10n.salesContributionTitle),
            subtitle: Text(l10n.salesContributionNote),
            shape: const Border(),
            collapsedShape: const Border(),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            childrenPadding: const EdgeInsets.only(left: AppSpacing.md, right: AppSpacing.md, bottom: AppSpacing.md),
            onExpansionChanged: (open) => setState(() => _open = open),
            children: [if (read != null) _answer(context, read)],
          ),
        ),
      ),
    );
  }

  /// What was read, that it is being read, or why it was not, with a way to try again.
  Widget _answer(BuildContext context, AsyncValue<SalesContribution?> read) {
    if (read.hasError && !read.isLoading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.l10n.salesContributionNotRead),
          ReadFailureBanner(
            error: read.error!,
            retryKey: const ValueKey('sales-contribution-retry'),
            onRetry: () => ref.invalidate(salesContributionProvider(_key)),
          ),
        ],
      );
    }
    return switch (read.value) {
      final contribution? => _Figures(contribution),
      null => const LinearProgressIndicator(key: ValueKey('sales-contribution-waiting')),
    };
  }
}

/// The figures of an estimate: what it comes to or what is missing, the net sale, and the cost of each line.
class _Figures extends StatelessWidget {
  const _Figures(this.contribution);

  final SalesContribution contribution;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final text = Theme.of(context).textTheme;
    final c = contribution;
    // one line alone is the whole document: its name and its gap stand in the headline already
    final several = c.lines.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Text(_headline(l10n, format, c), style: text.titleMedium),
        if (c.netCents case final net?) Text(l10n.salesContributionNet(format.money(net, currency: c.currency))),
        for (final line in c.lines) ...[
          if (several && line.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(line.description, style: text.labelLarge),
            ),
          for (final part in line.parts) Text(_partText(l10n, format, line, part, c.currency)),
          if (line.gap case final gap? when several) Text(_gapText(l10n, format, line, gap)),
        ],
      ],
    );
  }
}

/// What the document earns, or what keeps it from being said: the one line that lacks something by its name, several by
/// their number.
String _headline(AppLocalizations l10n, AppFormat format, SalesContribution c) {
  if (c.contributionCents case final earned?) {
    final amount = format.money(earned, currency: c.currency);
    return c.percent == null ? amount : l10n.salesContributionSum(amount, format.ratePercent(c.percent!));
  }
  final gaps = c.gaps;
  final only = gaps.length == 1 ? gaps.single : null;
  if (only == null || only.description.isEmpty) return l10n.salesContributionGaps(gaps.length);
  final item = only.description;
  return switch ((only.gap!, _countedGap(l10n, format, only))) {
    (ContributionGap.none, final quantity?) => l10n.salesContributionMissing(item, quantity),
    (ContributionGap.currency, final quantity?) => l10n.salesContributionOtherCurrency(item, quantity),
    (ContributionGap.unit, _) => l10n.salesContributionUnread(item),
    (ContributionGap.open, _) => l10n.salesContributionUnfinished(item),
    (_, null) => l10n.salesContributionMissingItem(item),
  };
}

/// What [line] lacks, under its own name.
String _gapText(AppLocalizations l10n, AppFormat format, SalesContributionLine line, ContributionGap gap) =>
    switch ((gap, _countedGap(l10n, format, line))) {
      (ContributionGap.none, final quantity?) => l10n.salesContributionLineNoCostFor(quantity),
      (ContributionGap.currency, final quantity?) => l10n.salesContributionLineCurrencyFor(quantity),
      (ContributionGap.unit, _) => l10n.salesContributionLineUnit,
      (ContributionGap.open, _) => l10n.salesContributionLineOpen,
      (_, null) => l10n.salesContributionLineNoCost,
    };

/// How much of [line] has no cost, with its unit; null when it cannot be counted.
String? _countedGap(AppLocalizations l10n, AppFormat format, SalesContributionLine line) => switch (line.withoutCost) {
  final quantity? when !quantity.isZero => purchaseQuantityInUnit(l10n, format, quantity, line.unit),
  _ => null,
};

/// Where a part of [line] comes from and what it costs. Pieces need no word; any other unit is said.
String _partText(AppLocalizations l10n, AppFormat format, SalesContributionLine line, ContributionPart part, String currency) {
  final quantity = line.unit == _piece || line.unit.isEmpty
      ? format.shownQuantity(part.quantity)
      : purchaseQuantityInUnit(l10n, format, part.quantity, line.unit);
  final each = format.money(part.unitCents, currency: currency);
  final total = format.money(part.costCents, currency: currency);
  // the one a sentence says in the singular; a part of one is a plural too
  final count = part.quantity.text == '1' ? 1 : 2;
  return switch (part.place) {
    ContributionPlace.delivered => l10n.salesContributionDelivered(count, quantity, each, total),
    ContributionPlace.stock => l10n.salesContributionStock(quantity, each, total),
    ContributionPlace.supplier => l10n.salesContributionSupplier(quantity, each, total),
  };
}
