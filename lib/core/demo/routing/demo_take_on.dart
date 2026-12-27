// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The files of a Demo session and the stores behind them. They belong to the session's fixture, as the goods do: what a
// visitor brought stands whoever they look as.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../people/same_person.dart';
import '../../people/same_person_port_provider.dart';
import '../../time/clock.dart';
import '../data/demo_same_person.dart';
import '../data/demo_take_on_domain.dart';
import '../data/demo_take_on_records.dart';
import '../demo_fixture.dart';
import '../demo_space_orders.dart';
import '../demo_space_pick.dart';
import '../seed/demo_take_on_seed.dart';
import 'demo_space_stock_kit.dart';

/// The files one Demo session brought, and the examples it offers.
class DemoTakeOns {
  DemoTakeOns._(this._fixture, DateTime Function() now) {
    files = InMemoryTakeOnRepository(records: _records, now: now);
    standDemoPracticeFile(files, DemoSpaceKey.practice.id, _fixture.seededAt);
  }

  /// The files of [fixture] as [ref]'s container looks at them.
  factory DemoTakeOns.of(Ref ref, DemoFixture fixture) {
    final session = _byFixture[fixture] ??= DemoTakeOns._(fixture, ref.read(clockProvider).now);
    final key = demoOpenSpace(ref);
    // only these two keep stock; asked for another business the kits answer with the first one's
    if (key == DemoSpaceKey.home || key == DemoSpaceKey.shop) session._goods[key.id] = DemoStocks.on(fixture).of(ref);
    return session
      .._members = ((workspaceId) => demoMembersToCompare(ref, workspaceId))
      .._alike = (workspaceId, facts) async =>
          (await ref.read(samePersonPortProvider)?.ask(workspaceId, facts))?.hits ?? const [];
  }

  /// Kept beside the fixture and not in it: the fixture knows no routing.
  static final _byFixture = Expando<DemoTakeOns>('demo files');

  final DemoFixture _fixture;
  final Map<String, DemoStock> _goods = {};
  late final _records = DemoTakeOnRecords(_storesOf, alike: (workspaceId, facts) => _alike(workspaceId, facts));

  /// The members of a business, from the same container.
  Future<List<({String id, PersonFacts facts, bool left})>> Function(String workspaceId) _members =
      (_) async => const [];

  /// Who is here already, as the container that looks at the files answers its forms.
  DemoPeopleAlike _alike = (_, _) async => const [];

  /// The files of every business of the session.
  late final InMemoryTakeOnRepository files;

  /// The lines of the example of [kind] for [workspaceId] in [language].
  Future<List<Map<String, String>>> example(String workspaceId, TakeOnKind kind, String language) async =>
      [
        ...demoTakeOnExample(kind, language, items: _records.broughtItems(workspaceId)),
        if (kind == TakeOnKind.customers) ...await _hereAlready(workspaceId),
      ];

  /// A line for a customer and one for a member of the business, so that a visitor sees them marked.
  Future<List<Map<String, String>>> _hereAlready(String workspaceId) async {
    final parties = _storesOf(workspaceId).customers.of(workspaceId).where((p) => !p.archived);
    final customers = parties.where((p) => p.isCustomer);
    // the address decides alone; where none is kept, the name does with the postal code
    final customer = customers.where((p) => p.draft.email.isNotEmpty).firstOrNull ?? customers.firstOrNull;
    final known = {for (final p in parties) p.subjectId};
    final member = (await _members(workspaceId)).where((m) => !m.left && !known.contains(m.id)).firstOrNull;
    return [
      if (customer case final party?)
        {
          'key': '1008',
          'company': party.draft.company,
          'first_name': party.draft.firstName,
          'last_name': party.draft.lastName,
          'postal_code': party.draft.postalCode,
          'email': party.draft.email,
        },
      if (member != null) {'key': '1009', 'last_name': member.facts.name},
    ];
  }

  /// The records of [kind] the documents of the business [key] name.
  DemoTakeOnDocuments _documents(DemoSpaceKey key, TakeOnKind kind) {
    final stores = _fixture.stores.at(key);
    final space = _fixture.space(key);
    return switch (kind) {
      TakeOnKind.customers => {
        TakeOnUse.invoice: space.money.invoices.map((invoice) => invoice.memberId),
        TakeOnUse.quote: stores.customerQuotes.of(key.id).map((quote) => quote.subjectId),
        TakeOnUse.order: demoCustomerOrders(_fixture, key).customersOf(key.id),
        TakeOnUse.booking: space.reservations.reservations.map((booking) => booking.memberId),
      },
      TakeOnKind.suppliers => {
        TakeOnUse.purchase: [
          for (final bill in stores.buying.purchases.held) bill.summary.supplierId,
          for (final order in stores.orders.orders) order.supplierId,
        ],
      },
      // what moved is in the ledger, which the records read themselves
      TakeOnKind.items || TakeOnKind.stock => const {},
    };
  }

  DemoTakeOnStores _storesOf(String workspaceId) {
    final key = DemoSpaceKey.of(workspaceId);
    final stores = _fixture.stores.at(key);
    final goods = _goods[workspaceId];
    return (
      customers: stores.billingCustomers,
      suppliers: stores.buying.suppliers,
      services: _fixture.space(key).money.commercialTerms,
      vatRates: _fixture.space(key).money.vatRates,
      documents: (kind) => _documents(key, kind),
      goods: goods == null
          ? null
          : (config: goods.config, ledger: goods.ledger, operations: goods.operations, seeded: goods.seeded),
    );
  }
}
