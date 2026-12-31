// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a return or the French sales report holds of the till, beside its figures: how much, the days nobody closed, and
// for a return declared without the till the way to take its sales into the next one.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/till_sales_left_out_providers.dart';

/// What [till] says in words: the sales and corrections that are in, then each day nobody closed.
List<String> _sentences(AppLocalizations l10n, TillInReturns till, AppFormat format, {bool sums = true}) {
  final money = format.moneyIn(till.currency);
  final days = format.dates(DateShape.fullDate);
  return [
    if (sums && till.sales > 0) l10n.tillInReturnSales(till.sales, money.formatMinor(till.salesMinor)),
    if (sums && till.corrections > 0) l10n.tillInReturnCorrections(till.corrections, money.formatMinor(till.correctionsMinor)),
    // a business with one till need not name it
    for (final d in till.notClosed)
      l10n.tillDayNotClosed(days.format(d.day), d.till.isEmpty ? l10n.tillTitle : d.till, money.formatMinor(d.totalMinor)),
  ];
}

/// The till in the figures of [period]. Nothing for a business that sold nothing at a till; a failed read says so.
class TillInReturnSection extends ConsumerWidget {
  const TillInReturnSection({required this.period, this.heading, this.storedMinor, super.key});

  final TillReturnPeriod period;

  /// Which period the lines are about, where the page around them does not say it.
  final String? heading;

  /// What a return already prepared or declared holds of the till; its own figure is told, not the one of today.
  final int? storedMinor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(tillInReturnsProvider(period));
    final till = read.settled?.till;
    final format = appFormatOf(context);
    final stored = storedMinor;
    final lines = [
      if (till != null) ...[
        if (stored != null && stored != 0) l10n.tillInReturnStored(format.moneyIn(till.currency).formatMinor(stored)),
        ..._sentences(l10n, till, format, sums: stored == null),
      ],
    ];
    final failure = [
      if (read.hasError) ...[
        Text(l10n.tillInReturnUnread),
        ReadFailureBanner(
          error: read.error!,
          retryKey: const ValueKey('till-in-return-retry'),
          onRetry: () => ref.invalidate(tillInReturnsProvider(period)),
        ),
      ],
    ];
    if (lines.isEmpty && failure.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        key: const ValueKey('till-in-return'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (heading case final heading?) Text(heading, style: Theme.of(context).textTheme.titleSmall),
          for (final line in lines) Text(line),
          ...failure,
        ],
      ),
    );
  }
}

/// Lets the owner take what the return [declarationId] was declared without into the next one. The sales may have been
/// declared by hand, so it is asked and never done alone.
class TillTakeInButton extends ConsumerWidget {
  const TillTakeInButton({required this.declarationId, required this.period, super.key});

  final String declarationId;
  final TillReturnPeriod period;

  /// Asks, takes the sales in and lets the page read again.
  Future<void> _take(BuildContext context, WidgetRef ref) => runGuarded(
    context,
    domain: 'money',
    message: 'taking the till into the next return failed',
    action: () async {
      final reader = ref.read(tillInReturnsReaderProvider);
      if (reader == null || !await confirmTillTakeIn(context)) return;
      await reader.takeIn(declarationId);
      if (!context.mounted) return;
      unawaited(savedTo(ref, const ['vat_declarations']));
      AppSnack.success(context, context.l10n.tillTakenIn);
    },
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final left = ref.watch(
      tillSalesLeftOutProvider((workspaceId: period.workspaceId, from: period.from, to: period.to, issuerSiteId: null)),
    );
    if (left.settled?.isEmpty ?? true) return const SizedBox.shrink();
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton(
        key: const ValueKey('till-take-in'),
        onPressed: () => _take(context, ref),
        child: Text(context.l10n.tillTakeIn),
      ),
    );
  }
}

/// Asks what the act means; true when the owner agrees, false when the question is only closed.
@visibleForTesting
Future<bool> confirmTillTakeIn(BuildContext context) async {
  final l10n = context.l10n;
  final agreed = await showAppDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: Text(l10n.tillTakeInTitle),
      content: Text(l10n.tillTakeInBody),
      actions: [
        TextButton(
          key: const ValueKey('till-take-in-cancel'),
          onPressed: () => Navigator.of(dialog).pop(false),
          child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('till-take-in-confirm'),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: Text(l10n.tillTakeIn),
        ),
      ],
    ),
  );
  return agreed ?? false;
}
