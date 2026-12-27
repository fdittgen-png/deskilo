// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The records an accounting map of one connection can stand for: the posting
// roles of its issuer's chart, the business's VAT rates, its members, its
// sites and its suppliers.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/text/collation.dart';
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
      final chartRead = ref.watch(bookChartProvider.future);
      final ratesRead = ref.watch(vatRatesProvider.future);
      final suppliersRead = ref.watch(suppliersProvider(scope.workspaceId).future);
      final space = ref.watch(accountingSystemsScopeProvider);
      final chart = await chartRead;
      final rates = await ratesRead;
      final suppliers = await suppliersRead;
      List<AccountingMapChoice> byName(MapChoiceGroup g, Map<String, String> names) =>
          partyChoices(g, names)..sort((a, b) => compareNames(a.name, b.name));
      return AccountingMapChoices(
        chart: chartChoices(
          mappings: chart.mappings,
          accounts: chart.accounts,
          issuerSiteId: scope.issuerSiteId,
        ),
        rates: rateChoices(rates, space.countryCode),
        members: byName(MapChoiceGroup.member, space.memberNames),
        sites: byName(MapChoiceGroup.site, space.issuers),
        suppliers: byName(MapChoiceGroup.supplier, activeSupplierNames(suppliers)),
      );
    }, name: 'accountingMapChoicesProvider');
