// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the stock needs from the services of the business to make and to change an item: the VAT rates it may be
// taxed at, what its service holds, and the change of it. The stock never imports the money feature for this: the
// app wires this port (lib/app), and whether it is wired says whether a new item may be made here. A NEW item is one
// stock command (`StockConfigCommands.createItem`) that makes its service on the server.
import '../../../core/failure/app_failure.dart';
import '../../../core/failure/moved_value.dart';

/// A VAT rate a service may take: its id, the owner's word for it, and how many per cent it is.
typedef StockVatChoice = ({String id, String label, double percent});

/// What the form of an item reads from the item's service. [vatRateId] is empty while the business's standard rate
/// applies.
typedef StockServiceFacts = ({String name, int priceCents, String vatRateId, String description});

/// What the form of an item changes on its service; a null field stays as it is stored.
class StockServiceChange {
  const StockServiceChange({this.name, this.priceCents, this.vatRateId, this.description});

  final String? name;

  /// The price with its VAT, in minor units.
  final int? priceCents;
  final String? vatRateId;
  final String? description;

  /// Whether there is nothing to send.
  bool get isEmpty => name == null && priceCents == null && vatRateId == null && description == null;
}

/// Somebody else changed a value of the item's service since the form showed it; nothing was saved.
class StockServiceMoved implements TypedRefusal {
  const StockServiceMoved(this.values);

  /// The values that moved, with what is stored now.
  final List<MovedValue> values;

  @override
  String toString() => 'StockServiceMoved(${values.map((v) => v.column).join(', ')})';
}

/// The services of the business, as far as an item of the stock needs them.
abstract interface class StockServiceCreator {
  /// The active VAT rates of the business, the default first; [keep] is a rate shown although it is switched off,
  /// because the item holds it.
  Future<List<StockVatChoice>> vatChoices(String workspaceId, {String? keep});

  /// Whether the business charges VAT, so that its prices include it.
  Future<bool> chargesVat(String workspaceId);

  /// What of [grossCents] is left before VAT at [percent], rounded as the server rounds an invoice line.
  int beforeVat(int grossCents, double percent);

  /// The rate of the item made last, for the next one; null when there is none that is known.
  Future<String?> lastItemRate(String workspaceId);

  /// What the service of [itemId] holds; null when it cannot be seen.
  Future<StockServiceFacts?> facts(String itemId);

  /// Changes the service of [itemId]: only what [change] names is sent. [seen] is what the person saw of it, in the
  /// form or in a note about a value somebody else had stored: where somebody else has changed one of the named values
  /// since, nothing is saved and [StockServiceMoved] says which.
  Future<void> change(String itemId, StockServiceChange change, {required StockServiceFacts seen});
}

/// The VAT rates a group or an item may choose from in the business [workspaceId]: none while it is not registered for
/// VAT. The rates stored before stay stored and are offered again once it registers.
Future<List<StockVatChoice>> offeredVatChoices(StockServiceCreator? services, String workspaceId) async =>
    services != null && await services.chargesVat(workspaceId) ? await services.vatChoices(workspaceId) : const [];
