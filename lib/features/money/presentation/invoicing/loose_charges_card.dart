// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the page the month's bills are made on: the accepted charges that stand on no bill although their month is billed,
// each with the way onto the next one. Nothing shows while there is none; a read that failed says so.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../providers/charge_bill_providers.dart';

/// The charges of [workspaceId] on no bill, in [currency]: one action for each and one for all that are sure.
class LooseChargesCard extends ConsumerStatefulWidget {
  const LooseChargesCard({super.key, required this.workspaceId, required this.currency});

  final String workspaceId;
  final String currency;

  @override
  ConsumerState<LooseChargesCard> createState() => _LooseChargesCardState();
}

class _LooseChargesCardState extends ConsumerState<LooseChargesCard> {
  /// One request id for the same charges, so that a second try moves nothing twice.
  final _intent = SameIntent();
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final provider = chargesWithoutBillProvider(widget.workspaceId);
    final read = ref.watch(provider);
    if (read.hasError) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: ReadFailureBanner(
          key: const ValueKey('loose-charges-failed'),
          error: read.error!,
          retryKey: const ValueKey('loose-charges-retry'),
          onRetry: () => ref.invalidate(provider),
        ),
      );
    }
    final charges = read.settled;
    if (charges == null || charges.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final sure = [for (final c in charges) if (c.state == LooseChargeState.ready) c.id];
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: KitCard(
        key: const ValueKey('loose-charges'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KitLabel(l10n.looseChargesTitle),
            QuietLine(l10n.looseChargesIntro, icon: Icons.info_outline),
            for (final c in charges) ...[
              const SizedBox(height: AppSpacing.sm),
              _LooseChargeLine(
                charge: c,
                format: format,
                currency: widget.currency,
                onMove: _busy || !c.state.canMove ? null : () => unawaited(_move([c.id])),
              ),
            ],
            if (sure.length > 1) ...[
              const SizedBox(height: AppSpacing.sm),
              FilledButton(
                key: const ValueKey('loose-charges-all'),
                onPressed: _busy ? null : () => unawaited(_move(sure)),
                child: Text(l10n.looseChargesMoveAll(sure.length)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Puts [ids] onto the next bill and says how many went; a charge somebody else moved meanwhile is not moved again.
  Future<void> _move(List<String> ids) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final moved = await ref
          .read(chargeBillPortProvider)
          .toNextBill(widget.workspaceId, requestId: _intent.idFor(ids.join('|')), chargeIds: ids);
      if (!mounted) return;
      unawaited(savedTo(ref, const ['ledger_entries']));
      if (moved == 0) {
        AppSnack.info(context, l10n.looseChargesNoneMoved);
      } else {
        AppSnack.success(context, l10n.looseChargesMoved(moved));
      }
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'charges were not put onto the next bill', error: e, stackTrace: st);
      if (!mounted) return;
      AppSnack.error(context, knownRefusalText(l10n, e) ?? l10n.looseChargesNotMoved);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

/// One charge: who, what and when, its amount, and its way onto a bill or the reason there is none.
class _LooseChargeLine extends StatelessWidget {
  const _LooseChargeLine({required this.charge, required this.format, required this.currency, required this.onMove});

  final LooseCharge charge;
  final AppFormat format;
  final String currency;
  final VoidCallback? onMove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final month = format.dates(DateShape.monthYear);
    final next = month.format(DateTime.parse('${charge.toPeriod}-01'));
    final reason = switch (charge.state) {
      LooseChargeState.ready => null,
      LooseChargeState.check || LooseChargeState.unknown => l10n.looseChargeCheck,
      LooseChargeState.left => l10n.looseChargeLeft,
      LooseChargeState.closed => l10n.looseChargeClosed,
    };
    return Column(
      key: ValueKey('loose-charge-${charge.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.looseChargeLine(
          charge.member,
          charge.what,
          format.date(charge.day),
          format.moneyIn(currency).formatMinor(charge.amountCents),
        )),
        if (reason != null) Text(reason, style: Theme.of(context).textTheme.bodySmall),
        if (charge.state.canMove)
          OutlinedButton(
            key: ValueKey('loose-charge-move-${charge.id}'),
            onPressed: onMove,
            child: Text(l10n.looseChargeMove(next)),
          ),
      ],
    );
  }
}
