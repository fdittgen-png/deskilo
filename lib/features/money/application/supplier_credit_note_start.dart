// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a new credit note of a supplier starts from: its bill, what each line of it can take back, and the bill's rate.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../../core/features/enabled_feature_keys.dart';
import '../domain/purchase.dart';
import '../domain/supplier_credit_note.dart';
import '../providers/credit_providers.dart';
import '../providers/purchase_order_providers.dart';
import '../providers/purchase_providers.dart';

/// The bill a credit note corrects, with what the form is filled in with.
class CreditNoteStart {
  const CreditNoteStart({required this.bill, required this.lines, this.rate});

  final PurchaseDetail bill;

  /// The lines a note can take back; one that charged nothing is not among them.
  final List<CreditableLine> lines;

  /// The exchange rate recorded with a bill in another currency.
  final ExchangeRateEntry? rate;

  /// What the bill still owes its supplier.
  int get owedCents =>
      bill.obligations.where((o) => o.creditorKind == CreditorKind.supplier).fold(0, (sum, o) => sum + o.remainingCents);
}

/// Reads the bill [billId] and what of it was accepted, from the providers of its page, for as long as the read takes.
Future<CreditNoteStart> readCreditNoteStart(WidgetRef ref, String workspaceId, String billId) async {
  // one container for every read: the page that asked may be gone before the last answer
  final container = ProviderScope.containerOf(ref.context, listen: false);
  Future<T> read<T>(ProviderListenable<Future<T>> provider) {
    final held = container.listen(provider, (_, _) {});
    return held.read().whenComplete(held.close);
  }

  final space = ref.read(spaceCurrencyProvider) ?? '';
  final ordersOn = featureOn(ref.read(enabledFeatureKeysProvider), purchaseOrdersKey, byDefault: false);
  final bill = await read(purchaseDetailProvider((workspaceId: workspaceId, purchaseId: billId)).future);
  final currency = bill.summary.currency;
  final match = ordersOn
      ? await read(billMatchProvider((workspaceId: workspaceId, purchaseId: billId, currency: currency)).future)
      : null;
  final step = ordersOn ? await read(purchaseUnitStepProvider(workspaceId).future) : null;
  final rate = currency.isEmpty || currency == space
      ? null
      : await read(purchaseExchangeRateProvider((workspaceId: workspaceId, purchaseId: billId)).future);
  return CreditNoteStart(
    bill: bill,
    lines: [
      for (final l in creditableLinesOf(bill, match: match?.comparison, unitStep: step))
        if (l.line.grossCents > 0) l,
    ],
    rate: rate?.entry,
  );
}
