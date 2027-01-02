// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/payment_candidates.dart';
import '../ledger_words.dart';

/// What the match dialog returns (0068): the selected REGISTERED
/// payment plus the resolution its amount demands.
typedef MatchChoice = ({
  String paymentLedgerId,
  MatchResolution resolution,
  String note,
});

/// The payment-match dialog (0068): the user MAPS the invoice to one
/// of the member's registered payments — confirmed ledger payment
/// credits, which is also where online payments land — never a typed
/// amount. The selected payment's amount drives the resolution: exact,
/// overpaid (forced with a mandatory note OR a credit note over the
/// excess), underpaid accepted with a mandatory note.
class MatchInvoiceDialog extends StatefulWidget {
  const MatchInvoiceDialog({
    super.key,
    required this.dueCents,
    required this.currency,
    required this.payments,
    this.selected,
    this.onReceive,
  });

  /// Records a payment instead, offered while there is none to match; null for a person who may not.
  final VoidCallback? onReceive;

  final int dueCents;
  final MoneyFormat currency;

  /// The member's not-yet-consumed registered payments.
  final List<PaymentLeft> payments;

  /// The payment the dialog opens on, when it is one of [payments].
  final String? selected;

  @override
  State<MatchInvoiceDialog> createState() => _MatchInvoiceDialogState();
}

class _MatchInvoiceDialogState extends State<MatchInvoiceDialog> {
  final _note = TextEditingController();
  late String? _paymentId = widget.payments
      .where((entry) => entry.id == widget.selected)
      .firstOrNull
      ?.id;
  MatchResolution _overResolution = MatchResolution.overCreditNote;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  PaymentLeft? get _payment => widget.payments
      .where((entry) => entry.id == _paymentId)
      .firstOrNull;

  void _submit() {
    final l10n = context.l10n;
    final payment = _payment;
    if (payment == null) return;
    final paid = payment.leftCents;
    final resolution = paid == widget.dueCents
        ? MatchResolution.exact
        : paid > widget.dueCents
            ? _overResolution
            : MatchResolution.underAccepted;
    final noteRequired = resolution == MatchResolution.overForced ||
        resolution == MatchResolution.underAccepted;
    if (noteRequired && _note.text.trim().isEmpty) {
      setState(() =>
          _error = l10n.invoiceMatchNoteRequired);
      return;
    }
    Navigator.of(context).pop<MatchChoice>((
      paymentLedgerId: payment.id,
      resolution: resolution,
      note: _note.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dateFormat = appFormatOf(context).dates(DateShape.date);
    final payment = _payment;
    final paid = payment?.leftCents;
    final over = paid != null && paid > widget.dueCents;
    final under = paid != null && paid < widget.dueCents;
    return AlertDialog(
      title: Text(l10n.invoiceMatchAction),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.invoiceMatchPickPayment,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (widget.payments.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Text(
                  l10n.invoiceMatchNoPayments,
                  key: const ValueKey('invoice-match-no-payments'),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              )
            else
              RadioGroup<String>(
                key: const ValueKey('invoicing-dashboard-radio-group'),
                groupValue: _paymentId,
                onChanged: (value) => setState(() {
                  _paymentId = value;
                  _error = null;
                }),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final left in widget.payments)
                      RadioListTile<String>(
                        key: ValueKey('invoice-match-payment-${left.id}'),
                        value: left.id,
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(
                          '${widget.currency.formatMinor(left.leftCents)}'
                          ' · ${dateFormat.format(left.entry.on)}'
                          '${left.entry.description.isEmpty ? '' : ' · ${ledgerWordsOf(l10n).of(left.entry)}'}',
                        ),
                      ),
                  ],
                ),
              ),
            if (over) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.invoiceMatchOver(widget.currency
                        .formatMinor(paid - widget.dueCents)),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              RadioGroup<MatchResolution>(
                key: const ValueKey('invoicing-dashboard-invoice-match-credit-note'),
                groupValue: _overResolution,
                onChanged: (v) =>
                    setState(() => _overResolution = v ?? _overResolution),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  RadioListTile<MatchResolution>(
                    key: const ValueKey('invoice-match-credit-note'),
                    value: MatchResolution.overCreditNote,
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.invoiceMatchCreditNote),
                  ),
                  RadioListTile<MatchResolution>(
                    key: const ValueKey('invoice-match-force'),
                    value: MatchResolution.overForced,
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.invoiceMatchForce),
                  ),
                ]),
              ),
            ],
            if (under) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.invoiceMatchUnder(widget.currency
                        .formatMinor(widget.dueCents - paid)),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            AppTextField(
              key: const ValueKey('invoice-match-note'),
              controller: _note,
              label: l10n.invoiceMatchNoteLabel,
              maxLines: 2,
              error: _error,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('invoicing-dashboard-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        if (widget.onReceive case final receive? when widget.payments.isEmpty)
          FilledButton(
            key: const ValueKey('invoice-match-receive'),
            onPressed: () {
              Navigator.of(context).pop();
              receive();
            },
            child: Text(l10n.invoicePaymentReceived),
          )
        else
          FilledButton(
            key: const ValueKey('invoice-match-confirm'),
            onPressed: payment == null ? null : _submit,
            child: Text(l10n.invoiceMatchAction),
          ),
      ],
    );
  }
}
