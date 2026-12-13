// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 (CS4) -- the till: a full-screen basket served in seconds. The items are keys; a tap rings one up (a second tap
// one more); a line's quantity is an exact decimal typed on it; the server prices the basket and makes the sale in one
// command. Where the country does not allow the counter yet, the till says which operation and offers nothing: nothing
// is numbered and nothing is taken. #4746: the page; its gates are till_gates.dart, the selling till_counter.dart.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/ui/kit/page_back_button.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../../core/ui/loading_view.dart';
import '../domain/counter_till.dart';
import 'counter_readiness_panel.dart';
import 'till_counter.dart' show TillScanReader;
import 'till_gates.dart';
import 'till_invoice_payment_task.dart';

export 'till_counter.dart' show TillScanReader;

/// The till. [keys] are the items it offers, read by the route from the stock: the till does not know the stock.
class TillScreen extends ConsumerWidget {
  const TillScreen({super.key, required this.workspaceId, required this.keys, this.scan, this.currency = ''});

  /// The open business; null while it is being read.
  final String? workspaceId;
  final AsyncValue<List<TillKey>> keys;

  /// #4436 -- reads a scanned code (an item, or one piece by its tag); null where the business uses no scanner.
  final TillScanReader? scan;

  /// #4373 -- the business's currency: the digits of its minor unit, for the offline sales.
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaceId = this.workspaceId;
    return Scaffold(
      appBar: AppBar(leading: PageBackButton.fallback(context),
        title: PageTitle(context.l10n.tillTitle),
        actions: [
          // #4185 -- the receipts the till made: share, correct, give back, take back, settle a card
          IconButton(
            key: const ValueKey('till-receipts'),
            tooltip: context.l10n.counterSaleOpenReceipts,
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () => context.push(Routes.tillReceipts),
          ),
          // #4970 -- a customer pays an invoice already issued
          if (workspaceId != null) TillPayInvoiceAction(workspaceId: workspaceId, currency: currency),
          if (workspaceId != null)
            IconButton(
              key: const ValueKey('till-readiness'),
              tooltip: context.l10n.tillReadinessOpen,
              icon: const Icon(Icons.fact_check_outlined),
              onPressed: () => unawaited(showCounterReadinessSheet(context, workspaceId: workspaceId)),
            ),
          HelpDot(context.l10n.tillTitle, anchor: MoneyHelpAnchor.moneyTill),
        ],
      ),
      body: workspaceId == null ? const LoadingView() : TillReadinessGate(workspaceId: workspaceId, keys: keys, scan: scan, currency: currency),
    );
  }
}
