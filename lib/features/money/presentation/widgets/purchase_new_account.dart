// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The new account of a linked business on the page of a purchase.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../providers/einvoice_inbox_providers.dart';
import 'linked_invoice_notes.dart';

/// Tells whoever approves the purchase [purchaseId] of every invoice it rests on whose linked business asks to be paid on an
/// account it was never paid on; nothing on a purchase that came another way or was decided.
class PurchaseNewAccount extends ConsumerWidget {
  const PurchaseNewAccount({required this.workspaceId, required this.purchaseId, super.key});

  final String workspaceId;
  final String purchaseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asked = purchaseNewAccountsProvider((workspaceId: workspaceId, purchaseId: purchaseId));
    final read = ref.watch(asked).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    return switch (read) {
      AsyncValue(value: final entries?) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in entries)
            LinkedInvoiceNewAccount(key: ValueKey(entry.document.id), workspaceId: workspaceId, entry: entry),
        ],
      ),
      // an unread warning is not the same as none: the person is told before they pay
      AsyncError(:final error) => ReadFailureBanner(
        error: error,
        retryKey: const ValueKey('purchase-new-account-retry'),
        onRetry: () => ref.invalidate(asked),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
