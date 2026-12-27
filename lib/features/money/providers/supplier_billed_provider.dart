// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The latest approved bills of a supplier, from the reads the purchases page makes: the list of the documents, then the lines of
// the few that count. An order form reads them for "Last paid" and for the VAT rate of a line.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/read_to_end.dart';
import '../domain/purchase.dart';
import '../domain/supplier_billed.dart';
import 'purchase_providers.dart';

/// How many bills of a supplier are opened: each is a read of its own, and an older price is no longer a guide.
const int _billsRead = 5;

/// The latest approved bills of one supplier of one business; held until each bill the list names is asked for.
final supplierBilledProvider = FutureProvider.autoDispose.family<SupplierBilled, ({String workspaceId, String supplierId})>((ref, key) => readToEnd(ref, () async {
  final documents = await ref.watch(purchasesProvider(key.workspaceId).future);
  final bills = [
    for (final d in documents)
      if (d.supplierId == key.supplierId && d.kind == PurchaseKind.bill && d.state == PurchaseState.approved)
        if (d.originalDate ?? d.receivedOn case final day?) (summary: d, day: day),
  ]..sort((a, b) => b.day.compareTo(a.day));
  final details = await Future.wait([
    for (final b in bills.take(_billsRead)) ref.watch(purchaseDetailProvider((workspaceId: key.workspaceId, purchaseId: b.summary.id)).future),
  ]);
  return SupplierBilled([
    for (final (i, d) in details.indexed) (day: bills[i].day, currency: d.summary.currency, lines: d.lines),
  ]);
}), name: 'supplierBilledProvider');
