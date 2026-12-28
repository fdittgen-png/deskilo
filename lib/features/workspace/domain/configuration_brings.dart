// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a configuration brings to a business, put together again from the single values its inspection answers: the rows of
// its tables, its opening hours, its closing days and the functions it switches on. Pure Dart; the words are the page's.
import 'configuration_rows.dart';
import 'template_inspection.dart';
import 'workspace_feature.dart';

/// How the page of a configuration groups what a business offers.
enum BroughtOffer { classes, courses, appointments, services, articles }

/// The opening days (1 is Monday) with the first and the last minute of the day; a part that is not stated is null.
typedef BroughtHours = ({List<int> days, int? start, int? end});

/// A day the business is closed on, as an ISO date, and what it is called.
typedef BroughtClosure = ({String day, String name});

/// What a configuration brings, read from the values of its inspection.
class ConfigurationBrings {
  ConfigurationBrings._(this._tables, this._settings);

  /// Reads [fields]; a value that is absent is not stated.
  factory ConfigurationBrings.of(List<TemplateFieldRecord> fields) {
    final tables = <String, Map<String, Map<String, Object?>>>{};
    final settings = <String, Object>{};
    for (final f in fields) {
      final value = f.value;
      if (value == null) continue;
      final at = _tableColumn.firstMatch(f.id);
      if (at == null) {
        settings[f.path] = value;
        continue;
      }
      final (table, column) = (at[1]!, at[2]!);
      // The name of a row can hold dots and brackets: only the column at the end is cut off.
      final row = f.path.substring(0, f.path.length - column.length - 1);
      ((tables[table] ??= {})[row] ??= {})[column] = value;
    }
    return ConfigurationBrings._({
      for (final MapEntry(key: table, value: rows) in tables.entries)
        table: [for (final row in rows.values) ConfigurationRow(row)],
    }, settings);
  }

  static final _tableColumn = RegExp(r'^tables\.(\w+)\[\]\.(\w+)$');

  /// The rows by the name of their table.
  final Map<String, List<ConfigurationRow>> _tables;

  /// Every value outside the tables, by its path.
  final Map<String, Object> _settings;

  /// The rows of [table] that a person knows by a name, in the order their author gave them.
  List<ConfigurationRow> rows(ConfigurationTable table) {
    final all = _all(table.wire).where((row) => row.named);
    // The values come sorted by name; passes state no order, so the smallest one stands first.
    int place((int, ConfigurationRow) r) => r.$2.sortOrder ?? r.$2.sessions ?? 0;
    final ordered = all.indexed.toList()
      ..sort((a, b) => place(a) != place(b) ? place(a) - place(b) : a.$1 - b.$1);
    return [for (final (_, row) in ordered) row];
  }

  Iterable<ConfigurationRow> _all(String table) => _tables[table] ?? const [];

  /// What the business offers, grouped by how it is offered; a group without a row is left out.
  Map<BroughtOffer, List<ConfigurationRow>> get offers {
    final all = rows(ConfigurationTable.services);
    return {
      for (final offer in BroughtOffer.values)
        if (all.where((row) => _offerOf(row) == offer).toList() case final held when held.isNotEmpty) offer: held,
    };
  }

  static BroughtOffer _offerOf(ConfigurationRow row) => switch (row.offeredAs) {
    'class' => BroughtOffer.classes,
    'course' => BroughtOffer.courses,
    'appointment' => BroughtOffer.appointments,
    _ => row.stockable ? BroughtOffer.articles : BroughtOffer.services,
  };

  /// The names of the rooms [service] is held in, by way of its activity.
  List<String> roomsOf(ConfigurationRow service) {
    final activity = _keyed(ConfigurationTable.activities, service.activity);
    return [
      for (final key in activity?.rooms ?? const <String>[]) ?_keyed(ConfigurationTable.rooms, key)?.name,
    ];
  }

  /// The name of the group [article] belongs to.
  String? groupOf(ConfigurationRow article) => _keyed(ConfigurationTable.groups, article.group)?.name;

  /// The names of the packages [article] is bought or sold in, as far as the configuration names them itself.
  List<String> packagesOf(ConfigurationRow article) {
    final units = {for (final unit in rows(ConfigurationTable.units)) unit.code: unit.name};
    return [
      for (final package in _all(ConfigurationTable.packages.wire))
        if (package.item != null && package.item == article.keyOrNull) ?units[package.unit],
    ];
  }

  ConfigurationRow? _keyed(ConfigurationTable table, String? key) =>
      key == null ? null : rows(table).where((r) => r.keyOrNull == key).firstOrNull;

  /// When the business is open; null where the configuration does not say.
  BroughtHours? get hours {
    final days = _settings['workspace.booking_rules.open_weekdays'];
    if (days is! List || days.isEmpty) return null;
    return (
      days: [for (final day in days) if (day is num) day.toInt()]..sort(),
      start: _number('workspace.booking_rules.work_start_minutes'),
      end: _number('workspace.booking_rules.work_end_minutes'),
    );
  }

  /// The closing days it names, by date.
  List<BroughtClosure> get closures => [
    for (final row in _all('closure_days'))
      if (row.day case final day?) (day: day, name: row.reason),
  ]..sort((a, b) => a.day.compareTo(b.day));

  /// For how many years it closes the business on the public holidays of its country; 0 for not at all.
  int get holidayYears => _number('holidays.years') ?? 0;

  /// The functions it switches on that a new business does not have by itself.
  int get functions {
    final usual = defaultFeatureFlagsForNewWorkspace();
    return usual.entries.where((f) => !f.value && _settings['workspace.feature_flags.${f.key}'] == true).length;
  }

  /// Whether what it offers has a price nowhere, so that the owner sets each one.
  bool get leavesPrices {
    final priced = [ConfigurationTable.services, ConfigurationTable.passes].expand(rows);
    return priced.isNotEmpty && !priced.any((row) => row.priced);
  }

  int? _number(String path) => switch (_settings[path]) {
    final num n => n.toInt(),
    _ => null,
  };
}
