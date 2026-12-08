// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the Demo's catalogue, made from its own stores as the server's mirror makes it (1116): the shares its levels
// offer, priced by the band they fall in; its carnets and day packages as passes of half-days; the studio's passes and
// memberships as they are. What a person holds is their carnet half-days left and their share in force. Read from the
// stores each time, so an edit in the Demo shows here at once.
import '../../../../features/money/providers/use_catalogue_providers.dart';
import '../credit_repository.dart';
import '../demo_money.dart';
import '../workspace_repository.dart';

class DemoUseCatalogue implements UseCatalogueRepository {
  DemoUseCatalogue(this._m);

  final DemoMoney _m;

  /// The space's carnets and its people, wired with the space; the studio's products, mapped by the sessions' Demo.
  FakeCreditRepository? credits;
  FakeWorkspaceRepository? business;
  Future<List<CatalogueEntry>> Function(String workspaceId) studio = _none;

  static Future<List<CatalogueEntry>> _none(String _) async => const [];

  String get _currency => _m.standaloneInvoiceCommands.currency;

  @override
  Future<List<CatalogueEntry>> entries(String workspaceId) async {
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
            name: '$pct %',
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
    return HeldUses(
      left: {PriceUnit.halfDay: credits?.balances[memberId] ?? 0},
      memberships: [if (pct > 0) (name: '$pct %', sharePct: pct)],
    );
  }
}
