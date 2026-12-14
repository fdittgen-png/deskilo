// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- on "Payments to match", the deposits money arrived for after their hold lapsed: the appointment was not
// booked again and the deposit invoice was credited, so the money is the person's credit until whoever manages the
// billing says what became of it -- refunded (outside the app) or kept as credit. Nothing shows while none is open; a
// read that failed says so.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../providers/late_deposit_providers.dart';

/// The open late deposits of [workspaceId], each with its two outcomes; [canSettle] false shows them without the buttons.
class LateDepositsCard extends ConsumerWidget {
  const LateDepositsCard({super.key, required this.workspaceId, required this.canSettle});

  final String workspaceId;
  final bool canSettle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(lateDepositsProvider(workspaceId));
    if (value.hasError && !value.hasValue) {
      return Padding(
        padding: AppSpacing.mdAll,
        child: ReadFailureBanner(
          key: const ValueKey('late-deposits-failed'),
          error: value.error!,
          retryKey: const ValueKey('late-deposits-retry'),
          onRetry: () => ref.invalidate(lateDepositsProvider(workspaceId)),
        ),
      );
    }
    // still reading, or nothing open: the card is not shown
    final rows = value.value;
    final open = rows == null ? null : [for (final d in rows) if (d.state == LateDepositState.open) d];
    if (open == null || open.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    return Padding(
      padding: AppSpacing.mdAll,
      child: KitCard(
        key: const ValueKey('late-deposits'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KitLabel(l10n.lateDepositsTitle),
            QuietLine(l10n.lateDepositsIntro, icon: Icons.info_outline),
            for (final d in open) ...[
              const SizedBox(height: AppSpacing.sm),
              _LateDepositLine(deposit: d, format: format, workspaceId: workspaceId, canSettle: canSettle),
            ],
          ],
        ),
      ),
    );
  }
}

class _LateDepositLine extends ConsumerWidget {
  const _LateDepositLine({required this.deposit, required this.format, required this.workspaceId, required this.canSettle});

  final LateDeposit deposit;
  final AppFormat format;
  final String workspaceId;
  final bool canSettle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final money = format.moneyIn(deposit.currency);
    return Column(
      key: ValueKey('late-deposit-${deposit.depositId}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.lateDepositLine(deposit.memberName, deposit.serviceName, format.date(deposit.startsAt))),
        Text(
          l10n.lateDepositAmounts(money.formatMinor(deposit.lateMinor), deposit.number, money.formatMinor(deposit.depositMinor)),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (canSettle)
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              OutlinedButton(
                key: ValueKey('late-deposit-refunded-${deposit.depositId}'),
                onPressed: () => unawaited(_settle(context, ref, LateDepositOutcome.refunded)),
                child: Text(l10n.lateDepositRefunded),
              ),
              OutlinedButton(
                key: ValueKey('late-deposit-kept-${deposit.depositId}'),
                onPressed: () => unawaited(_settle(context, ref, LateDepositOutcome.keptAsCredit)),
                child: Text(l10n.lateDepositKeptAsCredit),
              ),
            ],
          ),
      ],
    );
  }

  Future<void> _settle(BuildContext context, WidgetRef ref, LateDepositOutcome outcome) async {
    final l10n = context.l10n;
    try {
      await ref.read(lateDepositPortProvider).settle(workspaceId, depositId: deposit.depositId, outcome: outcome);
      if (!context.mounted) return;
      ref.invalidate(lateDepositsProvider(workspaceId));
      AppSnack.success(context, l10n.lateDepositSettled);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'a late deposit was not settled', error: e, stackTrace: st);
      if (!context.mounted) return;
      AppSnack.error(context, knownRefusalText(l10n, e) ?? l10n.lateDepositNotSettled);
    }
  }
}
