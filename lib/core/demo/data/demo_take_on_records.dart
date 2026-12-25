// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands behind a file a visitor brings: the customers, the suppliers, the items and the shelves of the open
// business, the same stores its pages read. A line is judged by asking them, and its record is made with the command a
// form uses. An item also answers to the number a file gave it, as on the server.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier, SupplierDraft;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../codes/dk_code.dart';
import '../../failure/app_failure.dart';
import '../../trace/trace_logger.dart';
import 'demo_orders_domain.dart';
import 'demo_stock_config_commands.dart';
import 'demo_stock_domain.dart';
import 'demo_stock_ids.dart';
import 'demo_stock_ledger.dart';
import 'demo_stock_operations.dart';
import 'demo_take_on_domain.dart';
import 'fake_billing_customers.dart';
import 'supplier_repository.dart';

/// The goods of a business: its items and places, what moved, the command of the opening page, and what its seed still
/// writes.
typedef DemoTakeOnGoods = ({
  DemoStockConfigCommands config,
  DemoStockLedger ledger,
  DemoStockOperations operations,
  Future<void> seeded,
});

/// The stores of one business a file writes into; [goods] is null where it keeps no stock.
typedef DemoTakeOnStores = ({
  FakeBillingCustomerRepository customers,
  FakeSupplierRepository suppliers,
  List<VatRate> vatRates,
  DemoTakeOnGoods? goods,
});

/// Why the records refuse a line, or null, and the [others] of its kind: their names by their ids.
typedef _Said = ({TakeOnLineRefusal? refusal, Map<String, String> others});

/// The records behind the files of the Demo.
class DemoTakeOnRecords implements InMemoryTakeOnRecords {
  /// The records, in the stores [storesOf] answers for a business.
  DemoTakeOnRecords(this.storesOf);

  /// The stores of a business by its id.
  final DemoTakeOnStores Function(String workspaceId) storesOf;

  /// The items files brought, by the business and the number the file gave them.
  final _items = <(String, String), String>{};

  /// The numbers of the items files brought into [workspaceId], in the order they came.
  List<String> broughtItems(String workspaceId) => [
    for (final (business, key) in _items.keys)
      if (business == workspaceId) key,
  ];

  @override
  Future<TakeOnJudgement> judge(String workspaceId, TakeOnKind kind, TakeOnRow row) async {
    final stores = storesOf(workspaceId);
    await stores.goods?.seeded;
    final (:refusal, :others) = switch (kind) {
      TakeOnKind.customers => _judgeCustomer(stores.customers.of(workspaceId), row),
      TakeOnKind.suppliers => _judgeSupplier(stores.suppliers.suppliers, row),
      TakeOnKind.items => await _judgeItem(workspaceId, stores.goods, row),
      TakeOnKind.stock => (
        refusal: await _openingRefusal(workspaceId, stores.goods, row),
        others: const <String, String>{},
      ),
    };
    final name = _alike(row.nameIn(kind));
    return (
      refusal: refusal,
      remarks: [
        for (final MapEntry(key: id, value: other) in others.entries)
          if (refusal == null && _alike(other) == name) (alike: TakeOnAlike.name, recordId: id),
      ],
    );
  }

  /// What the [customers] say about [row], and their names.
  static _Said _judgeCustomer(List<BillingParty> customers, TakeOnRow row) => (
    refusal: row.nameIn(TakeOnKind.customers).isEmpty
        ? _refused('company', 'missing')
        : _takenIn(row, 'vat_id', [for (final c in customers) c.draft.vatId]),
    others: {for (final c in customers) c.subjectId: c.displayName},
  );

  /// What the [suppliers] say about [row], and their names.
  static _Said _judgeSupplier(Iterable<Supplier> suppliers, TakeOnRow row) => (
    refusal: row.nameIn(TakeOnKind.suppliers).isEmpty
        ? _refused('name', 'missing')
        : _takenIn(row, 'vat_id', [for (final s in suppliers) s.taxIdEntered]) ??
              _takenIn(row, 'number', [for (final s in suppliers) s.number]),
    others: {for (final s in suppliers) s.id: s.name},
  );

  /// What the items and places of [goods] say about [row], and the names of the items.
  Future<_Said> _judgeItem(String workspaceId, DemoTakeOnGoods? goods, TakeOnRow row) async {
    TakeOnLineRefusal? refusal;
    if (row.nameIn(TakeOnKind.items).isEmpty) {
      refusal = _refused('name', 'missing');
    } else if (_value(row, 'home_place').isNotEmpty) {
      refusal = (await _placeOf(workspaceId, goods, row, 'home_place')).refusal;
    }
    return (
      refusal: refusal,
      others: {for (final item in goods?.ledger.itemList ?? const <StockItem>[]) item.id: item.name},
    );
  }

  @override
  Future<TakeOnMade> make(String workspaceId, TakeOnKind kind, TakeOnRow row) async {
    final stores = storesOf(workspaceId);
    try {
      final id = await switch (kind) {
        TakeOnKind.customers => _customer(workspaceId, stores.customers, row),
        TakeOnKind.suppliers => _supplier(workspaceId, stores.suppliers, row),
        TakeOnKind.items => _item(workspaceId, stores, row),
        TakeOnKind.stock => _opening(workspaceId, stores.goods, row),
      };
      return (recordId: id, refusal: null);
    } on Object catch (error, stack) {
      TraceLogger.instance.warn('take_on', 'a store of the Demo refused a line', error: error, stackTrace: stack);
      return (recordId: null, refusal: _refusalOf(error, stack));
    }
  }

  Future<String> _customer(String workspaceId, FakeBillingCustomerRepository customers, TakeOnRow row) =>
      customers.create(
        workspaceId,
        BillingPartyDraft(
          courtesy: _value(row, 'courtesy'),
          firstName: _value(row, 'first_name'),
          lastName: _value(row, 'last_name'),
          company: _value(row, 'company'),
          street: _value(row, 'street'),
          postalCode: _value(row, 'postal_code'),
          city: _value(row, 'city'),
          subdivision: _value(row, 'subdivision'),
          countryCode: _value(row, 'country_code'),
          vatId: _value(row, 'vat_id'),
          legalId: _value(row, 'legal_id'),
          email: _value(row, 'email'),
          phone: _value(row, 'phone'),
        ),
        requestId: 'take-on-customer-${row.key}',
        capacity: row.values?['capacity'],
      );

  Future<String> _supplier(String workspaceId, FakeSupplierRepository suppliers, TakeOnRow row) => suppliers.save(
    workspaceId,
    SupplierDraft(
      name: _value(row, 'name'),
      number: _value(row, 'number'),
      taxId: _value(row, 'vat_id'),
      contact: _value(row, 'contact'),
      street: _value(row, 'street'),
      postalCode: _value(row, 'postal_code'),
      city: _value(row, 'city'),
      subdivision: _value(row, 'subdivision'),
      countryCode: _value(row, 'country_code'),
    ),
  );

  /// Makes the item of [row]. A VAT rate the business does not have leaves the item with the usual one.
  Future<String> _item(String workspaceId, DemoTakeOnStores stores, TakeOnRow row) async {
    final goods = _goods(stores.goods);
    final home = _value(row, 'home_place').isEmpty
        ? null
        : (await _placeOf(workspaceId, goods, row, 'home_place')).place?.id;
    final percent = _value(row, 'vat_rate').isEmpty ? null : _amount(row, 'vat_rate');
    final barcode = _value(row, 'barcode');
    final saved = await goods.config.createItem(
      workspaceId,
      NewStockItemDraft(
        name: _value(row, 'name'),
        priceCents: _value(row, 'price').isEmpty ? 0 : _minor(_amount(row, 'price'), _one),
        inventoryUnit: _value(row, 'unit').isEmpty ? 'piece' : _value(row, 'unit'),
        vatRateId: [
          for (final rate in stores.vatRates)
            if (percent != null && rate.active && ExactQuantity.parse('${rate.percent}') == percent) rate.id,
        ].firstOrNull,
        barcode: barcode.isEmpty ? null : barcode,
        homeLocationId: home,
      ),
      'take-on-item-${row.key}',
    );
    return _items[(workspaceId, row.key)] = saved.id;
  }

  /// Books the opening of [row] and answers the movement it became.
  Future<String> _opening(String workspaceId, DemoTakeOnGoods? held, TakeOnRow row) async {
    final goods = _goods(held);
    final item = await _itemOf(workspaceId, goods, _value(row, 'item'));
    final place = (await _placeOf(workspaceId, goods, row, 'place')).place;
    final quantity = _amount(row, 'quantity');
    final unit = _value(row, 'unit');
    final lot = _value(row, 'lot');
    final before = {for (final movement in goods.ledger.movements) movement.id};
    await goods.operations.openStock(
      workspaceId,
      [
        StockOpeningLine(
          itemId: item!,
          quantity: quantity.text,
          toLocationId: place!.id,
          totalCostMinor: _value(row, 'unit_cost').isEmpty ? null : _minor(quantity, _amount(row, 'unit_cost')),
          unit: unit.isEmpty ? null : unit,
          lotCode: lot.isEmpty ? null : lot,
        ),
      ],
      'take-on-stock-${row.key}',
      openingPlaceId: DemoStockPlace.opening,
    );
    return goods.ledger.movements.firstWhere((movement) => !before.contains(movement.id)).id;
  }

  /// Why [row] is no opening the shelves can take: its item or its place is unknown, or the opening is there already.
  Future<TakeOnLineRefusal?> _openingRefusal(String workspaceId, DemoTakeOnGoods? goods, TakeOnRow row) async {
    final item = goods == null ? null : await _itemOf(workspaceId, goods, _value(row, 'item'));
    if (item == null) return _refused('item', 'unknown');
    final (:place, :refusal) = await _placeOf(workspaceId, goods, row, 'place');
    if (place == null) return refusal;
    final opened = goods!.ledger.movements.any(
      (m) => m.itemId == item && m.toLocationId == place.id && m.reason == 'opening',
    );
    return opened ? _refused('place', 'opening_exists') : null;
  }

  /// The item with [number]: the one a file brought under it, or the one with this barcode.
  Future<String?> _itemOf(String workspaceId, DemoTakeOnGoods goods, String number) async {
    if (_items[(workspaceId, number)] case final id?) return id;
    for (final item in goods.ledger.itemList) {
      final codes = (await goods.config.item(workspaceId, item.id))?.codes ?? const [];
      if (codes.any((c) => c.unit == null && c.code == number)) return item.id;
    }
    return null;
  }

  /// The place whose code stands in [column] of [row], or why there is none. Two places may share a code.
  Future<({StockPlaceConfig? place, TakeOnLineRefusal? refusal})> _placeOf(
    String workspaceId,
    DemoTakeOnGoods? goods,
    TakeOnRow row,
    String column,
  ) async {
    final code = _value(row, column);
    final found = [
      for (final place in await goods?.config.places(workspaceId) ?? const <StockPlaceConfig>[])
        if (place.code == code && place.active && !place.virtual) place,
    ];
    return found.length == 1
        ? (place: found.single, refusal: null)
        : (place: null, refusal: _refused(column, found.isEmpty ? 'unknown' : 'ambiguous'));
  }

  /// The stock a line writes into; a business without one refuses as its own commands do.
  static DemoTakeOnGoods _goods(DemoTakeOnGoods? goods) =>
      goods ?? (throw const StockConfigRefused('request', StockRefusal.malformed));

  static String _value(TakeOnRow row, String column) => (row.values?[column] ?? '').trim();

  /// The refusal of the value in [column] of [row] when one of [others] is the same, however either is spaced.
  static TakeOnLineRefusal? _takenIn(TakeOnRow row, String column, Iterable<String> others) {
    final value = _alike(_value(row, column));
    return value.isNotEmpty && others.any((other) => _alike(other) == value) ? _refused(column, 'taken') : null;
  }

  /// [text] as it is compared: without blanks, dots and hyphens, in small letters.
  static String _alike(String text) => text.toLowerCase().replaceAll(RegExp(r'[\s.\-]'), '');

  static final _one = ExactQuantity.parse('1');

  /// The number in [column] of [row]; one that is none is refused under the name of its column.
  static ExactQuantity _amount(TakeOnRow row, String column) =>
      ExactQuantity.tryParse(_value(row, column)).value ??
      (throw StockConfigRefused(column, StockRefusal.quantityInvalid));

  /// What [quantity] units cost at [each], in minor units: every business of the Demo that keeps stock counts in cents.
  static int _minor(ExactQuantity quantity, ExactQuantity each) {
    final scale = _one.micro * _one.micro;
    return ((quantity.micro * each.micro * BigInt.from(100) + scale ~/ BigInt.two) ~/ scale).toInt();
  }

  static TakeOnLineRefusal _refused(String field, String reason) =>
      TakeOnLineRefusal(code: DkCode.dkg11, field: field, reason: reason);

  /// The refusal of the line [error] stands for. One that is no refusal goes on as the failure of the call.
  static TakeOnLineRefusal _refusalOf(Object error, StackTrace stack) => switch (error) {
    // a store names the column behind the line: lines[0].quantity
    StockConfigRefused(:final field, :final reason) when TakeOnKind.numbers.contains(field.split('.').last) =>
      TakeOnLineRefusal(code: DkCode.dkg11, field: field.split('.').last, reason: 'malformed', message: reason.wire),
    StockConfigRefused(:final field, :final reason) => _refused(field, reason.wire),
    BillingCustomerRefusal(kind: BillingCustomerRefusalKind.notAllowed) => const TakeOnLineRefusal(code: DkCode.dkn01),
    BillingCustomerRefusal(kind: BillingCustomerRefusalKind.nameNeeded) => _refused('company', 'missing'),
    _ => switch (takeOnFailureFrom(error)) {
      TakeOnNotAllowed() => const TakeOnLineRefusal(code: DkCode.dkn01),
      TakeOnFailed(failure: Refusal(:final code)) when code != null => TakeOnLineRefusal(code: code),
      final failure => Error.throwWithStackTrace(failure, stack),
    },
  };
}
