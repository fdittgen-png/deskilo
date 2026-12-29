// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What buying and selling an item of the Demo will do to its stock and its money, worked out from the draft of the form by the
// rules of the server's item_example_v1. Both answer the cases of test/fixtures/item_example_cases.json. Nothing is stored.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, ExactQuantityException;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/stock/domain/item_composition.dart';
import '../../../features/stock/domain/item_groups.dart';
import '../../../features/stock/domain/unit_conversions.dart';
import '../../codes/dk_code.dart';
import 'demo_item_parts.dart';
import 'demo_stock_domain.dart';

/// What an example asks of the business it is for, each read at the moment it is asked.
class DemoExampleBooks {
  const DemoExampleBooks({
    required this.parts,
    required this.knows,
    required this.nameOf,
    required this.sizesOf,
    required this.groupValues,
    required this.unitCodes,
    required this.vatPercents,
    required this.chargesVat,
    required this.promoOf,
    required this.maySetUp,
    required this.seesFinances,
  });

  /// The rule a sale takes composed goods apart by, with the items and the conversions of the business.
  final DemoItemParts parts;

  /// Whether the item is one of the business's.
  final bool Function(String itemId) knows;

  /// The name of an item, with its size when it has one.
  final String Function(DemoGoods goods) nameOf;

  /// The ids of the sizes of an item.
  final Set<String> Function(String itemId) sizesOf;

  /// What a group says, with what the group above it says where it is silent; null for a group nobody knows.
  final Map<String, Object?>? Function(String groupId) groupValues;

  /// The codes of the units of the business.
  final Set<String> Function() unitCodes;

  /// The VAT rates of the business in percent, by id.
  final Map<String, num> Function() vatPercents;

  /// Whether the business charges VAT.
  final bool Function() chargesVat;

  /// The special offer that runs today for an item; null without one.
  final int? Function(String itemId) promoOf;

  /// Whether the person looking may save a part of the form.
  final bool Function() maySetUp;

  /// Whether the person looking has the right to the finances.
  final bool Function() seesFinances;
}

/// One pack an example sells, or the single piece: its unit, a price of its own and what it holds.
typedef _Sold = ({String unit, int? own, int num, int den});

/// Works the example out, in the shape the server answers it.
class DemoItemExample {
  const DemoItemExample(this._books);

  final DemoExampleBooks _books;

  static final _digits = RegExp(r'^[0-9]{1,15}$');
  static final _amount = RegExp(r'^[0-9]{1,12}(\.[0-9]{1,6})?$');
  static final _percent = RegExp(r'^[0-9]{1,3}(\.[0-9]{1,6})?$');

  /// The largest amount a browser counts exactly.
  static final _largest = BigInt.two.pow(52);

  /// [value] as text; empty when it is not said.
  static String _text(Object? value) => value == null ? '' : '$value';

  /// The whole number in [value]; null when it is none.
  static int? _whole(Object? value) => _digits.hasMatch(_text(value)) ? int.parse('$value') : null;

  /// The objects in the list [value]; empty when there is no list.
  static List<Map<String, Object?>> _list(Object? value) => value is List ? value.cast<Map<String, Object?>>() : const [];

  /// [num] / [den] as a whole number, half up.
  static int _halfUp(BigInt num, BigInt den) => ((num * BigInt.two + den) ~/ (den * BigInt.two)).toInt();

  /// [num] / [den] as the stock keeps it: six decimals.
  static ExactQuantity _kept(int num, int den) => ExactQuantity.fromMicro(DemoItemParts.rounded(BigInt.from(num), BigInt.from(den)));

  /// An answer that names the [fields] that cannot be read, and nothing else.
  static Map<String, Object?> _unread(List<String> fields) =>
      {'unreadable': fields, 'lines': const <Object?>[], 'hints': const <Object?>[], 'parts': const <Object?>[]};

  /// The example for [draft], as `item_example_v1` takes and answers it.
  Map<String, Object?> of(Map<String, Object?> draft) {
    if (!_books.maySetUp()) throw const PostgrestException(message: 'not allowed to set up an item', code: DkCode.dkn01);
    if (_text(draft['inventory_unit']).isEmpty) throw const PostgrestException(message: 'the draft is malformed', code: DkCode.dkg11);
    final id = _text(draft['item_id']);
    if (id.isNotEmpty && !_books.knows(id)) throw const PostgrestException(message: 'not an item of this business', code: DkCode.dkg04);
    final fields = _unreadable(draft);
    if (fields.isNotEmpty) return _unread(fields);
    try {
      return _worked(draft);
    } on ExactQuantityException {
      return _unread(const ['price']); // too large to count with is as good as unreadable
    }
  }

  /// The fields of [draft] that cannot be read, in the server's order and by its names; what is not said is no mistake.
  List<String> _unreadable(Map<String, Object?> draft) {
    bool badPrice(Object? v) => v != null && _whole(v) == null;
    bool noFactor(Object? v) => (_whole(v) ?? 0) == 0;
    final units = _list(draft['units']);
    final size = draft['variant'] as Map<String, Object?>?;
    final cost = draft['cost'];
    final rate = _text(draft['vat_rate_id']);
    final group = _text(draft['group_id']);
    final known = _books.unitCodes();
    bool noUnit(Object? v) => _text(v).isNotEmpty && !known.contains(v);
    return [
      if (badPrice(draft['price_cents'])) 'price',
      if (badPrice(size?['price_cents'])) 'variant.price',
      for (final (i, u) in units.indexed)
        if (_text(u['unit']).isNotEmpty) ...[
          for (final k in const ['factor_num', 'factor_den'])
            if (noFactor(u[k])) 'units[$i].$k',
          if (badPrice(u['price_cents'])) 'units[$i].price_cents',
        ],
      if (cost is Map && (_whole(cost['minor']) == null || noFactor(cost['num']) || noFactor(cost['den'])) && _books.seesFinances()) 'cost',
      if (rate.isNotEmpty && !_books.vatPercents().containsKey(rate)) 'vat_rate_id',
      for (final (i, c) in _list(draft['components']).indexed)
        if (!_readsPart(c, _text(draft['item_id']))) 'components[$i]',
      if (group.isNotEmpty && _books.groupValues(group) == null) 'group_id',
      if (_text(size?['id']) case final s when s.isNotEmpty && !_books.sizesOf(_text(draft['item_id'])).contains(s)) 'variant',
      for (final k in const ['inventory_unit', 'sale_unit', 'purchase_unit'])
        if (noUnit(draft[k])) k,
      for (final (i, u) in units.indexed)
        if (noUnit(u['unit'])) 'units[$i].unit',
    ];
  }

  /// Whether the component [c] of the item [of] can be counted: goods of the business in a unit that converts, never itself.
  bool _readsPart(Map<String, Object?> c, String of) {
    if (!_amount.hasMatch(_text(c['quantity'])) || !_percent.hasMatch(_text(c['waste_percent'] ?? '0'))) return false;
    final id = _text(c['item_id']);
    final item = _books.parts.itemOf(id);
    if (item == null || id == of) return false;
    final size = _text(c['variant_id']);
    return (size.isEmpty || _books.sizesOf(id).contains(size)) && _books.parts.factor(item, _text(c['unit'])) != null;
  }

  /// The example for a [draft] whose fields can all be read.
  Map<String, Object?> _worked(Map<String, Object?> draft) {
    final inventory = _text(draft['inventory_unit']);
    final units = _list(draft['units']);
    final components = _list(draft['components']);
    final kept = draft['stockable'] == true;
    final sold = draft['sold'] == true;
    final ownStock = kept && components.isEmpty;
    final group = _books.groupValues(_text(draft['group_id'])) ?? const <String, Object?>{};

    /// The unit the draft or its group says for one use, with the factor the group gives it.
    ({String unit, int? num, int den}) followed(Object? own, String unit, String num, String den) =>
        (unit: _text(own).isNotEmpty ? _text(own) : _text(group[unit]), num: _whole(group[num]), den: _whole(group[den]) ?? 1);
    final sale = followed(draft['sale_unit'], groupParamSaleUnit, groupParamSaleFactorNum, groupParamSaleFactorDen);
    final purchase = followed(draft['purchase_unit'], groupParamPurchaseUnit, groupParamPurchaseFactorNum, groupParamPurchaseFactorDen);
    final receive = followed(null, groupParamReceiveUnit, groupParamReceiveFactorNum, groupParamReceiveFactorDen);
    final steps = [
      for (final u in units) StockUnitDraft(unit: _text(u['unit']), factorNum: _whole(u['factor_num']) ?? 1, factorDen: _whole(u['factor_den']) ?? 1),
      for (final f in [sale, purchase, receive])
        if (f.num case final n?) StockUnitDraft(unit: f.unit, factorNum: n, factorDen: f.den),
    ];
    ({int num, int den})? factor(String unit) =>
        unitFactor(from: unit, to: inventory, inventoryUnit: inventory, itemUnits: steps, general: _books.parts.conversions());

    final lines = <Map<String, Object?>>[];
    final hints = <Map<String, Object?>>[];
    var stock = ExactQuantity.zero;
    final bought = ownStock && draft['bought'] != false && purchase.unit.isNotEmpty && purchase.unit != inventory ? purchase.unit : null;
    if (ownStock) {
      final holds = bought == null ? null : factor(bought);
      if (bought != null && holds == null) return _unread(const ['purchase_unit']);
      stock = holds == null ? ExactQuantity.parse('10') : _kept(2 * holds.num, holds.den);
      lines.add({
        'kind': 'arrives',
        'quantity': bought == null ? '10' : '2',
        'unit': bought ?? inventory,
        if (holds != null) 'holds': _kept(holds.num, holds.den).text,
        'stock': stock.text,
      });
    }
    if (sold) {
      final id = _text(draft['item_id']);
      final sizePrice = _whole((draft['variant'] as Map<String, Object?>?)?['price_cents']);
      final promo = sizePrice != null || id.isEmpty ? null : _books.promoOf(id);
      final price = sizePrice ?? promo ?? _whole(draft['price_cents']);
      // a size sold for its own price has no other price for a pack either
      int? own(Object? cents) => sizePrice == null ? _whole(cents) : null;
      final groupPrice = own(group[groupParamSalePrice]);
      final groupPack = sale.unit.isEmpty || sale.unit == inventory || units.any((u) => u['unit'] == sale.unit) ? null : factor(sale.unit);
      final packs = <_Sold>[
        (unit: inventory, own: null, num: 1, den: 1),
        // the unit it is sold in by its group stands in no row of the form: it is the first pack
        if (kept && groupPack != null) (unit: sale.unit, own: groupPrice, num: groupPack.num, den: groupPack.den),
        ...[
          for (final u in units)
            // the unit it only arrives in is not offered as a pack
            if (kept && _text(u['unit']).isNotEmpty && u['unit'] != inventory && (u['unit'] != bought || u['price_cents'] != null || u['unit'] == sale.unit))
              (
                unit: _text(u['unit']),
                own: own(u['price_cents']) ?? (u['unit'] == sale.unit ? groupPrice : null),
                num: _whole(u['factor_num'])!,
                den: _whole(u['factor_den'])!,
              ),
        ].take(3),
      ];
      for (final (i, pack) in packs.take(4).indexed) {
        if (price != null && BigInt.from(price) * BigInt.from(pack.num) * BigInt.two > _largest) return _unread(const ['price']);
        final amount = _priceOf(pack, price, inventory, own: true);
        final takes = _kept(pack.num, pack.den);
        final left = ownStock && takes <= stock ? stock = stock - takes : null;
        final money = _beforeVat(draft, amount, pack);
        lines.add({
          'kind': 'sold',
          'quantity': '1',
          'unit': pack.unit,
          if (left != null) 'stock': left.text,
          'amount_minor': ?amount,
          if (money != null) 'earned_minor': money.net - money.cost,
        });
        final singles = _priceOf(pack, price, inventory, own: false);
        if (i > 0 && amount != null && singles != null && amount > singles) {
          hints.add({'code': 'pack_dearer', 'unit': pack.unit, 'amount_minor': amount, 'other_minor': singles});
        }
        if (money != null && money.net < money.cost) {
          hints.add({'code': 'under_cost', 'unit': pack.unit, 'amount_minor': money.net, 'other_minor': money.cost});
        }
      }
      if (promo != null) hints.add({'code': 'promotion'});
    }
    if (kept) {
      for (final u in units) {
        final (n, d) = (_whole(u['factor_num']), _whole(u['factor_den']));
        if (_text(u['unit']).isNotEmpty && n! % d! != 0) hints.add({'code': 'remainder', 'unit': u['unit'], 'num': n, 'den': d});
      }
    }
    return {'unreadable': const <Object?>[], 'lines': lines, 'hints': hints, 'parts': sold ? _parts(components) : const <Object?>[]};
  }

  /// What one [pack] costs by the rule of every line of the Demo, with a price of its [own] or without; null while the
  /// [price] of one is not known and it has none.
  static int? _priceOf(_Sold pack, int? price, String inventory, {required bool own}) => price == null
      ? (own ? pack.own : null)
      : unitPriceCents(
          itemPriceCents: price,
          unit: pack.unit,
          inventoryUnit: inventory,
          itemUnits: [StockUnitDraft(unit: pack.unit, factorNum: pack.num, factorDen: pack.den, priceCents: own ? pack.own : null)],
          general: const [],
        );

  /// The [amount] of a [pack] before VAT and what it was bought for; null where one of them is not known, or not for the
  /// person looking.
  ({int net, int cost})? _beforeVat(Map<String, Object?> draft, int? amount, _Sold pack) {
    final cost = draft['cost'];
    final percent = _books.chargesVat() ? _books.vatPercents()[_text(draft['vat_rate_id'])] : 0;
    if (cost is! Map || amount == null || percent == null || !_books.seesFinances()) return null;
    BigInt whole(String key) => BigInt.from(_whole(cost[key])!);
    // a rate has up to three decimals (8.875), so it counts in thousandths
    final rate = BigInt.from((percent * 1000).round());
    final hundred = BigInt.from(100000);
    return (
      net: rate <= BigInt.zero ? amount : _halfUp(BigInt.from(amount) * hundred, hundred + rate),
      cost: _halfUp(BigInt.from(pack.num) * whole('minor') * whole('den'), BigInt.from(pack.den) * whole('num')),
    );
  }

  /// What leaves the stock when one made of [components] is sold, in the order of the form.
  List<Map<String, Object?>> _parts(List<Map<String, Object?>> components) {
    final out = <DemoGoods, DemoFraction>{};
    _books.parts.takeParts(
      [
        for (final c in components)
          CompositionPart(
            itemId: _text(c['item_id']),
            itemName: '',
            variantId: _text(c['variant_id']).isEmpty ? null : _text(c['variant_id']),
            quantity: ExactQuantity.parse(_text(c['quantity'])),
            unit: _text(c['unit']),
            wastePercent: ExactQuantity.parse(_text(c['waste_percent'] ?? '0')),
          ),
      ],
      (BigInt.one, BigInt.one),
      out,
    );
    return [
      for (final MapEntry(key: goods, value: (num, den)) in out.entries)
        {
          'name': _books.nameOf(goods),
          'quantity': ExactQuantity.fromMicro(DemoItemParts.rounded(num, den)).text,
          'unit': _books.parts.itemOf(goods.$1)!.inventoryUnit,
        },
    ];
  }
}
