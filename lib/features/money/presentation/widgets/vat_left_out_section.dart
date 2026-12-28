// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bills a VAT return leaves out, each with its reason and the way to state its VAT, and the question before a return is
// filed without them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/purchase_tax_repository.dart';
import '../../providers/order_payments_left_out_providers.dart';
import '../../providers/purchase_providers.dart';
import 'order_payments_left_out_section.dart';
import 'purchase_tax_button.dart';

/// What [rows] come to in words: how many bills are left out with their VAT, each currency by itself, and how many are counted
/// without a date.
List<String> _sentences(BuildContext context, List<VatLeftOut> rows) {
  final format = appFormatOf(context);
  final out = [for (final r in rows) if (r.reason != VatLeftOutReason.noDate) r];
  final undated = {for (final r in rows) if (r.reason == VatLeftOutReason.noDate) r.purchaseId};
  final sums = <String, int>{};
  for (final r in out) {
    sums.update(r.currency, (sum) => sum + r.taxCents, ifAbsent: () => r.taxCents);
  }
  return [
    if (out.isNotEmpty)
      context.l10n.vatLeftOutCount(
        {for (final r in out) r.purchaseId}.length,
        [for (final MapEntry(:key, :value) in sums.entries) format.moneyIn(key).formatMinor(value)].join(' · '),
      ),
    if (undated.isNotEmpty) context.l10n.vatLeftOutUndated(undated.length),
  ];
}

/// The bills missing from the return of [start] to [end]. Nothing while there are none; a failed read says so.
class VatLeftOutSection extends ConsumerWidget {
  const VatLeftOutSection({required this.workspaceId, required this.start, required this.end, super.key});

  final String workspaceId;
  final DateTime start;
  final DateTime end;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final key = (workspaceId: workspaceId, start: start, end: end);
    final read = ref.watch(vatLeftOutProvider(key));
    // #4414 kept: the shared banner under a sentence that says what is not known
    if (read.hasError) {
      return Column(
        key: const ValueKey('vat-left-out-unread'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.vatLeftOutUnread),
          ReadFailureBanner(
            error: read.error!,
            retryKey: const ValueKey('vat-left-out-retry'),
            onRetry: () => ref.invalidate(vatLeftOutProvider(key)),
          ),
        ],
      );
    }
    final rows = read.value;
    if (rows == null || rows.isEmpty) return const SizedBox.shrink();
    final format = appFormatOf(context);
    return Column(
      key: const ValueKey('vat-left-out'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final sentence in _sentences(context, rows)) Text(sentence, style: Theme.of(context).textTheme.titleSmall),
        for (final r in rows) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            [
              if (r.supplier.isNotEmpty) r.supplier,
              if (r.number.isNotEmpty) r.number,
              format.moneyIn(r.currency).formatMinor(r.taxCents),
            ].join(' · '),
          ),
          Text(l10n.vatLeftOutReason(r.reason.wire), key: ValueKey('vat-left-out-reason-${r.purchaseId}')),
          // a missing exchange rate or a deduction switched off is not repaired by stating the VAT
          if (r.reason.blocksLedger || r.reason == VatLeftOutReason.noDate)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: PurchaseTaxButton(workspaceId: workspaceId, purchaseId: r.purchaseId),
            ),
        ],
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}

/// The question before a return is filed: every way of filing one asks it.
class VatFilingQuestion {
  const VatFilingQuestion(this.ref);

  final WidgetRef ref;

  /// What [reading] answers; null, with a trace, when it could not be read.
  static Future<List<T>?> _orNull<T>(Future<List<T>> reading) async {
    try {
      return await reading;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'what the return leaves out was not read', error: e, stackTrace: st);
      return null;
    }
  }

  /// Asks once more before the return of [start] to [end] is filed while bills are missing from it or payments on orders have
  /// no document, or while nobody could read whether there are any. True when it may go on.
  Future<bool> mayFile(BuildContext context, String workspaceId, DateTime start, DateTime end) async {
    final (bills, payments) = await (
      _orNull(ref.read(statePurchaseTaxProvider).leftOut(workspaceId, start, end)),
      _orNull(ref.read(orderPaymentsLeftOutReaderProvider).read((workspaceId: workspaceId, from: start, to: end))),
    ).wait;
    if (!context.mounted) return false;
    final said = [
      ...bills == null ? [context.l10n.vatLeftOutUnread] : _sentences(context, bills),
      ?payments == null ? context.l10n.orderPaymentsLeftOutUnread : orderPaymentsLeftOutSentence(context, payments),
    ];
    if (said.isEmpty) return true;
    final go = await showAppDialog<bool>(
      context: context,
      builder: (_) => VatFileAnywayDialog(said: said),
    );
    return go ?? false;
  }
}

/// What is missing from the return in the sentences [said], and the choice to file it all the same.
@visibleForTesting
class VatFileAnywayDialog extends StatelessWidget {
  const VatFileAnywayDialog({required this.said, super.key});

  final List<String> said;

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('vat-file-anyway'),
    scrollable: true,
    title: Text(context.l10n.vatDeclMarkFiled),
    content: Text(said.join('\n')),
    actions: [
      TextButton(
        key: const ValueKey('vat-file-anyway-cancel'),
        onPressed: () => Navigator.of(context).pop(false),
        child: Text(context.l10n.commonCancel),
      ),
      FilledButton(
        key: const ValueKey('vat-file-anyway-confirm'),
        onPressed: () => Navigator.of(context).pop(true),
        child: Text(context.l10n.vatFileAnyway),
      ),
    ],
  );
}
