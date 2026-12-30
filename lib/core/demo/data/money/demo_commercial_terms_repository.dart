// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/money/domain/commercial_terms_repository.dart';
import 'package:deskilo/features/money/domain/fee_band.dart';
import 'package:deskilo/features/money/domain/package.dart';
import 'package:deskilo/features/money/domain/price_negotiation.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/subscription_levels.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../failure/item_column.dart';
import '../../../failure/moved_value.dart';
import '../../../text/collation.dart';
import '../../dataset/demo_dataset_domain.dart' show EventAction, EventStatus, EventType, WorkspaceEvent;
import '../demo_money.dart';
import '../demo_stock_ledger.dart';
import '../demo_stock_registry.dart';
import '../demo_workspace_domain.dart';
import '../till/demo_till_rules.dart' show demoTillUnstocked;
import 'demo_issuing.dart' show demoActorOf;

/// #2591 — the demo's fee bands, levels, services, packages and negotiations,
/// answered from one space's in-memory money store ([DemoMoney]);
/// every other port of that space reads and writes the same store.
class DemoCommercialTerms implements CommercialTermsRepository {
  DemoCommercialTerms(this._m);

  final DemoMoney _m;

  /// When each value of an item was changed last and by whom, by item and column.
  final Map<String, Map<String, ({DateTime at, String? by})>> _changes = {};

  @override
  Future<List<FeeBand>> fetchFeeBands(String workspaceId) async =>
      List.of(_m.feeBands)..sort((a, b) => a.fromPct.compareTo(b.fromPct));

  @override
  Future<void> replaceFeeBands(String workspaceId, List<FeeBand> bands) async {
    // Same contiguity contract as the replace_fee_bands RPC.
    var expected = 0;
    for (final band
        in bands.toList()..sort((a, b) => a.fromPct.compareTo(b.fromPct))) {
      if (band.fromPct != expected) throw StateError('bands not contiguous');
      expected = band.toPct;
    }
    if (expected != 100) throw StateError('bands must cover up to 100');
    _m.feeBands
      ..clear()
      ..addAll([
        for (final (i, band) in bands.indexed)
          band.copyWith(id: 'band-${i + 1}', workspaceId: workspaceId),
      ]);
  }

  @override
  Future<SubscriptionLevels> fetchSubscriptionLevels(
    String workspaceId,
  ) async => _m.subscriptionLevels;

  @override
  Future<void> setSubscriptionLevels(
    String workspaceId,
    SubscriptionLevels levels,
  ) async {
    _m.subscriptionLevels = levels;
  }

  @override
  Future<List<ServiceItem>> fetchServices(
    String workspaceId, {
    bool includeInactive = false,
  }) async =>
      _m.services.where((s) => includeInactive || s.active).toList()
        ..sort((a, b) => compareNames(a.name, b.name));

  @override
  Future<ServiceItem> createService(
    String workspaceId, {
    required String name,
    required int priceCents,
    String? vatRateId,
    SupplyClass supplyClass = SupplyClass.property,
    ServiceDetails details = const ServiceDetails(),
    String? requestId,
  }) async {
    // an order to a supplier makes its items where it is written, and does not rest on the services
    if (_m.functions case final functions? when !functions.isOn(WorkspaceFeature.purchaseOrders, workspaceId)) {
      functions.require(WorkspaceFeature.services, workspaceId, oneOf: const [WorkspacePermission.manageServices]);
    }
    return _made(
      workspaceId,
      name: name,
      priceCents: priceCents,
      vatRateId: vatRateId,
      supplyClass: supplyClass,
      details: details,
    );
  }

  /// Gives a new house the service [name] of its head, switched off and without a price; the server writes these itself,
  /// whether the house uses services or not.
  void takeFromHead(String workspaceId, String name) {
    final taken = _made(workspaceId, name: name, priceCents: 0);
    _m.services.last = taken.copyWith(active: false);
  }

  /// Adds a service to the store and answers it.
  ServiceItem _made(
    String workspaceId, {
    required String name,
    required int priceCents,
    String? vatRateId,
    SupplyClass supplyClass = SupplyClass.property,
    ServiceDetails details = const ServiceDetails(),
  }) {
    final service = ServiceItem(
      description: details.description,
      durationMinutes: details.durationMinutes,
      category: details.category,
      categoryId: details.categoryId,
      isPublic: details.isPublic,
      offerTerms: details.offerTerms, // #2833
      supplyClass: supplyClass,
      id: 'service-${_m.services.length + 1}',
      workspaceId: workspaceId,
      name: name,
      priceCents: priceCents,
      active: true,
      vatRateId: vatRateId ?? '',
    );
    _m.services.add(service);
    return service;
  }

  /// Switches a service off, or on again with the [name], the price and the VAT rate a file gives it now.
  Future<void> switchService(
    String serviceId, {
    required bool on,
    String? name,
    int? priceCents,
    String? vatRateId,
  }) => updateService(
    _m.services[_at(serviceId)],
    ServiceChange(name: name, priceCents: priceCents, vatRateId: vatRateId, active: on),
  );

  /// Where the service [serviceId] stands in the store.
  int _at(String serviceId) {
    final i = _m.services.indexWhere((s) => s.id == serviceId);
    return i < 0 ? throw StateError('unknown service') : i;
  }

  @override
  Future<ServiceItem> updateService(ServiceItem seen, ServiceChange change) async {
    final i = _at(seen.id);
    final values = changedServiceValues(seen, change);
    final moved = movedServiceValues(_m.services[i], values);
    if (moved.isNotEmpty) {
      throw ServiceChangedMeanwhile([for (final column in moved) _moved(_m.services[i], column, values)]);
    }
    final label = change.details?.category;
    // the label is the category's own on the server; this store keeps it beside the id
    final stored = label == null || label == seen.category ? _m.services[i] : _m.services[i].copyWith(category: label);
    if (values.changed.isEmpty) return _m.services[i] = stored;
    final by = demoActorOf(_m);
    final now = serviceSavedValues(stored);
    (_changes[seen.id] ??= {}).addAll({
      for (final MapEntry(:key, :value) in values.changed.entries)
        if (now[key] != value) key: (at: _m.clock(), by: by),
    });
    return _m.services[i] = serviceWithValues(stored, values.changed);
  }

  /// What the refusal says of the [column] of [stored] that is not what [values] was seen with.
  MovedValue _moved(ServiceItem stored, String column, ServiceValues values) {
    final last = _changes[stored.id]?[column];
    return MovedValue(
      column: column,
      seen: values.seen[column],
      now: serviceSavedValues(stored)[column],
      label: switch (column) {
        ItemColumn.vatRate => _m.vatRates.where((r) => r.id == stored.vatRateId).firstOrNull?.label,
        ItemColumn.category when stored.category.isNotEmpty => stored.category,
        _ => null,
      },
      changedAt: last?.at,
      changedBy: last?.by,
    );
  }

  @override
  Future<List<Package>> fetchPackages(
    String workspaceId, {
    bool includeInactive = false,
  }) async =>
      _m.packages.where((p) => includeInactive || p.active).toList()
        ..sort((a, b) => a.days.compareTo(b.days));

  @override
  Future<Package> createPackage(
    String workspaceId, {
    required String name,
    required int days,
    required int priceCents,
    String? vatRateId,
  }) async {
    final package = Package(
      id: 'package-${_m.packages.length + 1}',
      workspaceId: workspaceId,
      name: name,
      days: days,
      priceCents: priceCents,
      vatRateId: vatRateId ?? '',
    );
    _m.packages.add(package);
    return package;
  }

  @override
  Future<Package> updatePackage(
    String packageId, {
    String? name,
    int? days,
    int? priceCents,
    bool? active,
    String? vatRateId,
  }) async {
    final i = _m.packages.indexWhere((p) => p.id == packageId);
    if (i < 0) throw StateError('unknown package');
    final updated = _m.packages[i].copyWith(
      name: name ?? _m.packages[i].name,
      days: days ?? _m.packages[i].days,
      priceCents: priceCents ?? _m.packages[i].priceCents,
      active: active ?? _m.packages[i].active,
      vatRateId: vatRateId ?? _m.packages[i].vatRateId,
    );
    _m.packages[i] = updated;
    return updated;
  }

  /// The prices of a member without a deal of their own.
  static const _tariff = PriceNegotiation(defaultFeeCents: 25000, defaultOverageFeeCents: 1200);

  @override
  Future<PriceNegotiation> fetchPriceNegotiation(String memberId) async {
    _m.negotiationReads++;
    final stored = _m.negotiations[memberId] ?? _tariff;
    final today = _m.clock();
    // As member_price_negotiation: the deal of this month, and the one that begins after it.
    final now = demoDealIn(_m, memberId, today);
    final next = _nextDeal(_m, memberId, today);
    return PriceNegotiation(
      defaultFeeCents: stored.defaultFeeCents,
      defaultOverageFeeCents: stored.defaultOverageFeeCents,
      active: now ?? next,
      next: now == null ? null : next,
      pending: stored.pending,
    );
  }

  @override
  Future<void> proposePriceNegotiation({
    required String memberId,
    int? feeCents,
    int? overageFeeCents,
    double? discountPercent,
    String note = '',
    DateTime? validFrom,
    int? subscriptionPct,
    Map<String, Map<String, int>> items = const {},
  }) async {
    _m.proposedNegotiations.add((
      memberId: memberId,
      feeCents: feeCents,
      overageFeeCents: overageFeeCents,
      discountPercent: discountPercent,
      note: note,
      subscriptionPct: subscriptionPct,
      items: items,
    ));
    _m.negotiations[memberId] =
        (_m.negotiations[memberId] ?? _tariff)
            .copyWith(
              pending: NegotiationDeal(
                feeCents: feeCents,
                overageFeeCents: overageFeeCents,
                discountPercent: discountPercent,
                note: note,
                validFrom: validFrom ?? DateTime(_m.clock().year, _m.clock().month),
                status: 'pending',
                subscriptionPct: subscriptionPct,
                items: items,
              ),
            );
    _fileProposal(memberId, _m.negotiations[memberId]!);
  }

  /// Files the request that decides the deal proposed for [memberId], as
  /// propose_price_negotiation does; nothing where no events are kept.
  void _fileProposal(String memberId, PriceNegotiation proposed) {
    final events = _m.eventRepository;
    final deal = proposed.pending;
    if (events == null || deal == null) return;
    events.events.add(
      WorkspaceEvent(
        id: 'negotiation-${events.events.length + 1}',
        workspaceId: events.workspaceId,
        type: EventType.priceNegotiation,
        action: EventAction.submitted,
        actorMemberId: events.respondingMemberId,
        subjectMemberId: memberId,
        payload: {
          'fee_cents': deal.feeCents,
          'overage_fee_cents': deal.overageFeeCents,
          'discount_percent': deal.discountPercent,
          'subscription_pct': deal.subscriptionPct,
          'items': deal.items,
          'item_count': deal.items.values.fold<int>(0, (n, prices) => n + prices.length),
          'note': deal.note,
          'valid_from': deal.validFrom.toIso8601String().substring(0, 10),
          'default': {
            'fee_cents': proposed.defaultFeeCents,
            'overage_fee_cents': proposed.defaultOverageFeeCents,
          },
        },
        status: EventStatus.pending,
        createdAt: events.now(),
      ),
    );
  }
}

/// #4874 -- the shop's goods as rows of the business's catalogue, at the prices this registry keeps: one services table,
/// as on the server, so the till prices its keys from it and a weighed item may be sold by the amount asked.
List<ServiceItem> demoShopServices(String workspaceId) => [
  for (final i in DemoStockLedger.items)
    // what has no barcode there, as the T-shirt with its sizes, has its price with the till's
    if (DemoStockRegistry.catalogue[i.id]?.$2 ?? demoTillUnstocked[i.id] case final cents?)
      // stock managed: products (#4547), priced in the catalogue the till reads, listed under Stock, not among the services
      ServiceItem(
        id: i.id, workspaceId: workspaceId, name: i.name, priceCents: cents, active: true, stockable: true,
        // one table of services on the server: the switch the item starts with stands here too
        sellable: i.id != 'demo-item-cloths',
      ),
];

/// What waits of a price deal ends with its request [e]: it applies when
/// [accepted], and is dropped otherwise.
void endDemoDeal(WorkspaceEvent e, DemoMoney money, {required bool accepted}) {
  final held = e.type == EventType.priceNegotiation ? money.negotiations[e.subjectMemberId] : null;
  final deal = held?.pending;
  if (held == null || deal == null) return;
  final before = _decidedDeals(money, e.subjectMemberId);
  money.negotiations[e.subjectMemberId] = PriceNegotiation(
    defaultFeeCents: held.defaultFeeCents,
    defaultOverageFeeCents: held.defaultOverageFeeCents,
    active: !accepted
        ? held.active
        : NegotiationDeal(
            feeCents: deal.feeCents,
            overageFeeCents: deal.overageFeeCents,
            discountPercent: deal.discountPercent,
            note: deal.note,
            validFrom: deal.validFrom,
            status: 'active',
            subscriptionPct: deal.subscriptionPct,
            previousSubscriptionPct: deal.previousSubscriptionPct,
            items: deal.items,
          ),
  );
  if (accepted) {
    money.decidedDeals[e.subjectMemberId] = [...before, ?money.negotiations[e.subjectMemberId]?.active];
  }
}

// Which deal holds for a month, as the server's member_deal_in answers it. Every reader of a deal in the Demo asks here.

/// The first day of the month of [day].
DateTime _monthOf(DateTime day) => DateTime(day.year, day.month);

/// The confirmed deals of [memberId] in [m], in the order they were decided.
List<NegotiationDeal> _decidedDeals(DemoMoney m, String memberId) =>
    m.decidedDeals[memberId] ?? [?m.negotiations[memberId]?.active];

/// The deal of [memberId] that holds for the month of [day]: the one decided last among those that had begun by the first
/// day of that month; null when none had.
NegotiationDeal? demoDealIn(DemoMoney m, String memberId, DateTime day) => _decidedDeals(m, memberId)
    .where((d) => !DateTime(d.validFrom.year, d.validFrom.month, d.validFrom.day).isAfter(_monthOf(day)))
    .lastOrNull;

/// A day of the first month [deal] can hold for: its own month when it begins on the first, else the month after.
DateTime _firstMonth(NegotiationDeal deal) =>
    DateTime(deal.validFrom.year, deal.validFrom.month + (deal.validFrom.day == 1 ? 0 : 1));

/// The next deal of [memberId] to begin after the month of [day]; one that a later decision replaced never begins.
NegotiationDeal? _nextDeal(DemoMoney m, String memberId, DateTime day) {
  final later = [
    for (final d in _decidedDeals(m, memberId))
      if (DateTime(d.validFrom.year, d.validFrom.month, d.validFrom.day).isAfter(_monthOf(day)) &&
          identical(demoDealIn(m, memberId, _firstMonth(d)), d))
        d,
  ]..sort((a, b) => a.validFrom.compareTo(b.validFrom));
  return later.firstOrNull;
}
