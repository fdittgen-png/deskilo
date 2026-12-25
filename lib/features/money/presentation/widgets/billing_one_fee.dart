// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fee of a business that books no places and asks everybody the same: one amount a month instead of a table of
// shares. It is stored as the one band from 0 to 100 %; the page's one Save sends it.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/fee_band.dart';
import 'billing_bands_table.dart';

/// The one monthly fee, typed on the page itself.
class BillingOneFee extends StatefulWidget {
  const BillingOneFee({super.key, required this.draft, required this.currencyCode, required this.onChanged});

  /// Whether a business is asked for this one amount: without places the fee is the same for everybody, and several
  /// stored [bands] stay a table, so none is lost.
  static bool asked({required bool places, required List<FeeBand> bands}) => !places && bands.length <= 1;

  /// The only band. Its fee is asked here; its price beyond the share is not shown and stays as stored.
  final BillingBandDraft draft;
  final String currencyCode;

  /// Given the band with the fee as typed, which is null when it is no amount.
  final ValueChanged<BillingBandDraft> onChanged;

  @override
  State<BillingOneFee> createState() => _BillingOneFeeState();
}

/// Keeps what is typed while the page reads its prices again.
class _BillingOneFeeState extends State<BillingOneFee> {
  late final _fee = TextEditingController(text: _written(widget.draft.feeCents));

  /// The stored fee the way a person of this language types it.
  String _written(int? cents) =>
      cents == null ? '' : amountInputText(cents, currency: widget.currencyCode, locale: appFormatOf(context).locale);

  /// The band with the fee in [text]: null when that is empty, no number or below zero.
  BillingBandDraft _typed(String text) => BillingBandDraft(
    toPct: widget.draft.toPct,
    feeCents: appFormatOf(context).readAmount(text, currency: widget.currencyCode, allowNegative: false).minor,
    overageCents: widget.draft.overageCents,
  );

  @override
  void dispose() {
    _fee.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppAmountField(
      key: const ValueKey('billing-one-fee-amount'),
      controller: _fee,
      label: l10n.billingBandFee,
      helper: l10n.billingOneFeeHint,
      currency: widget.currencyCode,
      allowNegative: false,
      isRequired: true,
      showProblem: widget.draft.problems.contains(BillingBandField.fee),
      onChanged: (text) => widget.onChanged(_typed(text)),
    );
  }
}
