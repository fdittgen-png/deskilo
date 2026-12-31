// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line that says how many sales at the till a return, an export or a check leaves out, with the way to the day reports.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/money_workspace_seam.dart';
import '../../providers/till_sales_left_out_providers.dart';

/// The function and the right the page of the day reports asks for, by their names on the server.
const String _tillSessions = 'counterTillSessions';
const String _seesFinances = 'viewFinances';

/// What [left] says in the words of [l10n]: one line for each currency, never a sum over two, the corrections after the
/// sales. [moneyIn] writes the amounts of a currency.
List<String> tillSalesLeftOutSentences(
  AppLocalizations l10n,
  List<TillSalesLeftOut> left,
  MoneyFormat Function(String currency) moneyIn,
) => [
  for (final c in left)
    [
      if (c.sales > 0) l10n.tillSalesLeftOut(c.sales, moneyIn(c.currency).formatMinor(c.salesMinor)),
      if (c.corrections > 0) l10n.tillCorrectionsLeftOut(c.corrections, moneyIn(c.currency).formatMinor(c.correctionsMinor)),
    ].join(' '),
];

/// The sales at the till that [period] leaves out. Nothing where there are none; while they are read, and when they cannot
/// be read, it says that instead of standing empty. A business without a till is not told that its sales are being counted.
class TillSalesLeftOutSection extends ConsumerWidget {
  const TillSalesLeftOutSection({
    required this.period,
    this.heading,
    this.books = false,
    this.documents = false,
    this.counted,
    this.reason,
    super.key,
  });

  final TillSalesPeriod period;

  /// What the page counted itself, for a file that holds a part of the till; null asks the server for [period].
  final List<TillSalesLeftOut>? counted;

  /// Whether the page reads the books, which hold the closed days of the till.
  final bool books;

  /// Whether the page is about a file written from the documents, which hold no sale of the till. With neither, the page is a
  /// return, which holds them but for periods declared before.
  final bool documents;

  /// Which period the line is about, where the page around it does not say it.
  final String? heading;

  /// Why the page cannot hold them, said after the numbers; null where the page needs no reason.
  final String? reason;

  /// The way to the day reports; null where the person or the business has no such page.
  VoidCallback? _dayReports(BuildContext context, WidgetRef ref) {
    final on = featureOn(ref.watch(enabledFeatureKeysProvider), _tillSessions, byDefault: false);
    final sees = ref.watch(myPermissionsProvider).any((p) => p.wireName == _seesFinances);
    return on && sees ? () => GoRouter.maybeOf(context)?.push('/till/day') : null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (counted case final counted?) return _said(context, ref, counted);
    final provider = switch ((books, documents)) {
      (true, _) => tillSalesNotInBooksProvider(period),
      (_, true) => tillSalesNotInDocumentsProvider(period),
      _ => tillSalesLeftOutProvider(period),
    };
    final read = ref.watch(provider);
    if (read.hasError) {
      return _framed(context, const ValueKey('till-sales-left-out-unread'), [
        Text(l10n.tillSalesLeftOutUnread),
        ReadFailureBanner(
          error: read.error!,
          retryKey: const ValueKey('till-sales-left-out-retry'),
          onRetry: () => ref.invalidate(provider),
        ),
      ]);
    }
    final left = read.settled;
    if (left == null) {
      if (!featureOn(ref.watch(enabledFeatureKeysProvider), _tillSessions, byDefault: false)) return const SizedBox.shrink();
      return _framed(context, const ValueKey('till-sales-left-out-reading'), [Text(l10n.tillSalesLeftOutReading)]);
    }
    return _said(context, ref, left);
  }

  /// The sentences for [left] with the way to the day reports; nothing where nothing is left out.
  Widget _said(BuildContext context, WidgetRef ref, List<TillSalesLeftOut> left) {
    final l10n = context.l10n;
    if (left.isEmpty) return const SizedBox.shrink();
    final open = _dayReports(context, ref);
    return _framed(context, const ValueKey('till-sales-left-out'), [
      for (final sentence in tillSalesLeftOutSentences(l10n, left, appFormatOf(context).moneyIn)) Text(sentence),
      if (reason case final reason?) Text(reason),
      if (open != null)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('till-sales-left-out-days'),
            onPressed: open,
            child: Text(l10n.tillSalesLeftOutOpen),
          ),
        ),
    ]);
  }

  /// [children] under the heading, with room to what follows.
  Widget _framed(BuildContext context, Key key, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (heading case final heading?) Text(heading, style: Theme.of(context).textTheme.titleSmall),
        ...children,
      ],
    ),
  );
}
