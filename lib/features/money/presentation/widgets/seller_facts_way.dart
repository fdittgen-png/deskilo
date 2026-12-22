// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a refused document leads when what it lacks is the business's own: the short sheet, the legal identity page for
// what the sheet cannot ask, or a sentence for a person who may change neither.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../application/issue_month_readiness.dart' show isBusinessEssential;
import '../../domain/invoice_missing.dart';
import '../../domain/seller_facts.dart';
import '../screens/money_view_data.dart';
import 'seller_facts_sheet.dart';

/// What to offer beside a refusal: a button ([label] with [open]), or the [note] that says who can enter the facts.
/// All three are null when nothing missing is the business's own.
typedef SellerFactsWay = ({String? label, VoidCallback? open, String? note});

/// The way to enter the business's own facts among the [missing] ones. [onFilled] runs after the sheet saved them, so
/// the document can be judged again. Call it while building: it follows the person's rights.
SellerFactsWay sellerFactsWayOf(
  BuildContext context,
  WidgetRef ref,
  List<String> missing, {
  required VoidCallback onFilled,
}) {
  final l10n = context.l10n;
  final own = missing.any(
    (key) => isBusinessEssential(key) && InvoiceMissing.fromWire(key) != InvoiceMissing.invoiceFeatureDisabled,
  );
  if (!own) return (label: null, open: null, note: null);
  if (!MoneyViewData.mayChangeLegalIdentity(ref)) return (label: null, open: null, note: l10n.sellerFactsOwner);
  if (!sellerFactsCanAnswer(missing)) {
    return (
      label: l10n.invoiceEInvoiceGapsOpenIdentity,
      open: () => unawaited(context.push(Routes.legalIdentity)),
      note: null,
    );
  }
  return (
    label: l10n.sellerFactsEnter,
    open: () async {
      if (await showSellerFactsSheet(context, MoneyViewData.storedSeller(ref), missing)) onFilled();
    },
    note: null,
  );
}

/// What a refused action [said], and under it the way to the business's own facts it named in [missing].
class RefusalWithSellerFacts extends ConsumerWidget {
  const RefusalWithSellerFacts({
    super.key,
    required this.said,
    required this.saidKey,
    required this.missing,
    required this.onFilled,
    this.style,
  });

  final String said;
  final Key saidKey;

  /// The facts the refusal named, as the server's stable keys; empty for any other answer.
  final List<String> missing;

  /// Runs after the sheet saved the facts: what was said no longer holds.
  final VoidCallback onFilled;
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final way = sellerFactsWayOf(context, ref, missing, onFilled: onFilled);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(said, key: saidKey, style: style),
        if (way.note case final note?) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(note, key: const ValueKey('seller-facts-note')),
        ],
        if (way.label case final label?)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(key: const ValueKey('seller-facts-open'), onPressed: way.open, child: Text(label)),
          ),
      ],
    );
  }
}
