// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a configuration applied to this business left out, and why. The server names each part or row it left out
// (`refused`: entity, code, and the name, the field or the two currencies); a person reads one group per reason, with
// the names.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// Why a part or a row was left out.
enum ConfigurationRefusalCode {
  /// This business has its own row of this name, and it stays.
  clash('clash'),

  /// A value was changed here and in the configuration; what stands here stays.
  changedHere('changed_here'),

  /// This business said it itself, and keeps it.
  keptHere('kept_here'),

  /// Numbers were issued here with more of the date than the configuration has: one could come twice.
  numberDate('number_date'),

  /// The number series would start again more often than it shows its date: a number could come twice.
  numberPair('number_pair'),

  /// This installation does not know it.
  unknownHere('unknown_here'),

  /// The configuration counts in another currency: its amounts stay out.
  currency('currency'),

  /// The configuration comes from another country: its tax rates stay out.
  country('country'),

  /// The configuration states no price.
  price('price'),

  /// This business has no such tax rate.
  vatRate('vat_rate'),

  /// What the row refers to did not arrive.
  unlinked('unlinked'),

  /// This business does not use the function the part belongs to.
  feature('feature'),

  /// The person may not change it.
  permission('permission'),

  /// The value does not fit here.
  value('value'),

  /// A configuration does not carry it.
  notCarried('not_carried'),

  /// It arrives once a second person has agreed.
  waits('waits'),

  /// The app knows no public holidays for this country.
  holidays('holidays'),

  /// The closing days are those of another country.
  holidaysElsewhere('holidays_elsewhere'),

  /// A code of a newer server: told in one general sentence.
  unknown('');

  const ConfigurationRefusalCode(this.wire);

  /// The code the server sends.
  final String wire;

  /// [wire] as this app reads it; one it does not know is [unknown], so nothing the server left out is lost.
  static ConfigurationRefusalCode parse(String? wire) =>
      values.firstWhere((c) => c != unknown && c.wire == wire, orElse: () => unknown);
}

/// One part or row the import left out: [source] is the configuration's currency or country and [target] this
/// business's, both empty where the server names a row; [name] is the row and [field] the detail of it.
class ConfigurationRefusal {
  const ConfigurationRefusal({
    required this.entity,
    required this.code,
    this.source = '',
    this.target = '',
    this.name = '',
    this.field = '',
    this.group = '',
  });

  final String entity;
  final ConfigurationRefusalCode code;
  final String source;
  final String target;
  final String name;
  final String field;

  /// The part of a saved configuration a person ticks that it belongs to, as the preview names it; empty elsewhere.
  final String group;

  /// Whether it only waits for something said here, such as a price, a yes or the closing days: nothing went wrong then.
  bool get isToDo => switch (code) {
    ConfigurationRefusalCode.price ||
    ConfigurationRefusalCode.waits ||
    ConfigurationRefusalCode.holidays ||
    ConfigurationRefusalCode.holidaysElsewhere => true,
    _ => false,
  };

  /// Whether it says which two currencies or countries differ, which has a sentence of its own.
  bool get statesBothSides => source.isNotEmpty && target.isNotEmpty;

  /// One entry of the server's list.
  factory ConfigurationRefusal._fromJson(Map<Object?, Object?> json) {
    final r = JsonReader.of(json, context: 'configuration_refusal');
    return ConfigurationRefusal(
      entity: r.stringOr('entity'),
      code: ConfigurationRefusalCode.parse(r.stringOrNull('code')),
      source: r.stringOr('source'),
      target: r.stringOr('target'),
      name: r.stringOr('name'),
      field: r.stringOr('field'),
      group: r.stringOr('group'),
    );
  }

  /// The `refused` list of an import's or a template apply's answer; an answer without one refused nothing.
  static List<ConfigurationRefusal> listFrom(Object? result) => [
    if (result is Map)
      for (final e in JsonReader.of(result, context: 'configuration_refusals').list('refused'))
        if (e is Map) ConfigurationRefusal._fromJson(e),
  ];

  /// What [item] of a preview says of a row of the part [entity] that does not simply arrive: once for the row, or once
  /// for each detail that stays out. Nothing where the row arrives as it is.
  static List<ConfigurationRefusal> ofItem(String entity, Map<Object?, Object?> item) {
    final r = JsonReader.of(item, context: 'configuration_item');
    final reason = r.stringOrNull('reason') ?? '';
    if (reason.isEmpty) return const [];
    final fields = [for (final f in r.list('fields')) '$f'];
    return [
      for (final field in fields.isEmpty ? const [''] : fields)
        ConfigurationRefusal(
          entity: entity,
          code: ConfigurationRefusalCode.parse(reason),
          name: r.stringOr('key'),
          field: field,
        ),
    ];
  }

  /// [all] by reason, in the order the reasons first appear.
  static Map<ConfigurationRefusalCode, List<ConfigurationRefusal>> byReason(List<ConfigurationRefusal> all) {
    final out = <ConfigurationRefusalCode, List<ConfigurationRefusal>>{};
    for (final r in all) {
      (out[r.code] ??= []).add(r);
    }
    return out;
  }

  @override
  bool operator ==(Object other) =>
      other is ConfigurationRefusal &&
      other.entity == entity &&
      other.code == code &&
      other.source == source &&
      other.target == target &&
      other.name == name &&
      other.field == field &&
      other.group == group;

  @override
  int get hashCode => Object.hash(entity, code, source, target, name, field, group);

  @override
  String toString() => 'ConfigurationRefusal($entity, ${code.name}, $source → $target, $name, $field)';
}
