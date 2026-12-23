// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a credit note comes to before it is issued: the lines, the reason and
// where the goods go, and the amounts the server answered. On a phone one below
// the other; on a wider window the amounts stand on the right.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/credit_note_check.dart';

/// The check of one credit note; [figures] are the server's, or null after
/// they could not be read again.
class CreditNoteCheckView extends StatelessWidget {
  const CreditNoteCheckView({
    super.key,
    required this.lines,
    required this.reason,
    required this.goods,
    required this.figures,
  });

  /// Each credited line with its quantity, in words.
  final List<String> lines;
  final String reason;

  /// Where the goods go; null when the credit note moves none.
  final String? goods;
  final CreditNotePreview? figures;

  @override
  Widget build(BuildContext context) {
    final facts = _facts(context);
    final amounts = figures == null ? null : _Amounts(figures: figures!);
    if (WindowClass.of(context) == WindowClass.compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [facts, const FormGap.large(), ?amounts],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xl,
      children: [
        Expanded(child: facts),
        if (amounts != null) Expanded(child: amounts),
      ],
    );
  }

  /// The lines, the reason and the goods.
  Widget _facts(BuildContext context) {
    final l = context.l10n;
    return Column(
      key: const ValueKey('invoice-credit-check-lines'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Text(l.creditCheckLines, style: Theme.of(context).textTheme.titleSmall),
        for (final line in lines) Text(line),
        Text(
          l.creditReasonPrinted(reason),
          key: const ValueKey('invoice-credit-check-reason'),
        ),
        if (goods case final goods?)
          Text(goods, key: const ValueKey('invoice-credit-check-goods')),
      ],
    );
  }
}

/// The amounts, each on its line: what the credit note takes off, and what is
/// then still to pay or to pay back.
class _Amounts extends StatelessWidget {
  const _Amounts({required this.figures});

  final CreditNotePreview figures;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final money = appFormatOf(context).moneyIn(figures.currency);
    final f = figures;
    return Column(
      key: const ValueKey('invoice-credit-check-amounts'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        _row(context, 'net', l.standaloneInvoicePreviewNet, money.formatMinor(f.netCents)),
        _row(context, 'vat', l.billingVatColumn, money.formatMinor(f.vatCents)),
        _row(context, 'total', l.quoteTotal, money.formatMinor(f.totalCents), strong: true),
        // Both can stand at once only when the server says so; a zero of the
        // one is not said beside the other.
        if (f.refundDueCents > 0)
          _row(context, 'back', l.creditCheckPayBack, money.formatMinor(f.refundDueCents), strong: true),
        if (f.stillDueCents > 0 || f.refundDueCents == 0)
          _row(context, 'due', l.creditCheckStillDue, money.formatMinor(f.stillDueCents), strong: true),
      ],
    );
  }

  /// One amount beside its [label]; [strong] for the ones a person decides on. Both are read as one, or a screen
  /// reader says the labels of two lines first and their amounts after them.
  Widget _row(BuildContext context, String key, String label, String amount, {bool strong = false}) {
    final style = strong ? Theme.of(context).textTheme.bodyMedium?.emphasised : null;
    return MergeSemantics(
      key: ValueKey('invoice-credit-check-$key'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          Expanded(child: Text(label, style: style)),
          Text(
            amount,
            style: (style ?? const TextStyle()).copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
