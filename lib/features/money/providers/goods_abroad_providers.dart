// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Writing what is missing before goods that cross a border can be invoiced.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/read_to_end.dart';
import '../application/goods_abroad_commands.dart';
import '../data/supabase_goods_abroad_repository.dart';
import '../data/supabase_goods_proofs_repository.dart';
import '../domain/customer_address.dart';
import '../domain/goods_abroad.dart';
import 'billing_customer_providers.dart' show billingCustomersWithOneTimeProvider;
import 'credit_providers.dart' show moneyClientProvider;
import 'customer_address_providers.dart' show customerAddressesProvider;
import 'customer_contact_providers.dart' show CustomerKey;
import 'vat_declaration_providers.dart' show businessTaxesProvider, vatRegimeOfBusiness;

/// Where a confirmed home VAT and a missing country are written.
final goodsAbroadRepositoryProvider = Provider<GoodsAbroadRepository>(
  (ref) => SupabaseGoodsAbroadRepository(ref.watch(moneyClientProvider)),
);

/// Where the papers that prove goods without VAT are kept.
final goodsProofsRepositoryProvider = Provider<GoodsProofsRepository>(
  (ref) => SupabaseGoodsProofsRepository(ref.watch(moneyClientProvider)),
);

/// What is known of a customer for goods on a document being written. No silent retry: the form offers its own.
final goodsAbroadFactsProvider = FutureProvider.autoDispose.family<GoodsAbroadFacts?, CustomerKey>(
  name: 'goodsAbroadFactsProvider',
  (ref, customer) => ref.watch(goodsAbroadRepositoryProvider).facts(customer.workspaceId, customer.subjectId),
  retry: (_, _) => null,
);

/// What the form of a quote or an order reads of a customer: the facts and, where goods are delivered, the saved addresses;
/// with the business's own tax reference, which knows a country under both of its codes, and its VAT regime.
typedef GoodsFormReads = ({GoodsAbroadFacts facts, List<CustomerAddress> addresses, TaxReferenceSet taxes, String regime});

/// The reads of a form for one customer, together, so that neither is shown without the other. Null where nothing is known.
final goodsFormReadsProvider = FutureProvider.autoDispose
    .family<GoodsFormReads?, ({CustomerKey customer, bool delivered})>(
      name: 'goodsFormReadsProvider',
      // held to its end: whether saved addresses are read depends on who the customer is
      (ref, key) => readToEnd(ref, () async {
        final (:workspaceId, :subjectId) = key.customer;
        final reference = ref.watch(businessTaxesProvider.future);
        final business = vatRegimeOfBusiness(ref);
        final facts = await ref.watch(goodsAbroadFactsProvider(key.customer).future);
        final taxes = await reference;
        final regime = await business;
        if (facts == null || taxes == null) return null;
        const none = <CustomerAddress>[];
        if (!key.delivered) return (facts: facts, addresses: none, taxes: taxes, regime: regime);
        final customers = await ref.watch(billingCustomersWithOneTimeProvider(workspaceId).future);
        // a member of the business is no billing customer and has no saved addresses to read
        if (!customers.any((c) => c.subjectId == subjectId)) return (facts: facts, addresses: none, taxes: taxes, regime: regime);
        final addresses = await ref.watch(customerAddressesProvider(key.customer).future);
        return (facts: facts, addresses: addresses, taxes: taxes, regime: regime);
      }),
      retry: (_, _) => null,
    );

/// Whether an order can invoice goods for a customer abroad where an invoice written free cannot: only a business that charges
/// VAT, in a country whose rule is known.
final goodsOrderCanProvider = FutureProvider.autoDispose.family<bool, CustomerKey>(
  name: 'goodsOrderCanProvider',
  (ref, customer) async {
    final (reference, business, read) = (
      ref.watch(businessTaxesProvider.future), vatRegimeOfBusiness(ref), ref.watch(goodsAbroadFactsProvider(customer).future), //
    );
    final (taxes, regime, facts) = (await reference, await business, await read);
    return taxes != null && facts != null && facts.orderCan(taxes, regime);
  },
  retry: (_, _) => null,
);

/// Who said that the home VAT is right for the goods of an invoice.
final invoiceHomeVatProvider = FutureProvider.autoDispose
    .family<List<GoodsHomeVatSaid>, ({String workspaceId, String invoiceId})>(
      name: 'invoiceHomeVatProvider',
      (ref, invoice) => ref.watch(goodsAbroadRepositoryProvider).saidOnInvoice(invoice.workspaceId, invoice.invoiceId),
    );

/// The answers a person gives about goods abroad.
final goodsAbroadCommandsProvider = Provider<GoodsAbroadCommands>(
  (ref) => GoodsAbroadCommands(ref.watch(goodsAbroadRepositoryProvider)),
);
