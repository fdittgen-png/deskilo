// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3553 — the name of a business kind, wherever the app shows one: the
// settings sheet, the public page's preview, Discover. A kind this app does
// not know yet has no name here: a card shows nothing rather than a code.
import '../../../l10n/app_localizations.dart';
import '../domain/business_profile.dart';
import '../domain/known_business_kind.dart';

/// The name of the kind [code], or null for a kind this app does not know.
String? businessKindLabel(AppLocalizations l10n, String code) => switch (KnownBusinessKind.fromCode(code)) {
  KnownBusinessKind.coworking => l10n.businessKindNameCoworking,
  KnownBusinessKind.studio => l10n.businessKindNameStudio,
  KnownBusinessKind.practice => l10n.businessKindNamePractice,
  KnownBusinessKind.salon => l10n.businessKindNameSalon,
  KnownBusinessKind.freelancer => l10n.businessKindNameFreelancer,
  KnownBusinessKind.shop => l10n.businessKindNameShop,
  KnownBusinessKind.service => l10n.businessKindNameService,
  KnownBusinessKind.association => l10n.businessKindNameAssociation,
  null => null,
};

/// #3554 — the kinds Discover offers to narrow by, in its order: the app's
/// own catalogue, never the kinds the loaded results happen to contain (a
/// kind beyond the first page must still be choosable).
final List<String> discoverableBusinessKinds = [for (final k in KnownBusinessKind.values) k.code];

/// The label of Discover's chip for the kind [code] (a plural), or null for
/// a kind this app does not know.
String? businessKindChipLabel(AppLocalizations l10n, String code) =>
    switch (KnownBusinessKind.fromCode(code)) {
      KnownBusinessKind.coworking => l10n.discoveryKindCoworking,
      KnownBusinessKind.studio => l10n.discoveryKindStudios,
      KnownBusinessKind.practice => l10n.discoveryKindPractices,
      KnownBusinessKind.salon => l10n.discoveryKindSalons,
      KnownBusinessKind.freelancer => l10n.discoveryKindFreelancers,
      KnownBusinessKind.shop => l10n.discoveryKindShops,
      KnownBusinessKind.service => l10n.discoveryKindServices,
      KnownBusinessKind.association => l10n.discoveryKindAssociations,
      null => null,
    };

/// #4365 -- the name of a type of shop (`grocery`, `bakery`, `butcher`, `florist`, `corner_shop`, `wholesale`, `other`).
String shopTypeLabel(AppLocalizations l10n, String type) =>
    switch (ShopType.fromWire(type)) {
      ShopType.bakery => l10n.shopTypeBakery,
      ShopType.butcher => l10n.shopTypeButcher,
      ShopType.florist => l10n.shopTypeFlorist,
      ShopType.cornerShop => l10n.shopTypeCornerShop,
      ShopType.grocery => l10n.shopTypeGrocery,
      ShopType.wholesale => l10n.shopTypeWholesale,
      ShopType.other => l10n.shopTypeOther,
    };
