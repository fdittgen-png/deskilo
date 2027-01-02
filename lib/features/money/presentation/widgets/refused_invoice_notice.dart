// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a sale lacks when the server refused its invoice, said where the sale stands.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../domain/invoice_issue_readiness.dart';
import 'invoice_missing_banner.dart';

/// The facts an invoice was refused for, each in the words of the page of the invoices, and the way to enter those of the
/// business: for whoever may change them a button, for anybody else who sells the sentence that says who can. Nothing
/// while no fact is [missing]. It is for the people of the business: a customer is never shown the list.
class RefusedInvoiceNotice extends StatelessWidget {
  const RefusedInvoiceNotice({super.key, required this.missing, required this.onFilled});

  /// The facts the refusal named, as the server's stable keys.
  final List<String> missing;

  /// Runs after the business's facts were entered: the refusal no longer holds, and the sale can be sent again.
  final VoidCallback onFilled;

  @override
  Widget build(BuildContext context) => missing.isEmpty
      ? const SizedBox.shrink()
      : InvoiceMissingBanner(
          l10n: context.l10n,
          block: InvoiceIssueReadiness.blockOf(missing),
          missing: missing,
          onFilled: onFilled,
        );
}
