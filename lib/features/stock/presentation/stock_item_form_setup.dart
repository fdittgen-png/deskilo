// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form for goods is opened with: the lists it chooses from, each read or said to be unread, the business's
// words, and the item a change starts from.
import '../../../core/trace/guarded.dart';
import '../application/stock_item_save.dart';
import '../domain/stock_config.dart';
import '../domain/stock_service_creator.dart';
import '../domain/workspace_units.dart';
import 'stock_item_example.dart' show ItemExampleAsk;
import 'stock_item_form_at.dart';
import 'stock_item_uses_draft.dart';

export 'stock_item_uses_draft.dart' show StockItemUsesSetup;

/// One list the form chooses from: what was read, or why it could not be.
class StockFormRead<T> {
  StockFormRead(this._read);

  final Future<List<T>> Function() _read;

  /// Null until it was read.
  List<T>? value;
  Object? error;

  /// Reads the list, or reads it again; a failure is kept for the form to say.
  Future<void> read() => guardRead<void>(
    domain: 'stock',
    message: 'a list of the item form could not be read',
    read: () async {
      value = await _read();
      error = null;
    },
    fallback: (e) => error = e,
  );
}

/// What the form is opened with: the lists it chooses from, the business's words and what the person may change.
class StockItemFormSetup {
  const StockItemFormSetup({
    required this.vat,
    required this.places,
    required this.units,
    required this.separator,
    required this.currency,
    required this.unit,
    this.chargesVat = true,
    this.lastRate,
    this.groupSaleUnit,
    this.groupPurchaseUnit,
    this.mayServices = true,
    this.mayStock = true,
    this.uses,
    this.example,
    this.tillOn = false,
    this.at,
  });

  /// The rates, the business's standard one first.
  final StockFormRead<StockVatChoice> vat;
  final StockFormRead<StockPlaceConfig> places;
  final List<WorkspaceUnit> units;

  /// What stands between the codes of a place's address.
  final String separator;
  final String currency;

  /// The unit a new item starts with.
  final String unit;
  final bool chargesVat;

  /// The rate of the item made last, which a new one starts with.
  final String? lastRate;

  /// The sale unit the item's group gives it.
  final String? groupSaleUnit;

  /// The purchase unit the item's group gives it.
  final String? groupPurchaseUnit;
  final bool mayServices;
  final bool mayStock;

  /// What the uses of the item need; null for a person who may not change the stock: only selling and buying is shown then.
  final StockItemUsesSetup? uses;

  /// Works out what buying and selling the item does; null where no example is shown.
  final ItemExampleAsk? example;

  /// Whether the business sells at the till, which takes single pieces only.
  final bool tillOn;

  /// The place the form opens at; null for its start.
  final StockItemFormPlace? at;
}

/// The item a change starts from: its values as they are stored and its stock settings; [config] is null where the
/// person cannot read them.
typedef StockItemFormStart = ({StockItemValues values, StockItemConfig? config});
