// SPDX-License-Identifier: AGPL-3.0-or-later
// #4407 — the kinds of business the app knows: each code reads back as its kind, an unknown code as none (never a
// default), only a shop asks its type, and Discover offers every kind in the enum's order.
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/presentation/business_kind_names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('each code reads back as its kind; an unknown code is none', () {
    for (final k in KnownBusinessKind.values) {
      expect(KnownBusinessKind.fromCode(k.code), k);
    }
    expect(KnownBusinessKind.fromCode('bakery_chain'), isNull);
    expect(KnownBusinessKind.fromCode(null), isNull);
  });

  // #3641
  test('a studio proposes classes first, a practice and a salon appointments, another kind none', () {
    expect({for (final k in KnownBusinessKind.values) k: k.firstSessionOffer}, {
      KnownBusinessKind.coworking: null,
      KnownBusinessKind.studio: 'class',
      KnownBusinessKind.practice: 'appointment',
      KnownBusinessKind.salon: 'appointment',
      KnownBusinessKind.freelancer: null,
      KnownBusinessKind.shop: null,
      KnownBusinessKind.service: null,
      KnownBusinessKind.association: null,
    });
  });

  test('only a shop asks its type', () {
    expect(
      [
        for (final k in KnownBusinessKind.values)
          if (k.asksShopType) k,
      ],
      [KnownBusinessKind.shop],
    );
  });

  test('Discover offers every known kind, in the enum order', () {
    expect(discoverableBusinessKinds, [
      for (final k in KnownBusinessKind.values) k.code,
    ]);
  });
}
