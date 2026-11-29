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
  service('service');

  const KnownBusinessKind(this.code);

  /// The kind's code, as public.business_kinds keeps it.
  final String code;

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
