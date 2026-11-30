// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The records an accounting map of one connection can stand for: the posting
// roles of its issuer's chart, the business's VAT rates, its members, its
// sites and its suppliers.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/text/collation.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/accounting_map_choices.dart';
import 'book_profile_providers.dart';
import 'money_providers.dart';
import 'supplier_providers.dart';

/// What the maps of the connection of [issuerSiteId] can be picked from. A
/// record that cannot be read leaves its list empty and the read failing
/// shows: the picker never offers a record it did not read.
final accountingMapChoicesProvider = FutureProvider.autoDispose
    .family<AccountingMapChoices, ({String workspaceId, String issuerSiteId})>((
      ref,
      scope,
    ) async {
      final chart = await ref.watch(bookChartProvider.future);
      final rates = await ref.watch(vatRatesProvider.future);
      final suppliers = await ref.watch(suppliersProvider(scope.workspaceId).future);
      final sites = await ref.watch(sitesProvider.future);
      final members = await ref.watch(memberNamesProvider.future);
      final country = ref.watch(currentWorkspaceProvider).value?.countryCode ?? '';
      List<AccountingMapChoice> byName(MapChoiceGroup g, Map<String, String> names) =>
          partyChoices(g, names)..sort((a, b) => compareNames(a.name, b.name));
      return AccountingMapChoices(
        chart: chartChoices(
          mappings: chart.mappings,
          accounts: chart.accounts,
          issuerSiteId: scope.issuerSiteId,
        ),
        rates: rateChoices(rates, country),
        members: byName(MapChoiceGroup.member, members),
        sites: byName(MapChoiceGroup.site, {for (final s in sites) s.id: s.name}),
        suppliers: byName(MapChoiceGroup.supplier, activeSupplierNames(suppliers)),
      );
    });
