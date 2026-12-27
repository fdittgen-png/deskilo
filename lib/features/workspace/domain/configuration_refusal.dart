// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a configuration applied to this business left out, and why. The server names each part or row it left out
// (`refused`: entity, code, and the name, the field or the two currencies); a person reads one group per reason, with
// the names.

/// Why a part or a row was left out.
enum ConfigurationRefusalCode {
  /// This business has its own row of this name, and it stays.
  clash('clash'),

  /// A value was changed here and in the configuration; what stands here stays.
  changedHere('changed_here'),

  /// This business said it itself, and keeps it.
  keptHere('kept_here'),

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

  /// A code of a newer server: told in one general sentence.
  other('');

  const ConfigurationRefusalCode(this.wire);

  /// The code the server sends.
  final String wire;

  /// [wire] as this app reads it; one it does not know is [other], so nothing the server left out is lost.
  static ConfigurationRefusalCode parse(Object? wire) =>
      values.firstWhere((c) => c != other && c.wire == wire, orElse: () => other);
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
  });

  final String entity;
  final ConfigurationRefusalCode code;
  final String source;
  final String target;
  final String name;
  final String field;

  /// Whether it says which two currencies or countries differ, which has a sentence of its own.
  bool get statesBothSides => source.isNotEmpty && target.isNotEmpty;

  /// The `refused` list of an import's or a template apply's answer; an answer without one refused nothing.
  static List<ConfigurationRefusal> listFrom(Object? result) => [
    if (result is Map && result['refused'] is List)
      for (final e in result['refused'] as List)
        if (e is Map)
          ConfigurationRefusal(
            entity: '${e['entity'] ?? ''}',
            code: ConfigurationRefusalCode.parse(e['code']),
            source: '${e['source'] ?? ''}',
            target: '${e['target'] ?? ''}',
            name: '${e['name'] ?? ''}',
            field: '${e['field'] ?? ''}',
          ),
  ];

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
      other.field == field;

  @override
  int get hashCode => Object.hash(entity, code, source, target, name, field);

  @override
  String toString() => 'ConfigurationRefusal($entity, ${code.name}, $source → $target, $name, $field)';
}
