// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The terms two linked businesses share, to be read: the total, the days, the lines, and for a proposal sent again its
// versions with what each one changed.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/counterpart.dart';
import '../widgets/purchase_labels.dart';
import 'counterpart_change_words.dart';

/// The current terms of [proposal]; nothing in it is typed.
class CounterpartTermsView extends StatelessWidget {
  /// The terms, with what [under] puts below each line.
  const CounterpartTermsView({required this.proposal, required this.under, super.key});

  final Counterpart proposal;
  final Widget Function(CounterpartLine line) under;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        CounterpartTermsLines(terms: proposal.terms, under: under, netKey: const ValueKey('counterpart-net')),
        Text(context.l10n.counterpartOwnVat, style: Theme.of(context).textTheme.bodySmall),
        if (proposal.versions.length > 1) CounterpartVersionsView(proposal: proposal),
      ],
    );
  }
}

/// The net total, the days and the lines of [terms].
class CounterpartTermsLines extends StatelessWidget {
  /// The terms, with what [under] puts below each line; [netKey] marks the total.
  const CounterpartTermsLines({required this.terms, this.under, this.netKey, super.key});

  final CounterpartTerms terms;
  final Widget Function(CounterpartLine line)? under;
  final Key? netKey;

  @override
  Widget build(BuildContext context) {
    final (l10n, format) = (context.l10n, appFormatOf(context));
    final money = format.moneyIn(terms.currency);
    final dates = format.dates(DateShape.date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        // without the price of every line there is no total to say
        if (terms.priced)
          Text(
            l10n.counterpartNetTotal(money.formatMinor(terms.netCents)),
            key: netKey,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        if (terms.wantedOn case final day?) Text(l10n.orderWantedBy(dates.format(day))),
        if (terms.validUntil case final day?) Text(l10n.counterpartValidUntil(dates.format(day))),
        for (final l in terms.lines)
          Column(
            key: ValueKey('counterpart-line-${l.id}'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [_Line(line: l, format: format, money: money), ?under?.call(l)],
          ),
      ],
    );
  }
}

/// One line: its words, its quantity and price, and its net total at the end.
class _Line extends StatelessWidget {
  const _Line({required this.line, required this.format, required this.money});

  final CounterpartLine line;
  final AppFormat format;
  final MoneyFormat money;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.md,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(line.description),
            Text(
              context.l10n.counterpartLineTimes(
                quantityTextInUnit(context.l10n, format, '${line.quantity}', line.unit),
                line.priced ? counterpartPriceText(context.l10n, money, line) : context.l10n.counterpartPriceOpen,
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      if (line.priced) Text(money.formatMinor(line.netCents)),
    ],
  );
}

/// Every version of [proposal], the current one on top, each with what it changed and why it was sent back.
class CounterpartVersionsView extends StatelessWidget {
  const CounterpartVersionsView({required this.proposal, super.key});

  final Counterpart proposal;

  @override
  Widget build(BuildContext context) {
    final (l10n, format, versions) = (context.l10n, appFormatOf(context), proposal.versions);
    return Column(
      key: const ValueKey('counterpart-versions'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        Text(l10n.counterpartVersions, style: Theme.of(context).textTheme.titleSmall),
        for (final (i, v) in versions.indexed.toList().reversed) ...[
          Text(
            l10n.counterpartVersionOf(
              '${v.version}',
              format.dates(DateShape.date).format(v.proposedAt),
              format.moneyIn(v.terms.currency).formatMinor(v.terms.netCents),
            ),
          ),
          for (final words in [
            if (i > 0) ...counterpartChangeWords(l10n, format, versions[i - 1], v),
            if (v.reason.isNotEmpty) l10n.counterpartSentBackByUs(v.reason),
          ])
            Padding(
              padding: const EdgeInsetsDirectional.only(start: AppSpacing.md),
              child: Text(words, style: Theme.of(context).textTheme.bodySmall),
            ),
        ],
      ],
    );
  }
}
