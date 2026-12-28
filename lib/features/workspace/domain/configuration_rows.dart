// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A stored configuration read row by row, with its names in one language. The same rule as the server's: a name or a label
// its words hold is put in them, codes and settings are never looked at. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// The tables of a configuration that hold what a business offers, by what they hold.
enum ConfigurationTable {
  rooms('session_rooms'),
  activities('service_categories'),
  units('workspace_units'),
  groups('item_groups'),
  services('services'),
  packages('item_units'),
  passes('session_entitlement_products');

  const ConfigurationTable(this.wire);

  final String wire;
}

/// How often the quota of a pass begins anew.
enum QuotaPeriod {
  week,
  month,

  /// A period of a newer server: nothing is said about it.
  unknown;

  static QuotaPeriod fromWire(String? raw) => values.asNameMap()[raw] ?? unknown;
}

/// One row of a configuration, each value by what it means; a value the row does not state is null.
class ConfigurationRow {
  ConfigurationRow(this.stored) : _read = JsonReader.of(stored, context: 'configuration_row');

  /// The row as it is stored.
  final Map<String, Object?> stored;
  final JsonReader _read;

  /// What the other rows of the configuration refer to it by.
  String get key => _read.string('row_key');

  /// The same, null where the reader was not told it.
  String? get keyOrNull => _read.stringOrNull('row_key');

  /// Whether a person knows it by a name.
  bool get named => (_read.stringOrNull('name') ?? _read.stringOrNull('label')) != null;

  /// Whether the configuration states its price.
  bool get priced => _read.intOrNull('price_cents') != null || _read.intOrNull('price_minor') != null;

  /// The date of a closing day, and what the day is called.
  String? get day => _read.stringOrNull('day');
  String get reason => _read.stringOr('reason');

  /// What a person calls it.
  String get name => _read.stringOrNull('name') ?? _read.string('label');
  String get code => _read.string('code');
  int? get sortOrder => _read.intOrNull('sort_order');

  /// The keys of the class rooms an activity is held in.
  List<String> get rooms => _keys('rooms');

  /// The keys of the activities a pass is good for.
  List<String> get activities => _keys('activities');

  /// The keys of the activity and of the item group a service belongs to.
  String? get activity => _read.stringOrNull('activity');
  String? get group => _read.stringOrNull('group');

  int? get capacity => _read.intOrNull('capacity');

  /// How many people usually come to it: the places of a class.
  int? get usualCapacity => _read.intOrNull('usual_capacity');

  /// How it is offered: `class`, `course`, `appointment`; null for what is simply sold.
  String? get offeredAs => _read.stringOrNull('offered_as');

  /// Whether nobody comes to a room for it.
  bool get online => _read.stringOrNull('delivery') == 'online';
  int? get durationMinutes => _read.intOrNull('duration_minutes');
  String? get supplyClass => _read.stringOrNull('supply_class');

  /// Whether it is kept in stock, and may be sold and bought where it does not say otherwise.
  bool get stockable => _read.raw('stockable') == true;
  bool get sellable => _read.raw('sellable') != false;
  bool get purchasable => _read.raw('purchasable') != false;
  String get inventoryUnit => _read.string('inventory_unit');

  /// The key of the item a package holds, its unit, and whether it is bought and sold in it.
  String? get item => _read.stringOrNull('item');
  String get unit => _read.string('unit');
  bool get boughtIn => _read.raw('default_purchase') == true;
  bool get soldIn => _read.raw('default_sale') == true;

  String? get dimension => _read.stringOrNull('dimension');
  int get factorNum => _read.integer('factor_num');
  int get factorDen => _read.integer('factor_den');

  String get kind => _read.stringOr('kind');
  int? get sessions => _read.intOrNull('sessions');
  int? get validityDays => _read.intOrNull('validity_days');
  int? get quota => _read.intOrNull('quota');
  String? get quotaPeriod => _read.stringOrNull('quota_period');

  /// The same period, null where none is stated.
  QuotaPeriod? get quotaPer => quotaPeriod == null ? null : QuotaPeriod.fromWire(quotaPeriod);

  List<String> _keys(String column) => [for (final key in _read.list(column)) '$key'];
}

final _rowReference = RegExp(r'^r[0-9a-f]{32}$');

/// Whether [value] is the key of a row, or a list of such keys: what ties the rows of a configuration together and what
/// no person knows a row by.
bool isRowReference(Object? value) => switch (value) {
  final String key => _rowReference.hasMatch(key),
  final List<Object?> keys => keys.any((k) => k is String && _rowReference.hasMatch(k)),
  _ => false,
};

/// The rows of a stored configuration by table.
Map<String, List<Map<String, Object?>>> configurationTables(Map<String, Object?> configuration) => {
  if (JsonReader.orEmpty(configuration).raw('tables') case final Map<Object?, Object?> tables)
    for (final MapEntry(:key, :value) in tables.entries)
      '$key': [
        for (final row in value! as List<Object?>) (row! as Map<Object?, Object?>).cast<String, Object?>(),
      ],
};

/// One stored configuration, read in one language.
class StoredConfiguration {
  /// The configuration [_row] with the id [id] in [_language], in English where it has no words in it.
  StoredConfiguration(this.id, this._row, this._language)
    : _words = {
        for (final MapEntry(:key, :value) in JsonReader.orEmpty(JsonReader.orEmpty(_row).raw('words')).json.entries)
          key: (value! as Map<Object?, Object?>).cast<String, String>(),
      };

  final String id;
  final Map<String, Object?> _row;

  /// Each English text with the same one by language.
  final Map<String, Map<String, String>> _words;
  final String _language;

  /// Its name in the language.
  String get name => _said(JsonReader.orEmpty(_row).stringOr('name'));

  /// The parts it is made of, by their name on the wire.
  List<String> get entities => [for (final e in JsonReader.orEmpty(_row).list('entities')) '$e'];

  /// What it sets up, its names in the language.
  Map<String, Object?> get configuration => _inWords(JsonReader.orEmpty(_row).raw('configuration'))! as Map<String, Object?>;

  /// All its rows by table, their names in the language.
  Map<String, List<Map<String, Object?>>> get tables => configurationTables(configuration);

  /// The rows of [table], none where it has no such table.
  List<ConfigurationRow> rows(ConfigurationTable table) => [
    for (final row in tables[table.wire] ?? const <Map<String, Object?>>[])
      ConfigurationRow(row),
  ];

  /// Whether [held], a name in the business, is the row this configuration calls [name], in whichever language it was
  /// written: what was applied in one language is not made again in another.
  bool sameName(String held, String name) =>
      held == name ||
      _words.entries.any((w) => w.value[_language] == name && (w.key == held || w.value.values.contains(held)));

  String _said(String text) => _words[text]?[_language] ?? text;

  Object? _inWords(Object? data) => switch (data) {
    final List<Object?> all => [for (final one in all) _inWords(one)],
    final Map<String, Object?> all => {
      for (final MapEntry(:key, :value) in all.entries)
        key: (key == 'name' || key == 'label') && value is String ? _said(value) : _inWords(value),
    },
    _ => data,
  };
}
