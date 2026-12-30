// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/purchase_commands.dart';
import '../application/state_purchase_tax.dart';
import '../data/supabase_purchase_repository.dart';
import '../data/supabase_purchase_tax_repository.dart';
import '../domain/purchase_tax_repository.dart';
import '../domain/to_pay.dart';
import 'credit_providers.dart';
import 'recorded_purchases.dart';
import 'supplier_providers.dart' show shownWithSuppliers;

// #4512 -- the business's expense categories are read where a purchase is filed
export 'accounting_export_profile_providers.dart';
export 'charge_code_providers.dart';
export 'expense_category_providers.dart';
export 'payment_term_profile_providers.dart';
export 'service_category_providers.dart';
export 'vat_filing_profile_providers.dart';

final purchaseRepositoryProvider = Provider<PurchaseRepository>(
  (ref) => SupabasePurchaseRepository(ref.watch(moneyClientProvider)),
);

/// The tax of an approved bill, stated afterwards, and the bills a return leaves out.
final purchaseTaxRepositoryProvider = Provider<PurchaseTaxRepository>(
  (ref) => SupabasePurchaseTaxRepository(ref.watch(moneyClientProvider)),
);

/// Stating the VAT of a bill, one for each sheet that is open.
final statePurchaseTaxProvider = Provider.autoDispose<StatePurchaseTax>(
  (ref) => StatePurchaseTax(ref.watch(purchaseTaxRepositoryProvider)),
);

/// The bills the VAT return of a period leaves out, and those it counts without a date.
final vatLeftOutProvider = FutureProvider.autoDispose
    .family<List<VatLeftOut>, ({String workspaceId, DateTime start, DateTime end})>(
      (ref, key) => ref.watch(purchaseTaxRepositoryProvider).leftOut(key.workspaceId, key.start, key.end),
      name: 'vatLeftOutProvider',
    );

/// Capturing a supplier bill or a member's receipt.
final purchaseCommandProvider = Provider<PurchaseCommands>(
  (ref) => PurchaseCommands(ref.watch(purchaseRepositoryProvider)),
);

/// The purchase documents the signed-in person may read, newest first.
final purchasesProvider = FutureProvider.autoDispose
    .family<List<PurchaseSummary>, String>(
      (ref, workspaceId) =>
          ref.watch(purchaseRepositoryProvider).fetchPurchases(workspaceId),
      name: 'purchasesProvider',
    );

/// One document with its lines and evidence, as the pages show it: its supplier is invented while the app is filmed.
final purchaseDetailProvider = FutureProvider.autoDispose
    .family<PurchaseDetail, ({String workspaceId, String purchaseId})>(
      (ref, key) => shownWithSuppliers(
        ref,
        key.workspaceId,
        ref.watch(purchaseRepositoryProvider).fetchDetail(key.workspaceId, key.purchaseId),
        recordingPurchaseDetail,
      ),
      name: 'purchaseDetailProvider',
    );

/// What the space owes for approved purchases: a member's own claims, a
/// manager's all of them. The creditors are invented while the app is filmed.
final payablesProvider = FutureProvider.autoDispose
    .family<List<PayableRow>, String>(
      (ref, workspaceId) => shownWithSuppliers(
        ref,
        workspaceId,
        ref.watch(purchaseRepositoryProvider).fetchPayables(workspaceId),
        (rows, keys) => [for (final r in rows) recordingPayable(r, keys)],
      ),
      name: 'payablesProvider',
    );

/// The first `pages` pages of what is still to pay, or of what is paid. It is read again from its start, so after a change the
/// pages always follow one another. The creditors are invented while the app is filmed.
final toPayProvider = FutureProvider.autoDispose
    .family<ToPayPage, ({String workspaceId, ToPayQuestion question, int pages})>(
      (ref, key) => shownWithSuppliers(
        ref,
        key.workspaceId,
        readToPay(ref.watch(purchaseRepositoryProvider), key.workspaceId, key.question, pages: key.pages),
        recordingToPay,
      ),
      name: 'toPayProvider',
    );

/// What the suppliers owe the space for credit notes, as the server lists it: what is left first, the newest first. The
/// suppliers are invented while the app is filmed.
final supplierCreditsProvider = FutureProvider.autoDispose
    .family<List<SupplierCredit>, String>(
      (ref, workspaceId) => shownWithSuppliers(
        ref,
        workspaceId,
        ref.watch(purchaseRepositoryProvider).fetchSupplierCredits(workspaceId),
        (credits, keys) => [for (final c in credits) recordingSupplierCredit(c, keys)],
      ),
      name: 'supplierCreditsProvider',
    );

/// The exchange rate recorded with a purchase in another currency than the
/// space's; null when none is.
final purchaseExchangeRateProvider = FutureProvider.autoDispose
    .family<DocumentExchangeRate?, ({String workspaceId, String purchaseId})>(
      (ref, key) => ref
          .watch(purchaseRepositoryProvider)
          .fetchExchangeRate(key.workspaceId, key.purchaseId),
      name: 'purchaseExchangeRateProvider',
    );

/// The sources an exchange rate may name, in display order.
final exchangeRateSourcesProvider = FutureProvider.autoDispose<List<String>>(
  (ref) => ref.watch(purchaseRepositoryProvider).fetchExchangeRateSources(),
  name: 'exchangeRateSourcesProvider',
);
