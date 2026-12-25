// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customers among what search finds: those of the customers page, which open there, and those known only from an
// invoice, which open at their address beside the invoices. While the app is filmed both lists call a customer by the
// same invented name.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/context_l10n.dart';
import '../core/navigation/routes.dart';
import '../core/text/search_match.dart';
import '../features/money/domain/billing_customer.dart';
import '../features/money/providers/billing_customer_providers.dart';
import '../features/money/providers/recorded_invoices.dart';
import '../features/search/domain/search_result.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';
import 'route_access.dart' show mayOpen;
import 'search_reads.dart';

/// The source of the customers, for whoever their page opens for or who issues invoices; none for anybody else.
List<SearchSource> customerSearchSources(BuildContext context, WidgetRef ref) {
  final workspaceId = ref.watch(currentWorkspaceProvider.select((w) => w.value?.id));
  final features = ref.watch(enabledFeaturesSyncProvider);
  final rights = ref.watch(myPermissionsProvider);
  final pageOpens = features.contains(WorkspaceFeature.billingCustomers) && mayOpen(Routes.moneyCustomers, rights);
  final invoiced = features.contains(WorkspaceFeature.invoicing) && rights.contains(WorkspacePermission.issueInvoices);
  return [
    if (pageOpens || invoiced)
      _CustomerSource(
        ref,
        context.l10n.invoicingColCustomer,
        listOf: pageOpens ? workspaceId : null,
        invoiced: invoiced,
      ),
  ];
}

/// Customers by their name, the name of the person, their town and the names their invoices were written for.
class _CustomerSource implements SearchSource {
  const _CustomerSource(this._ref, this._what, {required this.listOf, required this.invoiced});

  final WidgetRef _ref;
  final String _what;

  /// The business whose list of customers this person may read; null when its page does not open for them.
  final String? listOf;

  /// Whether this person may open a customer beside the invoices.
  final bool invoiced;

  @override
  String get id => 'customers';

  /// One customer is one answer, whichever list names them. The search keeps the first few: an archived customer stays
  /// findable, after all the others.
  @override
  Future<List<SearchResult>> search(String query) async {
    final (listed, written) = await (_listed(), _writtenNames()).wait;
    final known = {for (final c in listed) c.subjectId};
    List<SearchResult> fromList({required bool archived}) => [
      for (final c in listed)
        if (c.archived == archived &&
            searchMatches(query, [
              c.displayName,
              c.draft.firstName,
              c.draft.lastName,
              c.draft.city,
              ...?written[c.subjectId],
            ]))
          _result(c.subjectId, c.displayName, c.draft.city, Routes.moneyCustomer(c.subjectId)),
    ];
    return [
      ...fromList(archived: false),
      for (final MapEntry(key: customer, value: names) in written.entries)
        if (!known.contains(customer) && searchMatches(query, names))
          _result(customer, names.first, '', '/invoices/customer/${Uri.encodeComponent(customer)}'),
      ...fromList(archived: true),
    ];
  }

  /// The customers of the page. A list that cannot be read leaves those known from the invoices standing.
  Future<List<BillingParty>> _listed() async => switch (listOf) {
    null => const [],
    final workspaceId => await searchReadOr(
      _ref,
      billingCustomersProvider(workspaceId).future,
      without: const <BillingParty>[],
      trace: 'the list of the customers was not read',
    ),
  };

  /// The names the invoices were written for, by customer, the latest invoice first. Invoices that cannot be read leave
  /// the customers of the page standing.
  Future<Map<String, Set<String>>> _writtenNames() async {
    final names = <String, Set<String>>{};
    if (!invoiced) return names;
    final invoices = await searchReadOr(
      _ref,
      shownInvoicesReadProvider,
      without: const <Invoice>[],
      trace: 'the invoices behind the customers were not read',
    );
    for (final i in invoices) {
      names.putIfAbsent(i.memberId, () => {}).add(i.clientName);
    }
    return names;
  }

  SearchResult _result(String customer, String name, String town, String route) => SearchResult(
    id: 'customer:$customer',
    kind: SearchKind.record,
    source: id,
    title: name,
    where: town.isEmpty ? _what : '$_what · $town',
    route: route,
  );
}
