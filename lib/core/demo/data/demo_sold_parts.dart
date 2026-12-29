// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a sale of the Demo takes out of stock and what a return brings back: the goods an item is made of on the day of
// the sale, and the book of what each sold line really took. A return reads that book, never the composition of today.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';

/// One of the goods a sold quantity takes, in the unit it is kept in. [revision] is the composition it comes from; null
/// for an item that is sold as itself.
typedef DemoPart = ({String itemId, String? variantId, ExactQuantity quantity, int? revision});

/// Says what the items of a business are made of.
abstract interface class DemoMadeOf {
  /// Whether [itemId] is made of others on [day], or today.
  bool composed(String itemId, {DateTime? day});

  /// What [quantity] of [itemId] takes on [day]: the item itself for a plain one, else its components over all levels,
  /// rounded to six decimals, without those that come to nothing. With a component whose unit has no conversion any more
  /// it has no parts and names that component as `unread`.
  ({List<DemoPart> parts, String? unread}) partsOf(String itemId, ExactQuantity quantity, DateTime day);
}

/// A sold line the stock cannot serve: its index, and the refusal that names the component when one is short.
typedef DemoShortLine = ({int line, PostgrestException? component});

/// The refusal of a sale for the component [name] of which [held] is there and [asked] is needed. [place] is said away
/// from the till; at the till a followed component says instead how much of it is [expired].
PostgrestException demoComponentShort({
  required String itemId,
  required String name,
  required ExactQuantity held,
  required ExactQuantity asked,
  ({String id, String name})? place,
  ExactQuantity? expired,
}) => PostgrestException(
  message: 'not that much on hand at this place',
  code: DkCode.dkg03,
  details: jsonEncode(
    place != null
        ? {
            'item_id': itemId,
            'item': name,
            'location_id': place.id,
            'place': place.name,
            'have': held.isNegative ? '0' : held.text,
            'asked': asked.text,
          }
        : {
            'scope': 'lots',
            'reason': (expired ?? ExactQuantity.zero) > ExactQuantity.zero ? 'expired' : 'not_enough',
            'item_id': itemId,
            'asked': asked.text,
            'held': held.text,
            'expired': (expired ?? ExactQuantity.zero).text,
          },
  ),
  hint: name,
);

/// A movement that brought goods to a customer: the place they left, when, and what of it is still there.
typedef DemoGoodsOut = ({String movementId, String from, DateTime at, ExactQuantity left});

/// One movement a sold line caused, and how much of it is back beside the book of returns.
class DemoSoldMovement {
  DemoSoldMovement({
    required this.movementId,
    required this.itemId,
    required this.quantity,
    required this.from,
    this.variantId,
    this.lotId,
    this.lotCode,
    this.revision,
  });

  final String movementId;
  final String itemId;
  final String? variantId;
  final ExactQuantity quantity;

  /// The place the goods left.
  final String from;
  final String? lotId;
  final String? lotCode;

  /// The revision of the composition the goods left under; null for an item sold as itself.
  final int? revision;

  /// What came back of it.
  ExactQuantity back = ExactQuantity.zero;
}

/// One sold line: [quantity] of [itemId] on the document [documentId], and the movements it caused.
class DemoSoldGoods {
  DemoSoldGoods({required this.documentId, required this.line, required this.itemId, required this.quantity});

  final String documentId;
  final int line;
  final String itemId;
  final ExactQuantity quantity;
  final List<DemoSoldMovement> movements = [];

  /// How much of the line came back.
  ExactQuantity returned = ExactQuantity.zero;

  /// Takes [quantity] of the line back and answers what returns of each movement: every component by the same share, and
  /// with the last of the line all that is still out.
  List<(DemoSoldMovement, ExactQuantity)> takeBack(ExactQuantity quantity) {
    returned = returned + quantity;
    final sums = <(String, String?), (ExactQuantity, ExactQuantity)>{};
    for (final m in movements) {
      final (sold, back) = sums[(m.itemId, m.variantId)] ?? (ExactQuantity.zero, ExactQuantity.zero);
      sums[(m.itemId, m.variantId)] = (sold + m.quantity, back + m.back);
    }
    final due = {
      for (final MapEntry(:key, value: (sold, back)) in sums.entries) key: _share(sold) - back,
    };
    final out = <(DemoSoldMovement, ExactQuantity)>[];
    for (final m in movements) {
      final left = due[(m.itemId, m.variantId)]!;
      final still = m.quantity - m.back;
      final part = still < left ? still : left;
      if (part <= ExactQuantity.zero) continue;
      m.back = m.back + part;
      due[(m.itemId, m.variantId)] = left - part;
      out.add((m, part));
    }
    return out;
  }

  /// The part of [sold] that belongs to what came back so far, rounded half up to six decimals.
  ExactQuantity _share(ExactQuantity sold) => returned >= quantity
      ? sold
      : ExactQuantity.fromMicro(
          (sold.micro * returned.micro * BigInt.two + quantity.micro) ~/ (quantity.micro * BigInt.two),
        );
}

/// Every line the Demo sold out of its stock, the oldest first.
class DemoSoldBook {
  final List<DemoSoldGoods> _lines = [];

  /// Keeps the sold line [goods].
  void keep(DemoSoldGoods goods) => _lines.add(goods);

  /// The lines sold on [documentId]: of [itemId], or the one numbered [line], where it is said.
  List<DemoSoldGoods> of(String documentId, {String? itemId, int? line}) => [
    for (final l in _lines)
      if (l.documentId == documentId && (itemId == null || l.itemId == itemId) && (line == null || l.line == line)) l,
  ];

  /// The revision the movement [movementId] of a component came from; null for any other movement.
  int? revisionOf(String movementId) =>
      _lines.expand((l) => l.movements).where((m) => m.movementId == movementId).firstOrNull?.revision;
}
