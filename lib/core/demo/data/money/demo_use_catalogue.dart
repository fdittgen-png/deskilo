// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the Demo's catalogue, made from its own stores as the server's mirror makes it (1116): the shares its levels
// offer, priced by the band they fall in; its carnets and day packages as passes of half-days; the studio's passes and
// memberships as they are. What a person holds is their carnet half-days left and their share in force. Read from the
// stores each time, so an edit in the Demo shows here at once.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show yearMonth;
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../../../features/money/providers/use_catalogue_providers.dart';
import '../../../codes/dk_code.dart';
import '../credit_repository.dart';
import '../demo_money.dart';
import '../demo_till_parts.dart' show demoTillRefused;
import '../workspace_repository.dart';

/// A studio product as the catalogue lists it: its kind's wire name, counted in sessions, and the categories it is
/// limited to.
typedef DemoStudioProduct = ({
  String id,
  String kind,
  String name,
  int priceMinor,
  String currency,
  bool active,
  int? sessions,
  int? validityDays,
  int? quota,
  String? quotaPeriod,
  Set<String> categoryIds,
});

/// The Demo's catalogue for the open space, with [studio] the studio's products of a business.
Override demoUseCatalogueOverride(
  DemoMoney Function(Ref ref) money,
  Future<List<DemoStudioProduct>> Function(Ref ref, String workspaceId) studio,
) => useCatalogueRepositoryProvider.overrideWith(
  (ref) => money(ref).useCatalogue
    ..studio = (ws) async => [
      for (final p in await studio(ref, ws)) _studioEntry(p),
    ],
);

/// The entry of the studio's product [p].
CatalogueEntry _studioEntry(DemoStudioProduct p) => CatalogueEntry(
  id: p.id,
  kind: switch (p.kind) {
    'membership' => UseKind.membership,
    'single_session' => UseKind.singleUse,
    _ => UseKind.pass,
  },
  unit: PriceUnit.session,
  name: p.name,
  priceMinor: p.priceMinor,
  currency: p.currency,
  active: p.active,
  owner: CatalogueOwner.studio,
  uses: p.sessions,
  validity: p.validityDays == null ? Validity.none : Validity.days,
  validityDays: p.validityDays,
  quota: p.quota,
  quotaPeriod: p.quotaPeriod,
  categoryIds: p.categoryIds,
);

/// #4718 P4 -- a receipt line as the till hands it over: its id in the till's book, its item and its whole units (null:
/// not a whole number).
typedef DemoTillUnits = ({String lineId, String itemId, int? units});

class DemoUseCatalogue implements UseCatalogueRepository {
  DemoUseCatalogue(this._m);

  final DemoMoney _m;

  /// The space's carnets and its people, wired with the space; the studio's products, mapped by the sessions' Demo.
  FakeCreditRepository? credits;
  FakeWorkspaceRepository? business;
  Future<List<CatalogueEntry>> Function(String workspaceId) studio = _none;

  static Future<List<CatalogueEntry>> _none(String _) async => const [];

  String get _currency => _m.standaloneInvoiceCommands.currency;

  /// #4718 P4 -- the till item named for a pass, by entry id (none: named off): the space's carnet of 10 half-days and
  /// its 5-day pack are sold at the till.
  final _tillItems = <String, String?>{
    'demo-carnet-demo-carnet-10': demoCarnetTenItem,
    'demo-package-package-5': demoDayPackItem,
  };

  /// #4718 P4 -- the carnets a finalized sale wrote (`member_credits` naming its receipt line), one per unit sold.
  final tillCarnets = <({String memberId, String productId, int halfDays, String lineId})>[];

  /// #4718 P4 -- the months' extensions (`quota_extensions`): one per unit a finalized sale wrote, naming its receipt
  /// line, and (#4843) one per accepted request for extra half-days, naming no line.
  final extensions = <({String memberId, String period, int halfDays, String? lineId, bool paid})>[];

  /// #4843 -- the half-days granted to [memberId] for [period], as member_statement sums quota_extensions.
  int grantedHalfDays(String memberId, String period) => extensions
      .where((e) => e.memberId == memberId && e.period == period)
      .fold(0, (n, e) => n + e.halfDays);

  /// The half-days [memberId] has paid for in [period]: packages bought in the app or at the till. An extension that was
  /// only approved is not among them, and its use is charged, as member_units_charged has it.
  int paidHalfDays(String memberId, String period) => extensions
      .where((e) => e.paid && e.memberId == memberId && e.period == period)
      .fold(0, (n, e) => n + e.halfDays);

  /// The passes and packages among [lines] of a till sale to [holder], as the sale would hand them out: throws what it
  /// would refuse, and writes nothing.
  List<(String lineId, String entryId, int units)> checkAtTill(
    String workspaceId, String? holder, List<DemoTillUnits> lines) {
    if (!_on(workspaceId)) return const [];
    final known = {
      for (final c in [...?credits?.products]) 'demo-carnet-${c.id}',
      for (final p in _m.packages.where((p) => p.workspaceId == workspaceId)) 'demo-package-${p.id}',
    };
    final sold = <(String lineId, String entryId, int units)>[];
    for (final l in lines) {
      final entry = _tillItems.entries.where((t) => t.value == l.itemId).firstOrNull?.key;
      if (entry == null || !known.contains(entry)) continue;
      if (holder == null) {
        throw demoTillRefused(DkCode.dko07, 'a session product is sold to the person who will hold it',
            reason: 'holder_required');
      }
      if (business?.hasLeft(holder) ?? false) {
        throw demoTillRefused(DkCode.dko07, 'a pass is not sold to somebody who left', reason: 'holder_left');
      }
      final units = l.units;
      if (units == null || units < 1) {
        throw demoTillRefused(DkCode.dko07, 'a session product is sold whole', reason: 'whole_units');
      }
      sold.add((l.lineId, entry, units));
    }
    return sold;
  }

  /// #4718 P4 -- a finalized sale of [workspaceId] to [holder], its [lines] as the till's book names them: each line
  /// whose item is a carnet's or a day package's till item writes, per unit, a carnet or the month's extension, as
  /// session_entitlements_on_counter_sale does (1123) with the catalogue on. A pass is sold to the person who holds it,
  /// and whole ([DemoTillUnits.units] null); otherwise the sale is refused, unwritten.
  void soldAtTill(String workspaceId, String? holder, List<DemoTillUnits> lines) {
    final sold = checkAtTill(workspaceId, holder, lines);
    final carnets = {for (final c in [...?credits?.products]) 'demo-carnet-${c.id}': c};
    final packages = {
      for (final p in _m.packages.where((p) => p.workspaceId == workspaceId)) 'demo-package-${p.id}': p,
    };
    final period = _period(_m.clock());
    for (final (lineId, entry, units) in sold) {
      for (var u = 0; u < units; u++) {
        if (carnets[entry] case final c?) {
          tillCarnets.add((memberId: holder!, productId: c.id, halfDays: c.halfDays, lineId: lineId));
          credits!.balances[holder] = (credits!.balances[holder] ?? 0) + c.halfDays;
        } else if (packages[entry] case final p?) {
          extensions.add((memberId: holder!, period: period, halfDays: p.days * 2, lineId: lineId, paid: true));
        }
      }
    }
  }

  /// #4718 P4 -- a correction's [lines], each naming the sale line it credits and its whole units: as many of the carnets
  /// that line sold no longer count (what is left of them leaves the balance) and as many of the months' extensions it
  /// added are removed, as session_entitlements_on_counter_correction does (1123).
  void correctedAtTill(List<DemoTillUnits> lines) {
    for (final l in lines) {
      final units = l.units ?? 0;
      for (final c in tillCarnets.where((c) => c.lineId == l.lineId).take(units).toList()) {
        tillCarnets.remove(c);
        final left = credits?.balances[c.memberId] ?? 0;
        credits?.balances[c.memberId] = left - (c.halfDays < left ? c.halfDays : left);
      }
      for (final e in extensions.where((e) => e.lineId == l.lineId).take(units).toList()) {
        extensions.remove(e);
      }
    }
  }

  // the one catalogue switched on for the business (its raw switch, as demo_spaces reads a feature)
  bool _on(String workspaceId) =>
      business?.workspaces.where((w) => w.id == workspaceId).firstOrNull?.featureFlags['useCatalogue'] == true;

  static String _period(DateTime d) => yearMonth(d.year, d.month);

  @override
  Future<List<CatalogueEntry>> entries(String workspaceId) async => [
    for (final e in await _offered(workspaceId))
      if (_tillItems.containsKey(e.id)) e.withTillItem(_tillItems[e.id]) else e,
  ];

  @override
  Future<void> setTillItem(String workspaceId, String entryId, String? itemId) async {
    if (itemId != null && _tillItems.entries.any((t) => t.key != entryId && t.value == itemId)) {
      throw useCatalogueTillItemTaken;
    }
    _tillItems[entryId] = itemId;
  }

  Future<List<CatalogueEntry>> _offered(String workspaceId) async {
    final terms = _m.commercialTerms;
    final levels = await terms.fetchSubscriptionLevels(workspaceId);
    final bands = await terms.fetchFeeBands(workspaceId);
    final packages = await terms.fetchPackages(
      workspaceId,
      includeInactive: true,
    );
    int feeOf(int pct) =>
        bands
            .where((b) => pct > b.fromPct && pct <= b.toPct)
            .firstOrNull
            ?.feeCents ??
        0;
    return [
      for (final pct in {...levels.enabledPresets, ...levels.extraLevels})
        if (pct > 0 && pct <= 100)
          CatalogueEntry(
            id: 'demo-share-$pct',
            kind: UseKind.membership,
            unit: PriceUnit.halfDay,
            name: '$pct',
            priceMinor: feeOf(pct),
            currency: _currency,
            active: true,
            owner: CatalogueOwner.shareLevels,
            sharePct: pct,
            quotaPeriod: 'month',
            priceByBand: true,
          ),
      if (credits case final cr?)
        for (final c in cr.products)
          CatalogueEntry(
            id: 'demo-carnet-${c.id}',
            kind: UseKind.pass,
            unit: PriceUnit.halfDay,
            name: c.name,
            priceMinor: c.priceCents,
            currency: _currency,
            active: c.active,
            owner: CatalogueOwner.carnets,
            uses: c.halfDays,
            validity: c.validityMonths == null
                ? Validity.none
                : Validity.months,
            validityMonths: c.validityMonths,
          ),
      for (final p in packages)
        CatalogueEntry(
          id: 'demo-package-${p.id}',
          kind: UseKind.pass,
          unit: PriceUnit.halfDay,
          name: p.name,
          priceMinor: p.priceCents,
          currency: _currency,
          active: p.active,
          owner: CatalogueOwner.dayPackages,
          uses: p.days * 2,
          validity: Validity.calendarMonth,
        ),
      ...await studio(workspaceId),
    ];
  }

  @override
  Future<HeldUses> held(String workspaceId, String memberId) async {
    final member = [
      ...?business?.otherMembers,
      if (business case final b?) b.myMember,
    ].where((m) => m.id == memberId).firstOrNull;
    final pct = member?.subscriptionPct ?? 0;
    // #4718 P4 -- this month's extensions count as half-days held, as the mirror holds them to the month's end
    final extended = grantedHalfDays(memberId, _period(_m.clock()));
    return HeldUses(
      left: {PriceUnit.halfDay: (credits?.balances[memberId] ?? 0) + extended},
      memberships: [if (pct > 0) (name: '$pct', sharePct: pct)],
    );
  }
}
