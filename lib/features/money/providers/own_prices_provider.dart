// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show yearMonth;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../../../core/data/read_to_end.dart';
import '../../../core/time/business_day.dart';
import '../../../core/time/clock.dart';
import '../../plan/providers/accessory_providers.dart';
import '../../plan/providers/floor_plan_providers.dart';
import '../domain/own_price_groups.dart' show PriceTax;
import '../domain/own_prices.dart';
import '../domain/report_facts.dart';
import 'credit_providers.dart' show businessChargesVatProvider;
import 'money_providers.dart';
import 'money_workspace_seam.dart';

/// The one reader of a member's terms: what the member pays this month, or in the month they join when that is later. The
/// agreement and the page in Me ask it. It reads what the server lets the person read of the member, their statement and
/// their deal; one part that cannot be read fails the whole, so no price of the catalogue stands in for a deal.
final _ownPricesProvider = FutureProvider.autoDispose.family<OwnPrices, String>((ref, memberId) => readToEnd(ref, () async {
  final timezone = ref.watch(currentWorkspaceProvider).value?.timezone;
  final today = businessDateOf(ref.watch(clockProvider).now(), timezone);
  final negotiates = ref.watch(priceNegotiationsOnProvider);
  final mine = ref.watch(myMemberProvider).value;
  final member = mine?.id == memberId
      ? mine
      : (await ref.watch(workspaceMembersProvider.future)).withCustomers.where((m) => m.id == memberId).firstOrNull;
  final joined = switch (member?.joinedAt) {
    final at? => businessDateOf(at, timezone),
    null => today,
  };
  final month = joined.isAfter(today) ? joined : today;
  // one after the other: the failure that reaches the person is the server's own answer
  final statement = await ref.watch(memberStatementProvider(memberId, yearMonth(month.year, month.month)).future);
  if (statement == null) throw StateError('the statement of the member did not answer');
  final bands = await ref.watch(feeBandsProvider.future);
  final deals = negotiates ? await ref.watch(priceNegotiationProvider(memberId).future) : null;
  return ownPricesOf(month: month, statement: statement, bands: bands, deals: deals);
}), name: '_ownPricesProvider', retry: (_, _) => null); // what it reads is asked again by itself

/// The tax the prices of the open business hold: none for a business that charges none, the sales tax where its country
/// has one, VAT otherwise.
final _priceTaxProvider = Provider.autoDispose<PriceTax>((ref) {
  if (!ref.watch(businessChargesVatProvider)) return PriceTax.none;
  final country = ref.watch(currentWorkspaceProvider).value?.countryCode ?? '';
  // the reference of the open business; it is asked again as soon as the business is ready
  final reference = ref.watch(readyWorkspaceContextProvider)?.taxReference.set;
  final salesTax = reference?.gateOf(country)?.salesTaxMode ?? false;
  return salesTax ? PriceTax.salesTax : PriceTax.vat;
});

/// Everything the agreement of a member states: their terms and what the business offers for a price. The document sent by
/// the business, the one the member fetches, the designer and the page in Me read this one.
final agreementFactsProvider = FutureProvider.autoDispose.family<AgreementFacts, String>((ref, memberId) => readToEnd(ref, () async {
  final prices = await ref.watch(_ownPricesProvider(memberId).future);
  final bands = await ref.watch(feeBandsProvider.future);
  final services = await ref.watch(servicesProvider.future);
  final packages = await ref.watch(packagesProvider.future);
  final accessories = await ref.watch(accessoriesProvider().future);
  final levels = await ref.watch(levelsProvider.future);
  final plans = [
    for (final level in levels) await ref.watch(floorPlanProvider(level.id).future),
  ];
  return AgreementFacts(
    // the business's day dates the paper, as every paper of report_facts_of.dart
    now: onBusinessClock(ref.watch(clockProvider).now(), ref.watch(currentWorkspaceProvider).value?.timezone),
    prices: prices,
    workspace: ref.watch(currentWorkspaceProvider).value,
    bands: bands,
    services: services,
    packages: [
      for (final p in packages)
        if (p.active) p,
    ],
    levels: levels,
    offices: [for (final plan in plans) ...plan.offices],
    // #638 — desks are priced and billed too: a member could be charged a price their own agreement never named.
    desks: [for (final plan in plans) ...plan.desks],
    accessories: accessories,
    accessoriesCharged: ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.accessorySupplements),
    tax: ref.watch(_priceTaxProvider),
    association: ref.watch(sellerIsAssociationProvider),
  );
}), name: 'agreementFactsProvider', retry: (_, _) => null);

/// Asks everything a member's terms are read from once more, after a failure.
void askOwnPricesAgain(WidgetRef ref) => <ProviderOrFamily>[
  memberStatementProvider, priceNegotiationProvider, feeBandsProvider, servicesProvider, packagesProvider,
  accessoriesProvider, levelsProvider, floorPlanProvider,
].forEach(ref.invalidate);
