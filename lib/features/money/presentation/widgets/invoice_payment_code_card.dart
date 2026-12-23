// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How an open invoice in Me is paid by transfer: the details to copy, and the
// code a bank app scans. Nobody scans the phone in their own hand, so on a
// narrow screen the copy button leads and the code is folded.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/credit_transfer_code.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart';
import '../invoice_payment_code.dart' show knownBalanceOf, paymentCodeOf;

/// The payment details and code of [invoice] for what is still to pay, followed live: a payment that arrives takes them
/// away. Nothing where the invoice has no code, while its payments are not known, and while the screen is recorded: the
/// code holds the account number.
class InvoicePaymentCodeCard extends ConsumerWidget {
  const InvoicePaymentCodeCard({super.key, required this.invoice});

  /// From this window width on the code stands open.
  // content-fit: a screen this wide is not the phone that scans, and the code leaves the actions in sight
  static const double openFromWidth = 768;

  /// The side of the code on the screen.
  static const double _side = 200;

  final Invoice invoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(recordingPrivacyProvider)) return const SizedBox.shrink();
    final all = ref.watch(shownInvoicesProvider);
    // The invoice as the archive holds it now: it may have been voided or regrouped since the page opened.
    final live = all.settled?.where((i) => i.id == invoice.id).firstOrNull ?? invoice;
    final owed = knownBalanceOf(live, all, ref.watch(invoiceMatchesProvider));
    final code = paymentCodeOf(live, owed, ref.watch(currentWorkspaceProvider).settled);
    if (code == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final amount = appFormatOf(context).moneyNamed(live.currency).formatMinor(code.amountCents);
    final open = MediaQuery.sizeOf(context).width >= openFromWidth;
    final picture = _picture(context, code, amount);
    return Padding(
      key: const ValueKey('invoice-payment-code'),
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('invoice-payment-code-copy'),
            icon: const Icon(Icons.copy_outlined),
            label: Text(l10n.payCodeCopy),
            onPressed: () => _copy(context, code, amount),
          ),
          if (open)
            Padding(padding: const EdgeInsets.only(top: AppSpacing.md), child: picture)
          else
            ExpansionTile(
              key: const ValueKey('invoice-payment-code-fold'),
              title: Text(l10n.payCodeShow),
              children: [picture],
            ),
        ],
      ),
    );
  }

  /// Puts who to pay, the account, the amount and the invoice number on the clipboard and says so.
  Future<void> _copy(BuildContext context, CreditTransferCode code, String amount) async {
    final l10n = context.l10n;
    await Clipboard.setData(
      ClipboardData(text: l10n.payCodeDetails(code.name, code.iban, amount, code.remittance)),
    );
    if (context.mounted) AppSnack.success(context, l10n.payCodeCopied);
  }

  /// The code with what to do with it and the amount in digits.
  Widget _picture(BuildContext context, CreditTransferCode code, String amount) {
    final theme = Theme.of(context);
    return Column(
      children: [
        QrImageView(
          key: const ValueKey('invoice-payment-code-picture'),
          data: code.text,
          size: _side,
          errorCorrectionLevel: QrErrorCorrectLevel.M,
          // dark on white in every theme: bank apps do not read an inverted code
          backgroundColor: Colors.white,
          semanticsLabel: context.l10n.payCodeScan,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(context.l10n.payCodeScan, style: theme.textTheme.bodySmall),
        Text(amount, style: theme.textTheme.titleMedium),
      ],
    );
  }
}
