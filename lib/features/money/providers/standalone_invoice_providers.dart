// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show SupplyClass;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/settings/setting_defaults.g.dart';
import '../application/issue_credit_note.dart';
import '../application/issue_standalone_invoice.dart';
import '../data/supabase_invoice_goods_catalogue.dart';
import '../data/supabase_invoice_service_catalogue.dart';
import '../data/supabase_standalone_invoice_commands.dart';
import '../domain/invoice_goods.dart';
import '../domain/invoice_services.dart';
import '../domain/item_offer.dart';
import '../domain/payment_term_profile.dart' show offeredDueOn, profileInForce;
import '../domain/service_item.dart';
import '../domain/standalone_invoice.dart';
import 'business_day_provider.dart';
import 'credit_providers.dart' show moneyClientProvider;
import 'money_providers.dart' show dunningRulesProvider;
import 'money_queries_providers.dart';
import 'payment_term_profile_providers.dart' show documentPaymentTermProfilesProvider, paymentTermProfileRepositoryProvider;

/// #4165 -- what a person does to a standalone draft. The Demo overrides it.
final standaloneInvoiceCommandsProvider = Provider<StandaloneInvoiceCommands>(
  (ref) => SupabaseStandaloneInvoiceCommands(ref.watch(moneyClientProvider)),
);

/// #4433 -- the items a business keeps in stock, for a goods line. The Demo overrides it.
final invoiceGoodsCatalogueProvider = Provider<InvoiceGoodsCatalogue>(
  (ref) => SupabaseInvoiceGoodsCatalogue(ref.watch(moneyClientProvider)),
);

/// #4433 -- the items a goods line may sell in a business, read once per composer.
final invoiceGoodsItemsProvider = FutureProvider.autoDispose.family<List<InvoiceGoodsItem>, String>(
  (ref, workspaceId) => ref.watch(invoiceGoodsCatalogueProvider).items(workspaceId),
  retry: (_, _) => null,
  name: 'invoiceGoodsItemsProvider',
);

/// #4510 -- the services of the catalogue a quote or an invoice line may be picked from. The Demo overrides it.
final invoiceServiceCatalogueProvider = Provider<InvoiceServiceCatalogue>(
  (ref) => SupabaseInvoiceServiceCatalogue(ref.watch(moneyClientProvider)),
);

/// #4510 -- the catalogue as a list of the business's service rows (the Demo's): the active ones that are not kept in stock.
class ServiceItemCatalogue implements InvoiceServiceCatalogue {
  ServiceItemCatalogue(this._read, {this.saleUnitOf});

  final Future<List<ServiceItem>> Function(String workspaceId) _read;

  /// The unit a service says it is sold in, by its workspace and its id; null: no service says one.
  final Future<String?> Function(String workspaceId, String serviceId)? saleUnitOf;

  @override
  Future<List<InvoiceService>> services(String workspaceId) async => [
    for (final s in await _read(workspaceId))
      // goods are named by the goods catalogue; one made of others counts nothing and is goods all the same
      if (ItemOffer.sells(s) && s.stock == null && s.kind == ItemKind.service)
        InvoiceService(
          id: s.id,
          name: s.name,
          priceCents: s.priceCents,
          vatRateId: s.vatRateId.isEmpty ? null : s.vatRateId,
          supply: s.supplyClass == SupplyClass.general ? 'general' : 'property',
          promotion: s.promotion,
          saleUnit: await saleUnitOf?.call(workspaceId, s.id),
          durationMinutes: s.durationMinutes,
        ),
  ];
}

/// #4510 -- the services a line may be picked from in a business, read once per composer; #4681 at their price of the
/// business's day, a promotion while it runs.
final invoiceServicesProvider = FutureProvider.autoDispose.family<List<InvoiceService>, String>(
  (ref, workspaceId) async {
    final day = ref.watch(businessDayProvider);
    final promotions = featureOn(ref.watch(enabledFeatureKeysProvider), 'promotions', byDefault: false);
    final services = await ref.watch(invoiceServiceCatalogueProvider).services(workspaceId);
    return [for (final s in services) s.on(day, promotionsOn: promotions)];
  },
  retry: (_, _) => null,
  name: 'invoiceServicesProvider',
);

/// #4165 -- issuing once and looking for the answer by the attempt's request id.
final standaloneIssuanceProvider = Provider<StandaloneIssuance>(
  (ref) => StandaloneIssuance(
    ref.watch(standaloneInvoiceCommandsProvider),
    ref.watch(invoiceQueriesProvider),
  ),
);

/// #4558 -- a credit note of an issued invoice, sent once and looked for by the attempt's request id.
final creditNoteIssuanceProvider = Provider<CreditNoteIssuance>(
  (ref) => CreditNoteIssuance(
    ref.watch(standaloneInvoiceCommandsProvider),
    ref.watch(invoiceQueriesProvider),
  ),
);

/// #4426 -- the days a new invoice's due date is offered after its service date: the workspace's payment term, the
/// setting `dunning.first_after_days` the server freezes a standalone invoice's maturity from ("the workspace payment
/// term of N days"), so the preview and the issued invoice agree. While the setting is not read, or the workspace has not
/// set it, the registry's own default stands: the number the server falls back to. The value is read from the rules the
/// app holds (the settings snapshot when it carries one); a platform-scope override the snapshot does not carry is not seen
/// here, so the offered date can differ from the server's until the person sets one (recorded on #4426).
final invoiceDueDaysProvider = Provider<int>(
  (ref) => ref.watch(dunningRulesProvider).value?.firstAfterDays ?? SettingDefaults.dunningFirstAfterDays,
);

/// Says the day a document of a customer is due under the terms of payment in force.
typedef TermsDueOn = Future<DateTime> Function(String workspaceId, String memberId, DateTime day);

/// The day an invoice made on a day is due: after the customer's own terms of payment, else those of the business, and
/// within the year a document allows, as `invoice_terms_due` and the sale of a pass say it on the server. The profiles are
/// awaited, so the day is right also where nothing has read them yet.
final termsDueOnProvider = Provider<TermsDueOn>((ref) => (workspaceId, memberId, day) async {
  final profiles = await ref.read(documentPaymentTermProfilesProvider.future);
  final own = profiles.isEmpty
      ? null
      : await ref.read(paymentTermProfileRepositoryProvider).memberProfileId(workspaceId, memberId);
  final due = offeredDueOn(day, profileInForce(profiles, own), days: ref.read(invoiceDueDaysProvider));
  final last = DateTime(day.year, day.month, day.day + 365);
  return due.isAfter(last) ? last : due;
});
