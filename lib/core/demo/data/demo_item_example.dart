// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What buying and selling an item of the Demo will do to its stock and its money, worked out from the draft of the form by the
// rules of the server's item_example_v1. Both answer the cases of test/fixtures/item_example_cases.json. Nothing is stored.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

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

final _digits = RegExp(r'^[0-9]{1,15}$');

/// [value] as text; empty when it is not said.
String _text(Object? value) => value == null ? '' : '$value';

/// The whole number in [value]; null when it is none.
int? _whole(Object? value) => _digits.hasMatch(_text(value)) ? int.parse('$value') : null;

/// The objects in the list [value]; empty when there is no list.
List<Map<String, Object?>> _list(Object? value) => value is List ? value.cast<Map<String, Object?>>() : const [];

/// A draft whose fields can be read, together with what its group says where it is silent.
class _Draft {
  _Draft(this.draft, this._group, this._general);

  final Map<String, Object?> draft;
  final Map<String, Object?> _group;
  final List<UnitConversion> _general;

  late final String inventory = _text(draft['inventory_unit']);
  late final List<Map<String, Object?>> units = _list(draft['units']);
  late final List<Map<String, Object?>> components = _list(draft['components']);
  bool get kept => draft['stockable'] == true;
  bool get sold => draft['sold'] == true;

  /// Whether the item has a stock of its own: one made of others has none.
  bool get ownStock => kept && components.isEmpty;

  /// The price of the size the example is for; null when it has none of its own.
  late final int? sizePrice = _whole((draft['variant'] as Map<String, Object?>?)?['price_cents']);

  late final _sale = _followed(
    draft['sale_unit'],
    groupParamSaleUnit,
    groupParamSaleFactorNum,
    groupParamSaleFactorDen,
  );
  late final _purchase = _followed(
    draft['purchase_unit'],
    groupParamPurchaseUnit,
    groupParamPurchaseFactorNum,
    groupParamPurchaseFactorDen,
  );
  late final _receive = _followed(null, groupParamReceiveUnit, groupParamReceiveFactorNum, groupParamReceiveFactorDen);

  /// The unit it is bought in, where that is another than the counted one.
  late final String? boughtIn =
      ownStock && draft['bought'] != false && _purchase.unit.isNotEmpty && _purchase.unit != inventory
      ? _purchase.unit
      : null;

  /// The unit the draft ([own]) or its group says for one use, with the factor the group gives it.
  ({String unit, int? num, int den}) _followed(Object? own, String unit, String num, String den) =>
      (
        unit: _text(own).isNotEmpty ? _text(own) : _text(_group[unit]),
        num: _whole(_group[num]),
        den: _whole(_group[den]) ?? 1,
      );

  /// What the draft and then its group say one of a unit holds.
  late final List<StockUnitDraft> _steps = [
    for (final u in units)
      StockUnitDraft(
        unit: _text(u['unit']),
        factorNum: _whole(u['factor_num']) ?? 1,
        factorDen: _whole(u['factor_den']) ?? 1,
      ),
    for (final f in [_sale, _purchase, _receive])
      if (f.num case final n?) StockUnitDraft(unit: f.unit, factorNum: n, factorDen: f.den),
  ];

  /// What one [unit] is in the counted unit; null without a conversion.
  ({int num, int den})? factor(String unit) =>
      unitFactor(from: unit, to: inventory, inventoryUnit: inventory, itemUnits: _steps, general: _general);

  /// The price [cents] of a pack; a size sold for its own price has no other price for a pack either.
  int? _own(Object? cents) => sizePrice == null ? _whole(cents) : null;

  /// What is sold, one of each: a single piece, then at most three packs in the order of the form.
  Iterable<_Sold> packs() {
    final groupPrice = _own(_group[groupParamSalePrice]);
    return [
      (unit: inventory, own: null, num: 1, den: 1),
      if (kept) ...[?_groupPack(groupPrice), for (final u in units.where(_offered).take(3)) _pack(u, groupPrice)],
    ].take(4);
  }

  /// The unit it is sold in by its group, which stands in no row of the form; null when there is none.
  _Sold? _groupPack(int? price) {
    if (_sale.unit.isEmpty || _sale.unit == inventory || units.any((u) => u['unit'] == _sale.unit)) return null;
    final f = factor(_sale.unit);
    return f == null ? null : (unit: _sale.unit, own: price, num: f.num, den: f.den);
  }

  /// Whether the row [u] is a pack to sell: the unit goods only arrive in is not offered as one.
  bool _offered(Map<String, Object?> u) =>
      _text(u['unit']).isNotEmpty &&
      u['unit'] != inventory &&
      (u['unit'] != boughtIn || u['price_cents'] != null || u['unit'] == _sale.unit);

  /// The row [u] as a pack, at its own price or the [groupPrice] of the unit the group sells in.
  _Sold _pack(Map<String, Object?> u, int? groupPrice) => (
    unit: _text(u['unit']),
    own: _own(u['price_cents']) ?? (u['unit'] == _sale.unit ? groupPrice : null),
    num: _whole(u['factor_num'])!,
    den: _whole(u['factor_den'])!,
  );

  /// The hints for the packs that hold no whole number of the counted unit.
  Iterable<Map<String, Object?>> remainders() => [
    for (final u in units)
      if (_text(u['unit']).isNotEmpty)
        if ((_whole(u['factor_num'])!, _whole(u['factor_den'])!) case (final n, final d) when n % d != 0)
          {'code': 'remainder', 'unit': u['unit'], 'num': n, 'den': d},
  ];
}

/// Works the example out, in the shape the server answers it.
class DemoItemExample {
  const DemoItemExample(this._books);

  final DemoExampleBooks _books;

  static final _amount = RegExp(r'^[0-9]{1,12}(\.[0-9]{1,6})?$');
  static final _percent = RegExp(r'^[0-9]{1,3}(\.[0-9]{1,6})?$');

  /// The largest amount a browser counts exactly.
  static final _largest = BigInt.two.pow(52);

  /// [num] / [den] as a whole number, half up.
  static int _halfUp(BigInt num, BigInt den) => ((num * BigInt.two + den) ~/ (den * BigInt.two)).toInt();

  /// The largest quantity the stock keeps, in millionths.
  static final _mostKept = BigInt.from(10).pow(18) - BigInt.one;

  /// [num] / [den] as the stock keeps it: six decimals; null where it is more than the stock can keep.
  static ExactQuantity? _quantity(BigInt num, BigInt den) {
    final micro = DemoItemParts.rounded(num, den);
    return micro > _mostKept ? null : ExactQuantity.fromMicro(micro);
  }

  /// The same for a factor.
  static ExactQuantity? _kept(int num, int den) => _quantity(BigInt.from(num), BigInt.from(den));

  /// An answer that names the [fields] that cannot be read, and nothing else.
  static Map<String, Object?> _unread(List<String> fields) =>
      {'unreadable': fields, 'lines': const <Object?>[], 'hints': const <Object?>[], 'parts': const <Object?>[]};

  /// The example for [draft] as the form reads it.
  Future<ItemExample> answer(Map<String, Object?> draft) async => ItemExample.fromJson(of(draft));

  /// The example for [draft], as `item_example_v1` takes and answers it.
  Map<String, Object?> of(Map<String, Object?> draft) {
    if (!_books.maySetUp()) {
      throw const PostgrestException(message: 'not allowed to set up an item', code: DkCode.dkn01);
    }
    if (_text(draft['inventory_unit']).isEmpty) {
      throw const PostgrestException(message: 'the draft is malformed', code: DkCode.dkg11);
    }
    final id = _text(draft['item_id']);
    if (id.isNotEmpty && !_books.knows(id)) {
      throw const PostgrestException(message: 'not an item of this business', code: DkCode.dkg04);
    }
    final fields = _unreadable(draft);
    if (fields.isNotEmpty) return _unread(fields);
    // too large to count with is as good as unreadable
    return _worked(draft) ?? _unread(const ['price']);
  }

  /// Whether [v] is said and is no price.
  static bool _badPrice(Object? v) => v != null && _whole(v) == null;

  /// Whether [v] can be no part of a factor: no whole number, or zero.
  static bool _noFactor(Object? v) => (_whole(v) ?? 0) == 0;

  /// The fields of [draft] that cannot be read, in the server's order and by its names; what is not said is no mistake.
  List<String> _unreadable(Map<String, Object?> draft) => [
    if (_badPrice(draft['price_cents'])) 'price',
    if (_badPrice((draft['variant'] as Map<String, Object?>?)?['price_cents'])) 'variant.price',
    for (final (i, u) in _list(draft['units']).indexed)
      if (_text(u['unit']).isNotEmpty) ...[
        for (final k in const ['factor_num', 'factor_den'])
          if (_noFactor(u[k])) 'units[$i].$k',
        if (_badPrice(u['price_cents'])) 'units[$i].price_cents',
      ],
    if (_badCost(draft['cost'])) 'cost',
    ..._unknown(draft),
  ];

  /// Whether the buying price [cost] cannot be read; without the right to the finances nobody is told.
  bool _badCost(Object? cost) =>
      cost is Map &&
      (_whole(cost['minor']) == null || _noFactor(cost['num']) || _noFactor(cost['den'])) &&
      _books.seesFinances();

  /// The fields of [draft] that name something the business does not have.
  List<String> _unknown(Map<String, Object?> draft) {
    final item = _text(draft['item_id']);
    final rate = _text(draft['vat_rate_id']);
    final group = _text(draft['group_id']);
    final size = _text((draft['variant'] as Map<String, Object?>?)?['id']);
    final known = {'', ..._books.unitCodes()};
    return [
      if (rate.isNotEmpty && !_books.vatPercents().containsKey(rate)) 'vat_rate_id',
      for (final (i, c) in _list(draft['components']).indexed)
        if (!_readsPart(c, item)) 'components[$i]',
      if (group.isNotEmpty && _books.groupValues(group) == null) 'group_id',
      if (size.isNotEmpty && !_books.sizesOf(item).contains(size)) 'variant',
      for (final k in const ['inventory_unit', 'sale_unit', 'purchase_unit'])
        if (!known.contains(_text(draft[k]))) k,
      for (final (i, u) in _list(draft['units']).indexed)
        if (!known.contains(_text(u['unit']))) 'units[$i].unit',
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

  /// The example for a [draft] whose fields can all be read; null where a number is too large to count with.
  Map<String, Object?>? _worked(Map<String, Object?> draft) {
    final d = _Draft(draft, _books.groupValues(_text(draft['group_id'])) ?? const {}, _books.parts.conversions());
    final holds = d.boughtIn == null ? null : d.factor(d.boughtIn!);
    if (d.boughtIn != null && holds == null) return _unread(const ['purchase_unit']);
    final stock = !d.ownStock
        ? ExactQuantity.zero
        : holds == null
        ? ExactQuantity.parse('10')
        : _kept(2 * holds.num, holds.den);
    if (stock == null) return null;
    final sold = d.sold
        ? _sold(d, stock)
        : (lines: const <Map<String, Object?>>[], hints: const <Map<String, Object?>>[]);
    final parts = d.sold ? _parts(d.components) : const <Map<String, Object?>>[];
    if (sold == null || parts == null) return null;
    return {
      'unreadable': const <Object?>[],
      'lines': [
        if (d.ownStock)
          {
            'kind': 'arrives',
            'quantity': holds == null ? '10' : '2',
            'unit': d.boughtIn ?? d.inventory,
            if (holds != null) 'holds': _kept(holds.num, holds.den)!.text, // half of the stock, which can be kept
            'stock': stock.text,
          },
        ...sold.lines,
      ],
      'hints': [...sold.hints, if (d.kept) ...d.remainders()],
      'parts': parts,
    };
  }

  /// One of each pack of [d] sold out of [arrived], and what is worth a second look; null where the price is too large to
  /// count with.
  ({List<Map<String, Object?>> lines, List<Map<String, Object?>> hints})? _sold(_Draft d, ExactQuantity arrived) {
    final item = _text(d.draft['item_id']);
    final promo = d.sizePrice != null || item.isEmpty ? null : _books.promoOf(item);
    final price = d.sizePrice ?? promo ?? _whole(d.draft['price_cents']);
    final lines = <Map<String, Object?>>[];
    final hints = <Map<String, Object?>>[];
    var stock = arrived;
    for (final pack in d.packs()) {
      if (price != null && BigInt.from(price) * BigInt.from(pack.num) * BigInt.two > _largest) return null;
      final amount = _priceOf(pack, price, d.inventory, own: true);
      final takes = _kept(pack.num, pack.den);
      if (takes == null) return null;
      // more than arrived is not taken: the line then says the money alone
      final taken = d.ownStock && takes <= stock;
      if (taken) stock = stock - takes;
      final money = _beforeVat(d.draft, amount, pack);
      lines.add({
        'kind': 'sold',
        'quantity': '1',
        'unit': pack.unit,
        if (taken) 'stock': stock.text,
        'amount_minor': ?amount,
        if (money != null) 'earned_minor': money.net - money.cost,
      });
      final singles = _priceOf(pack, price, d.inventory, own: false);
      if (amount != null && singles != null && amount > singles) {
        hints.add({'code': 'pack_dearer', 'unit': pack.unit, 'amount_minor': amount, 'other_minor': singles});
      }
      if (money != null && money.net < money.cost) {
        hints.add({'code': 'under_cost', 'unit': pack.unit, 'amount_minor': money.net, 'other_minor': money.cost});
      }
    }
    return (lines: lines, hints: [...hints, if (promo != null) {'code': 'promotion'}]);
  }

  /// What one [pack] costs by the rule of every line of the Demo, with a price of its [own] or without; null while the
  /// [price] of one is not known and it has none.
  static int? _priceOf(_Sold pack, int? price, String inventory, {required bool own}) => price == null
      ? (own ? pack.own : null)
      : unitPriceCents(
          itemPriceCents: price,
          unit: pack.unit,
          inventoryUnit: inventory,
          itemUnits: [
            StockUnitDraft(
              unit: pack.unit,
              factorNum: pack.num,
              factorDen: pack.den,
              priceCents: own ? pack.own : null,
            ),
          ],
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

  /// What leaves the stock when one made of [components] is sold, in the order of the form; null where it is more than a
  /// stock can keep.
  List<Map<String, Object?>>? _parts(List<Map<String, Object?>> components) {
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
    final parts = <Map<String, Object?>>[];
    for (final MapEntry(key: goods, value: (num, den)) in out.entries) {
      final quantity = _quantity(num, den);
      if (quantity == null) return null;
      parts.add({
        'name': _books.nameOf(goods),
        'quantity': quantity.text,
        'unit': _books.parts.itemOf(goods.$1)!.inventoryUnit,
      });
    }
    return parts;
  }
}
