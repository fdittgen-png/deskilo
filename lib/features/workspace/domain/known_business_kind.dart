// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4407 -- the kinds of business this app knows, by their code in public.business_kinds. A screen asks the enum
// (`KnownBusinessKind.fromCode`) and never compares a kind's code by hand (`business_kind_literals_test`); a code this
// app does not know yet reads as null, never as a default. Their names and descriptions are the app's words
// (presentation/business_kind_names.dart); this file is pure.

/// A kind of business this app knows, in the order Discover offers them.
enum KnownBusinessKind {
  coworking('coworking'),
  studio('studio'),
  practice('practice'),
  salon('salon'),
  freelancer('freelancer'),
  shop('shop'),
  service('service'),
  association('association');

  const KnownBusinessKind(this.code);

  /// The kind's code, as public.business_kinds keeps it.
  final String code;

  /// #3641 -- the way of offering a session this kind proposes first, as `services.offered_as` names it: a studio gives
  /// classes, a practice and a salon appointments; null for a kind that proposes none.
  String? get firstSessionOffer => switch (this) {
    studio => 'class',
    practice || salon => 'appointment',
    coworking || freelancer || shop || service || association => null,
  };

  /// Whether the setup asks which type of shop (#4365).
  bool get asksShopType => this == KnownBusinessKind.shop;

  /// The kind [code] names; null for a kind this app does not know yet.
  static KnownBusinessKind? fromCode(String? code) {
    for (final k in values) {
      if (k.code == code) return k;
    }
    return null;
  }
}
