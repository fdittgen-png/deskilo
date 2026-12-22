// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1916 / #4105 -- what stops the issue, each essential in words; when one is
// the business's own (its address, its tax identity), the short sheet that
// asks for it, or the way to the legal identity for what the sheet cannot ask.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/inline_banner.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/invoice_issue_readiness.dart';
import '../invoice_issue_block_text.dart';
import 'invoice_missing_sales_tax.dart';
import 'seller_facts_way.dart';

/// The essentials [missing] for an issue blocked as [block].
class InvoiceMissingBanner extends ConsumerWidget {
  const InvoiceMissingBanner({
    super.key,
    required this.l10n,
    required this.block,
    required this.missing,
    required this.onFilled,
  });

  final AppLocalizations l10n;
  final InvoiceIssueBlock block;
  final List<String> missing;

  /// Runs after the business's facts were entered: the issue is judged again.
  final VoidCallback onFilled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final way = sellerFactsWayOf(context, ref, missing, onFilled: onFilled);
    return InlineBanner(
      key: const ValueKey('invoice-missing-essentials'),
      icon: Icons.rule_folder_outlined,
      text: [
        '${invoiceIssueBlockTitle(l10n, block)}:',
        for (final key in missing) '• ${invoiceMissingLabel(l10n, key)}',
        ?way.note,
      ].join('\n'),
      actionLabel: way.label,
      onAction: way.open,
    );
  }
}
