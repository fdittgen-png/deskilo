// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The running month of a member in words, as their own page shows it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/invoice_balance.dart';
import '../../domain/statement.dart';
import '../../providers/money_providers.dart';
import 'month_parts_note.dart';

/// The month being consumed right now, under its [heading], once its statement and its invoices are known: without the
/// invoices a paid month would be asked for again. A failed read of the invoices says so.
class MonthInProgressSection extends ConsumerWidget {
  const MonthInProgressSection({super.key, required this.memberId, required this.heading, required this.money});

  final String memberId;
  final Widget heading;
  final String Function(int minor) money;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The WORKSPACE's period, the same helper the Money tab uses — a
    // profile that computed "this month" its own way is a profile that
    // can disagree with the bill.
    final period = currentPeriod(ref.watch(clockProvider).now());
    final statement = ref.watch(memberStatementProvider(memberId, period)).settled;
    final settlement = ref.watch(monthSettlementProvider(memberId, period));
    if (statement == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: switch (settlement) {
        AsyncValue(hasValue: true, :final value) => [
          heading,
          _MonthInProgress(statement, value, money: money),
        ],
        AsyncValue(:final error?) => [
          heading,
          ReadFailureBanner(error: error, onRetry: () => ref..invalidate(invoicesProvider)..invalidate(invoiceMatchesProvider)),
        ],
        _ => const [],
      },
    );
  }
}

/// The running month in words: the half-days used of those there are, and
/// what is to pay. A person without half-days has the second alone. One under
/// the other on a phone, side by side where the window and the card have room.
class _MonthInProgress extends StatelessWidget {
  const _MonthInProgress(this.statement, this.settlement, {required this.money});

  /// The least a card needs for two columns of one line each.
  static const double _twoColumnsMinWidth = 480;

  final Statement statement;

  /// The month's invoices with what none of them holds; null while no invoice covers the month.
  final PeriodSettlement? settlement;
  final String Function(int minor) money;

  /// What a month's [balance] means for the person, in words.
  String _balance(AppLocalizations l10n, int balance) => switch (balance) {
    < 0 => l10n.memberMonthToPay(money(-balance)),
    0 => l10n.memberMonthNothingToPay,
    _ => l10n.memberMonthInCredit(money(balance)),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = Theme.of(context).textTheme.bodyMedium;
    final lines = [
      if (statement.halfDays case (:final used, :final included))
        Text(
          l10n.moneyUsage(used, included),
          key: const ValueKey('member-month-half-days'),
          style: style,
        ),
      if (monthBalanceCents(statement.balanceCents, settlement) case final balance?)
        Text(
          _balance(l10n, balance),
          key: const ValueKey('member-month-balance'),
          style: style,
        ),
    ];
    final wideWindow = WindowClass.of(context).atLeast(WindowClass.medium);
    final figures = LayoutBuilder(
      builder: (context, box) =>
          // content-fit: a card beside the members' table is narrow in a wide window
          wideWindow && box.maxWidth >= _twoColumnsMinWidth
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.lg,
              children: [for (final line in lines) Expanded(child: line)],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xxs,
              children: lines,
            ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [figures, MonthPartsNote(settlement: settlement, money: money)],
    );
  }
}
