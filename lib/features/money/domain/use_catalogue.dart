// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- one catalogue of what a customer buys to use the business (1116): every membership, pass and single use of
// the coworking and the studio, each with what one use is, how many uses it holds, how long they stay valid and how it
// is priced. The coworking's entries mirror the rows that still own them (the levels and their bands, the carnets, the
// day packages, the guest passes); [CatalogueEntry.owner] says which, so the page opens the editor that changes them.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/use_terms/use_validity.dart';
import 'price_units.dart';

// #4799 -- the validity of a pass is one definition, shared with the studio's products
export '../../../core/use_terms/use_validity.dart' show Validity;
// #4718, #4720 -- one price unit for the whole app: the catalogue counts its uses in the units the prices use.
export 'price_units.dart' show PriceUnit;

/// What a customer buys: a membership (recurring, with a period and an allowance), a pass of a number of uses, or one use.
enum UseKind { membership, pass, singleUse }


/// Which editor owns an entry: the coworking's rows it mirrors, or the studio's own products.
enum CatalogueOwner { shareLevels, carnets, dayPackages, monthExtensions, guestPasses, studio }

/// One entry of the catalogue.
class CatalogueEntry {
  const CatalogueEntry({
    required this.id,
    required this.kind,
    required this.unit,
    required this.name,
    required this.priceMinor,
    required this.currency,
    required this.active,
    required this.owner,
    this.uses,
    this.validity = Validity.none,
    this.validityDays,
    this.validityMonths,
    this.sharePct,
    this.quota,
    this.quotaPeriod,
    this.priceByBand = false,
    this.catalogueItemId,
    this.categoryIds,
  });

  /// A row of `session_entitlement_products`; null for a kind or unit this app does not know.
  static CatalogueEntry? fromRow(Object? row) {
    final r = JsonReader.of(row, context: 'session_entitlement_products');
    final unit = PriceUnit.of(r.stringOr('unit', 'session'));
    final kind = switch (r.string('kind')) {
      'membership' => UseKind.membership,
      'session_pass' || 'trial' => UseKind.pass,
      'single_session' => UseKind.singleUse,
      _ => null,
    };
    if (unit == null || kind == null) return null;
    return CatalogueEntry(
      id: r.string('id'),
      kind: kind,
      unit: unit,
      name: r.string('name'),
      priceMinor: r.integer('price_minor'),
      currency: r.string('currency'),
      active: r.isTrue('active'),
      owner: _ownerOf(r.objectOrNull('legacy')?.stringOrNull('table')),
      uses: r.intOrNull('sessions'),
      validity: Validity.of(r.stringOrNull('validity_rule')),
      validityDays: r.intOrNull('validity_days'),
      validityMonths: r.intOrNull('validity_months'),
      sharePct: r.intOrNull('share_pct'),
      quota: r.intOrNull('quota'),
      quotaPeriod: r.stringOrNull('quota_period'),
      priceByBand: r.stringOr('fee_rule', 'price') == 'share_band',
      catalogueItemId: r.stringOrNull('catalogue_item_id'),
      categoryIds: r.raw('category_ids') == null ? null : r.strings('category_ids').toSet(),
    );
  }

  static CatalogueOwner _ownerOf(String? table) => switch (table) {
    'subscription_levels' => CatalogueOwner.shareLevels,
    'credit_products' => CatalogueOwner.carnets,
    'packages' => CatalogueOwner.dayPackages,
    'quota_extensions' => CatalogueOwner.monthExtensions,
    'guest_pass_offers' => CatalogueOwner.guestPasses,
    _ => CatalogueOwner.studio,
  };

  /// #4718 P4 -- the till item that sells it, when one does.
  final String? catalogueItemId;

  /// Whether it is named a till key on the catalogue page: a carnet or a day package (a studio product is named on its
  /// own sheet; a guest pass books a place at the sale and a share is a subscription), as use_catalogue_set_till_item_v1.
  bool get takesTillKey => owner == CatalogueOwner.carnets || owner == CatalogueOwner.dayPackages;

  /// This entry sold by the till item [itemId], or by none.
  CatalogueEntry withTillItem(String? itemId) => CatalogueEntry(
    id: id,
    kind: kind,
    unit: unit,
    name: name,
    priceMinor: priceMinor,
    currency: currency,
    active: active,
    owner: owner,
    uses: uses,
    validity: validity,
    validityDays: validityDays,
    validityMonths: validityMonths,
    sharePct: sharePct,
    quota: quota,
    quotaPeriod: quotaPeriod,
    priceByBand: priceByBand,
    catalogueItemId: itemId,
    categoryIds: categoryIds,
  );

  /// The service categories its uses are limited to, by id: empty for everything, null when it is not known.
  final Set<String>? categoryIds;

  final String id;
  final UseKind kind;
  final PriceUnit unit;
  final String name;
  final int priceMinor;
  final String currency;
  final bool active;
  final CatalogueOwner owner;

  /// The uses a pass holds; null for a membership.
  final int? uses;
  final Validity validity;
  final int? validityDays;
  final int? validityMonths;

  /// A coworking membership: the share of the month's open half-days it allows.
  final int? sharePct;

  /// A studio membership's allowance per [quotaPeriod] (week or month); null: unlimited.
  final int? quota;
  final String? quotaPeriod;

  /// Priced by the fee band its share falls in, not by [priceMinor] alone.
  final bool priceByBand;
}

/// The entries the page shows: those offered first by kind, then those no longer offered; the month's extensions are
/// holdings only (a day package bought, half-days granted), never sold, so they are not entries of the page.
({Map<UseKind, List<CatalogueEntry>> offered, List<CatalogueEntry> retired}) catalogueSections(List<CatalogueEntry> all) {
  final shown = [for (final e in all) if (e.owner != CatalogueOwner.monthExtensions) e];
  return (
    offered: {
      for (final kind in UseKind.values)
        kind: [for (final e in shown) if (e.active && e.kind == kind) e],
    },
    retired: [for (final e in shown) if (!e.active) e],
  );
}

/// What a person holds (`use_catalogue_balance_v1`): the uses left per unit and the memberships in force.
class HeldUses {
  const HeldUses({required this.left, required this.memberships});

  factory HeldUses.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'use_catalogue_balance_v1');
    final left = <PriceUnit, int>{};
    final byUnit = r.objectOrNull('left');
    for (final key in byUnit?.json.keys ?? const <String>[]) {
      final unit = PriceUnit.of(key);
      final n = byUnit?.intOrNull(key);
      if (unit != null && n != null) left[unit] = n;
    }
    return HeldUses(
      left: left,
      memberships: r.objects('memberships', (m) => (name: m.string('name'), sharePct: m.intOrNull('share_pct'))),
    );
  }

  final Map<PriceUnit, int> left;
  final List<({String name, int? sharePct})> memberships;

  bool get isEmpty => memberships.isEmpty && left.values.every((n) => n == 0);
}

/// The catalogue's reads.
/// Why a till key was not named.
enum TillKeyRefusal { itemTaken, notAllowed, failed }

abstract interface class UseCatalogueRepository {
  Future<List<CatalogueEntry>> entries(String workspaceId);

  Future<HeldUses> held(String workspaceId, String memberId);

  /// #4718 P4 -- names [itemId] the till item that sells the pass [entryId] of [workspaceId], or none when null. A refusal
  /// is thrown as the server's (DKO16, its reason in the detail).
  Future<void> setTillItem(String workspaceId, String entryId, String? itemId);
}
