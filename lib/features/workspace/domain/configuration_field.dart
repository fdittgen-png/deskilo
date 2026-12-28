// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fields and tables of a saved configuration as the server names them, decoded once for their words.
import 'deployment.dart';

/// A field of a configuration row that has a word of its own on the pages.
enum ConfigurationField {
  name(['name', 'label', 'code']),
  description(['description']),
  price(['price', 'price_cents', 'price_minor']),
  vatRate(['vat_rate']),
  duration(['duration_minutes']),
  places(['capacity', 'usual_capacity', 'session_max_places']),
  activity(['activity', 'activities']),
  service(['service']),
  rooms(['rooms']),
  sessions(['sessions']),
  covers(['covers']),
  tags(['tags']),

  /// A field this app has no word for: told as another detail.
  unknown([]);

  const ConfigurationField(this.wires);

  /// The names the server uses for it, one per table.
  final List<String> wires;

  /// [wire] as this app reads it; one it does not name is [unknown].
  static ConfigurationField fromWire(String wire) =>
      values.firstWhere((f) => f.wires.contains(wire), orElse: () => unknown);
}

/// Where a text stands that a save was refused for: the [part] whose rows hold it, or null for the name, the
/// description and the tags of the configuration itself.
typedef ConfigurationTextPlace = ({DeploymentEntity? part, ConfigurationField field});

/// The part of a configuration each of its tables belongs to; the configuration itself has none.
const _partOfTable = <String, DeploymentEntity?>{
  'template': null,
  'workspace_units': DeploymentEntity.units,
  'session_rooms': DeploymentEntity.classRooms,
  'service_categories': DeploymentEntity.activities,
  'services': DeploymentEntity.services,
  'session_entitlement_products': DeploymentEntity.passes,
};

/// The place the server names as "table.field"; null when it names none this app can point to.
ConfigurationTextPlace? configurationTextPlace(String wire) {
  final names = wire.split('.');
  if (names.length != 2 || !_partOfTable.containsKey(names.first)) return null;
  return (part: _partOfTable[names.first], field: ConfigurationField.fromWire(names.last));
}

/// Why the server refused to save a configuration.
enum ConfigurationSaveRefusal {
  /// A text names a person or holds an address, a number or an account.
  namesAPerson('names_a_person'),

  /// Any other reason: the general words stand.
  unknown('');

  const ConfigurationSaveRefusal(this.wire);

  /// The reason the server sends.
  final String wire;

  /// [raw] as this app reads it; one it does not know is [unknown].
  static ConfigurationSaveRefusal fromWire(String? raw) =>
      values.firstWhere((r) => r != unknown && r.wire == raw, orElse: () => unknown);
}
