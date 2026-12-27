// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands behind a file a visitor brings: the customers, the suppliers, the items and the shelves of the open
// business, the same stores its pages read. A line is judged by asking them, and its record is made with the command a
// form uses; taking it back uses the commands of the archive and of the ledger. An item also answers to the number a
// file gave it, as on the server.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart'
    show Supplier, SupplierDraft, SupplierStatus;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../codes/dk_code.dart';
import '../../failure/app_failure.dart';
import '../../people/same_person.dart';
import '../../trace/trace_logger.dart';
import 'demo_orders_domain.dart';
import 'demo_stock_candidates.dart';
import 'demo_stock_config_commands.dart';
import 'demo_stock_domain.dart';
import 'demo_stock_ids.dart';
import 'demo_stock_ledger.dart';
import 'demo_stock_operations.dart';
import 'demo_take_on_domain.dart';
import 'fake_billing_customers.dart';
import 'money/demo_commercial_terms_repository.dart';
import 'supplier_repository.dart';

/// The goods of a business: its items and places, what moved, the command of the opening page, and what its seed still
/// writes.
typedef DemoTakeOnGoods = ({
  DemoStockConfigCommands config,
  DemoStockLedger ledger,
  DemoStockOperations operations,
  Future<void> seeded,
});

/// The records of a kind the documents of a business name, by what names them; a record can be named more than once.
typedef DemoTakeOnDocuments = Map<TakeOnUse, Iterable<String?>>;

/// The stores of one business a file writes into, and the documents that use a record of a kind; [goods] is null where
/// it keeps no stock.
typedef DemoTakeOnStores = ({
  FakeBillingCustomerRepository customers,
  FakeSupplierRepository suppliers,
  DemoCommercialTerms services,
  List<VatRate> vatRates,
  DemoTakeOnDocuments Function(TakeOnKind kind) documents,
  DemoTakeOnGoods? goods,
});

/// Who is here already with some facts, as the forms of the Demo are told.
typedef DemoPeopleAlike = Future<List<PersonHit>> Function(String workspaceId, PersonFacts facts);

/// The records behind the files of the Demo.
class DemoTakeOnRecords implements InMemoryTakeOnRecords {
  /// The records, in the stores [storesOf] answers for a business; [alike] compares a line with the people of one.
  DemoTakeOnRecords(this.storesOf, {required this.alike});

  /// Who a line resembles.
  final DemoPeopleAlike alike;

  /// The stores of a business by its id.
  final DemoTakeOnStores Function(String workspaceId) storesOf;

  /// The items files brought, by the business and the number the file gave them.
  final _items = <(String, String), String>{};

  /// What the openings files booked cost, by the movement each became.
  final _costs = <String, int?>{};

  /// The records that were taken back and not brought again.
  final _withdrawn = <String>{};

  /// The openings that were taken back, and the movements against them: they are no use of an item or of a lot.
  final _undone = <String>{};

  int _requests = 0;

  /// A request id of its own for each writing of [row]: a line that is brought again is another request.
  String _request(TakeOnKind kind, TakeOnRow row) => 'take-on-${kind.wire}-${row.key}-${++_requests}';

  /// The numbers of the items files brought into [workspaceId], in the order they came.
  List<String> broughtItems(String workspaceId) => [
    for (final (business, key) in _items.keys)
      if (business == workspaceId) key,
  ];

  @override
  Future<TakeOnJudgement> judge(String workspaceId, TakeOnKind kind, TakeOnRow row, {String? former}) async {
    final stores = storesOf(workspaceId);
    await stores.goods?.seeded;
    final refusal = switch (kind) {
      TakeOnKind.customers => _judgeCustomer([
        for (final c in stores.customers.of(workspaceId))
          if (c.subjectId != former) c,
      ], row),
      TakeOnKind.suppliers => _judgeSupplier(stores.suppliers.suppliers.where((s) => s.id != former), row),
      TakeOnKind.items => await _judgeItem(workspaceId, stores.goods, row),
      TakeOnKind.stock => await _openingRefusal(workspaceId, stores.goods, row),
    };
    final facts = refusal == null ? _factsOf(kind, row) : null;
    return (
      refusal: refusal,
      remarks: [
        if (facts != null)
          for (final hit in await alike(workspaceId, facts))
            if (hit.id != former && !_withdrawn.contains(hit.id)) hit,
      ],
    );
  }

  /// What a line about a person or a company is compared by, as a form sends it; null for goods.
  static PersonFacts? _factsOf(TakeOnKind kind, TakeOnRow row) {
    String value(String column) => _value(row, column);
    final contact = value('contact');
    return switch (kind) {
      TakeOnKind.customers => PersonFacts(
        firstName: value('first_name'),
        lastName: value('last_name'),
        company: value('company'),
        vatId: value('vat_id'),
        legalId: value('legal_id'),
        email: value('email'),
        phone: value('phone'),
        postalCode: value('postal_code'),
        country: value('country_code'),
      ),
      TakeOnKind.suppliers => PersonFacts(
        name: value('name'),
        vatId: value('vat_id'),
        email: contact.contains('@') ? contact : '',
        phone: contact.contains('@') || !contact.contains(RegExp('[0-9]')) ? '' : contact,
        postalCode: value('postal_code'),
        country: value('country_code'),
      ),
      TakeOnKind.items || TakeOnKind.stock => null,
    };
  }

  /// Why the [customers] refuse [row], or null.
  static TakeOnLineRefusal? _judgeCustomer(List<BillingParty> customers, TakeOnRow row) =>
      row.nameIn(TakeOnKind.customers).isEmpty
      ? _refused('company', 'missing')
      : _takenIn(row, 'vat_id', [for (final c in customers) c.draft.vatId]);

  /// Why the [suppliers] refuse [row], or null.
  static TakeOnLineRefusal? _judgeSupplier(Iterable<Supplier> suppliers, TakeOnRow row) =>
      row.nameIn(TakeOnKind.suppliers).isEmpty
      ? _refused('name', 'missing')
      : _takenIn(row, 'vat_id', [for (final s in suppliers) s.taxIdEntered]) ??
            _takenIn(row, 'number', [for (final s in suppliers) s.number]);

  /// Why the places of [goods] refuse [row], or null.
  Future<TakeOnLineRefusal?> _judgeItem(String workspaceId, DemoTakeOnGoods? goods, TakeOnRow row) async {
    if (row.nameIn(TakeOnKind.items).isEmpty) return _refused('name', 'missing');
    return _value(row, 'home_place').isEmpty ? null : (await _placeOf(workspaceId, goods, row, 'home_place')).refusal;
  }

  @override
  Future<TakeOnMade> make(String workspaceId, TakeOnKind kind, TakeOnRow row, {String? former}) async {
    final stores = storesOf(workspaceId);
    try {
      final id = await switch (kind) {
        TakeOnKind.customers => _customer(workspaceId, stores.customers, row, former),
        TakeOnKind.suppliers => _supplier(workspaceId, stores.suppliers, row, former),
        TakeOnKind.items => _item(workspaceId, stores, row, former),
        TakeOnKind.stock => _opening(workspaceId, stores.goods, row),
      };
      _withdrawn.remove(id);
      return (recordId: id, refusal: null);
    } on Object catch (error, stack) {
      TraceLogger.instance.warn('take_on', 'a store of the Demo refused a line', error: error, stackTrace: stack);
      return (recordId: null, refusal: _refusalOf(error, stack));
    }
  }

  @override
  Future<Map<String, Set<TakeOnUse>>> uses(String workspaceId, TakeOnKind kind, Set<String> ids) async {
    final stores = storesOf(workspaceId);
    await stores.goods?.seeded;
    final uses = <String, Set<TakeOnUse>>{};
    void use(String? id, TakeOnUse by) {
      if (id != null && ids.contains(id)) uses.putIfAbsent(id, () => {}).add(by);
    }

    for (final MapEntry(key: by, value: named) in stores.documents(kind).entries) {
      for (final id in named) {
        use(id, by);
      }
    }
    switch (kind) {
      case TakeOnKind.customers:
        for (final party in stores.customers.of(workspaceId)) {
          if (!party.isCustomerOnly) use(party.subjectId, TakeOnUse.other);
        }
      case TakeOnKind.suppliers:
        break;
      case TakeOnKind.items:
        for (final movement in _moved(stores.goods)) {
          use(movement.itemId, TakeOnUse.stock);
        }
      case TakeOnKind.stock:
        // newest first: what came after an opening is met before it
        final later = <(String, String?)>{};
        for (final movement in _moved(stores.goods)) {
          final goods = (movement.itemId, movement.lotId);
          if (later.contains(goods)) use(movement.id, TakeOnUse.stock);
          if (movement.reason != 'opening') later.add(goods);
        }
    }
    return uses;
  }

  /// The movements of [goods] that count, the newest first: without the openings that were taken back.
  Iterable<StockMovementRow> _moved(DemoTakeOnGoods? goods) =>
      goods?.ledger.movements.where((movement) => !_undone.contains(movement.id)) ?? const [];

  @override
  Future<void> takeBack(String workspaceId, TakeOnKind kind, String id) async {
    final stores = storesOf(workspaceId);
    try {
      switch (kind) {
        case TakeOnKind.customers:
          final party = stores.customers.of(workspaceId).where((p) => p.subjectId == id).firstOrNull;
          if (party != null && !party.archived) {
            await stores.customers.archive(workspaceId, id, archived: true, expectedRevision: party.revision);
          }
        case TakeOnKind.suppliers:
          await stores.suppliers.setStatus(id, SupplierStatus.archived);
        case TakeOnKind.items:
          await stores.services.switchService(id, on: false);
          _candidates(stores.goods)?.switchItem(id, on: false);
        case TakeOnKind.stock:
          final goods = _goods(stores.goods);
          final opened = goods.ledger.movements.firstWhere((movement) => movement.id == id);
          _undone.addAll([id, goods.operations.takeOpeningBack(opened, _costs.remove(id)).id]);
      }
      _withdrawn.add(id);
    } on Object catch (error, stack) {
      Error.throwWithStackTrace(takeOnFailureFrom(error), stack);
    }
  }

  static DemoStockCandidates? _candidates(DemoTakeOnGoods? goods) => goods?.ledger.candidates;

  /// Makes the customer of [row], or brings [former] back from the archive with the values of the line.
  Future<String> _customer(
    String workspaceId,
    FakeBillingCustomerRepository customers,
    TakeOnRow row,
    String? former,
  ) async {
    final draft = _customerDraft(row);
    final capacity = row.values?['capacity'];
    final party = customers.of(workspaceId).where((p) => p.subjectId == former).firstOrNull;
    if (party == null) {
      final requestId = _request(TakeOnKind.customers, row);
      return customers.createFromFile(workspaceId, draft, requestId: requestId, capacity: capacity);
    }
    final saved = await customers.save(
      workspaceId,
      party.subjectId,
      draft,
      expectedRevision: party.revision,
      capacity: capacity,
    );
    if (saved.archived) {
      await customers.archive(workspaceId, saved.subjectId, archived: false, expectedRevision: saved.revision);
    }
    return saved.subjectId;
  }

  /// The name, the address and the numbers in [row].
  static BillingPartyDraft _customerDraft(TakeOnRow row) => BillingPartyDraft(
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
  );

  /// Makes the supplier of [row], or brings [former] back from the archive with the values of the line.
  Future<String> _supplier(String workspaceId, FakeSupplierRepository suppliers, TakeOnRow row, String? former) async {
    final id = await suppliers.save(workspaceId, _supplierDraft(row, former));
    if (former != null) await suppliers.setStatus(id, SupplierStatus.active);
    return id;
  }

  /// The name, the address and the numbers in [row], for the supplier [id] or a new one.
  static SupplierDraft _supplierDraft(TakeOnRow row, String? id) => SupplierDraft(
    id: id,
    name: _value(row, 'name'),
    number: _value(row, 'number'),
    taxId: _value(row, 'vat_id'),
    contact: _value(row, 'contact'),
    street: _value(row, 'street'),
    postalCode: _value(row, 'postal_code'),
    city: _value(row, 'city'),
    subdivision: _value(row, 'subdivision'),
    countryCode: _value(row, 'country_code'),
  );

  /// Makes the item of [row], or switches [former] on again with the values of the line. An item counted in another unit
  /// is another item. A VAT rate the business does not have leaves the item with the usual one.
  Future<String> _item(String workspaceId, DemoTakeOnStores stores, TakeOnRow row, String? former) async {
    final goods = _goods(stores.goods);
    final home = _value(row, 'home_place').isEmpty
        ? null
        : (await _placeOf(workspaceId, goods, row, 'home_place')).place?.id;
    final percent = _value(row, 'vat_rate').isEmpty ? null : _amount(row, 'vat_rate');
    final barcode = _value(row, 'barcode');
    final draft = NewStockItemDraft(
      name: _value(row, 'name'),
      // without a price it is not on sale, as the server takes it
      priceCents: _value(row, 'price').isEmpty ? null : _minor(_amount(row, 'price'), _one),
      sellable: _value(row, 'price').isNotEmpty,
      inventoryUnit: _value(row, 'unit').isEmpty ? 'piece' : _value(row, 'unit'),
      vatRateId: [
        for (final rate in stores.vatRates)
          if (percent != null && rate.active && ExactQuantity.parse('${rate.percent}') == percent) rate.id,
      ].firstOrNull,
      barcode: barcode.isEmpty ? null : barcode,
      homeLocationId: home,
    );
    final request = _request(TakeOnKind.items, row);
    final known = former == null ? null : goods.ledger.itemOf(former);
    if (known == null || known.unit != draft.inventoryUnit) {
      final saved = await goods.config.createItem(workspaceId, draft, request);
      return _items[(workspaceId, row.key)] = saved.id;
    }
    await goods.config.renewItem(workspaceId, known.id, draft, request);
    await stores.services.switchService(
      known.id,
      on: true,
      name: draft.name,
      priceCents: draft.priceCents ?? 0,
      vatRateId: draft.vatRateId,
    );
    _candidates(goods)?.switchItem(known.id, on: true, name: draft.name);
    return _items[(workspaceId, row.key)] = known.id;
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
    final cost = _value(row, 'unit_cost').isEmpty ? null : _minor(quantity, _amount(row, 'unit_cost'));
    await goods.operations.openStock(
      workspaceId,
      [
        StockOpeningLine(
          itemId: item!,
          quantity: quantity.text,
          toLocationId: place!.id,
          totalCostMinor: cost,
          unit: unit.isEmpty ? null : unit,
          lotCode: lot.isEmpty ? null : lot,
        ),
      ],
      _request(TakeOnKind.stock, row),
      openingPlaceId: DemoStockPlace.opening,
    );
    final id = goods.ledger.movements.firstWhere((movement) => !before.contains(movement.id)).id;
    _costs[id] = cost;
    return id;
  }

  /// Why [row] is no opening the shelves can take: its item or its place is unknown, or the opening is there already.
  Future<TakeOnLineRefusal?> _openingRefusal(String workspaceId, DemoTakeOnGoods? goods, TakeOnRow row) async {
    final item = goods == null ? null : await _itemOf(workspaceId, goods, _value(row, 'item'));
    if (item == null) return _refused('item', 'unknown');
    final (:place, :refusal) = await _placeOf(workspaceId, goods, row, 'place');
    if (place == null) return refusal;
    final opened = _moved(goods).any((m) => m.itemId == item && m.toLocationId == place.id && m.reason == 'opening');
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
