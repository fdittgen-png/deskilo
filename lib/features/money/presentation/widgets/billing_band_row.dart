// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/workspace_currency.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';

/// One editable band: the upper boundary plus its two prices. The lower
/// boundary is derived from the previous row, so the set always tiles
/// (0, 100] once every `toPct` is valid.
class BillingBandDraft {
  BillingBandDraft({
    required this.toPct,
    required this.feeCents,
    required this.overageCents,
    this.feeText,
    this.overageText,
  });

  int? toPct;
  int? feeCents;
  int? overageCents;

  /// #4651 -- the amounts as typed, so a row built again (after a removal) shows what was typed, never 0 for an
  /// amount that could not be read; null: the amount's own text.
  String? feeText;
  String? overageText;

  /// #4651 -- the fields whose value does not hold, each said under its own field until it is edited.
  final Set<BillingBandField> problems = {};
}

/// A field of a band row.
enum BillingBandField { to, fee, overage }

/// The row of one [BillingBandDraft]: "from X %", the boundary, the fee and
/// the overage fee — each a form-kit field with a persistent label and the
/// workspace currency beside the amounts (#3072).
///
/// The fields read the draft once, when the row is built: the parent keys a
/// row by its draft object and replaces (never mutates) a draft it changes,
/// so a changed boundary is a new row with fresh fields.
class BillingBandRow extends StatefulWidget {
  const BillingBandRow({
    super.key,
    required this.index,
    required this.draft,
    required this.from,
    required this.isLast,
    required this.currencySymbol,
    required this.vatShare,
    required this.onEdited,
    required this.onRemove,
  });

  final int index;
  final BillingBandDraft draft;
  final int from;
  final bool isLast;
  final String currencySymbol;

  /// "incl. VAT x" for a gross amount, or null (#537).
  final String? Function(int? cents) vatShare;
  final VoidCallback onEdited;
  final VoidCallback onRemove;

  @override
  State<BillingBandRow> createState() => _BillingBandRowState();
}

class _BillingBandRowState extends State<BillingBandRow> {
  late final _to =
      TextEditingController(text: '${widget.draft.toPct ?? ''}');
  // #4652 -- an amount filled in is written as the reader writes it (their decimal separator)
  late final _fee = TextEditingController(text: widget.draft.feeText ?? _written(widget.draft.feeCents ?? 0));
  late final _overage = TextEditingController(
    text: widget.draft.overageText ?? _written(widget.draft.overageCents ?? 0),
  );

  /// A whole amount without its zero decimals (150), a part one with the reader's separator (12,50).
  String _written(int cents) => amountInputText(cents, currency: WorkspaceCurrency.code, locale: appFormatOf(context).locale)
      .replaceFirst(RegExp(r'[.,]0+$'), '');

  /// The field's problem, said under it.
  String? _problem(BillingBandField f) {
    if (!widget.draft.problems.contains(f)) return null;
    final l10n = context.l10n;
    return f == BillingBandField.to ? l10n.billingBandsInvalid : l10n.fieldProblemNotANumber;
  }

  @override
  void dispose() {
    _to.dispose();
    _fee.dispose();
    _overage.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final draft = widget.draft;
    const amount = TextInputType.numberWithOptions(decimal: true);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          SizedBox(width: 72, child: Text(l10n.billingBandFrom(appFormatOf(context).ratePercent(widget.from)))),
          Expanded(
            child: AppTextField(
              key: ValueKey('billing-band-to-${widget.index}'),
              controller: _to,
              label: l10n.billingBandTo,
              enabled: !widget.isLast,
              keyboardType: TextInputType.number,
              error: _problem(BillingBandField.to),
              onChanged: (raw) {
                draft.toPct = int.tryParse(raw.trim());
                draft.problems.remove(BillingBandField.to);
                widget.onEdited();
              },
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: AppTextField(
              key: ValueKey('billing-band-fee-${widget.index}'),
              controller: _fee,
              label: l10n.billingBandFee,
              suffixText: widget.currencySymbol,
              helper: widget.vatShare(draft.feeCents),
              keyboardType: amount,
              error: _problem(BillingBandField.fee),
              onChanged: (raw) {
                draft
                  ..feeCents = appFormatOf(context).parseMinor(raw)
                  ..feeText = raw
                  ..problems.remove(BillingBandField.fee);
                widget.onEdited();
              },
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: AppTextField(
              key: ValueKey('billing-band-overage-${widget.index}'),
              controller: _overage,
              label: l10n.billingBandOverage,
              suffixText: widget.currencySymbol,
              helper: widget.vatShare(draft.overageCents),
              keyboardType: amount,
              error: _problem(BillingBandField.overage),
              onChanged: (raw) {
                draft
                  ..overageCents = appFormatOf(context).parseMinor(raw)
                  ..overageText = raw
                  ..problems.remove(BillingBandField.overage);
                widget.onEdited();
              },
            ),
          ),
          if (widget.isLast)
            // The last band always ends at 100% and cannot be removed; hide
            // the button instead of disabling it (#194) but keep the row
            // columns aligned with the IconButton's footprint.
            const SizedBox(width: 48)
          else
            IconButton(
              key: ValueKey('billing-remove-band-${widget.index}'),
              icon: const Icon(Icons.remove_circle_outline),
              tooltip: l10n.billingRemoveBand,
              onPressed: widget.onRemove,
            ),
        ],
      ),
    );
  }
}
