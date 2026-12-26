// SPDX-License-Identifier: AGPL-3.0-or-later
/// What one file brings from another system. The names and the columns are the server's own.
enum TakeOnKind {
  /// Customers, by the number they had in the old system.
  customers([
    'key', 'company', 'courtesy', 'first_name', 'last_name', 'vat_id', 'legal_id', 'email', //
    'phone', 'street', 'postal_code', 'city', 'subdivision', 'country_code', 'capacity',
  ]),

  /// Suppliers, by the number they had in the old system.
  suppliers([
    'key', 'name', 'vat_id', 'number', 'contact', 'street', 'postal_code', 'city', 'subdivision', 'country_code', //
  ]),

  /// Items, by the number they had in the old system.
  items(['key', 'name', 'unit', 'price', 'vat_rate', 'barcode', 'home_place']),

  /// What stands on the shelves on the first day: a line names its item by the number the items' file gave it.
  stock(['item', 'place', 'quantity', 'unit', 'unit_cost', 'lot']);

  const TakeOnKind(this.columns);

  /// The columns a file of this kind may have, by their machine names. The first one is the [keyColumn].
  final List<String> columns;

  /// The name the server knows the kind by.
  String get wire => name;

  /// The column no file of this kind can be without.
  String get keyColumn => columns.first;

  /// The columns that hold a number.
  static const numbers = {'price', 'vat_rate', 'quantity', 'unit_cost'};

  /// The columns that keep what is typed, a zero in front or a plus among it. A template says so of them.
  static const texts = {
    'key', 'item', 'postal_code', 'phone', 'barcode', 'vat_id', 'legal_id', 'number', 'lot', 'place', 'home_place', //
  };

  /// The column of a file of refused lines that names the row in the person's own table.
  static const refusedRow = 'refused_row';

  /// The column of a file of refused lines that says why.
  static const refusedReason = 'refused_reason';

  /// The columns the app adds to a file of refused lines. They are for the person: a file that is brought again is read
  /// without them.
  static const passedOver = [refusedRow, refusedReason];

  /// The one number that is a percentage.
  static const percentage = 'vat_rate';
}
