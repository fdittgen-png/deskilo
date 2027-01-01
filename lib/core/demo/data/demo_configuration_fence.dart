// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4028 — the Demo's copy of the server's fence (0779,
// `configuration_source_fence`): a configuration that states another
// currency than the business's leaves its priced entities out and the
// business keeps its validation threshold; one that states another
// country leaves its tax rates out. The Demo has no server, so its
// in-memory import applies the same rule and answers the same refusals.

import 'package:deskilo/features/workspace/domain/configuration_field.dart';
import 'package:deskilo/features/workspace/domain/configuration_refusal.dart';
import 'package:deskilo/features/workspace/domain/workspace_import.dart';
import 'package:deskilo/features/workspace/domain/workspace_xml.dart';
import 'package:meta/meta.dart' show visibleForTesting;

/// The priced entities (those that require `vat` in `deployable_entities`)
/// and what each carries: its tables and its business-level keys.
const Map<String, ({List<String> tables, List<String> keys})> _priced = {
  'tariffs': (
    tables: ['fee_bands'],
    keys: ['subscription_levels', 'billing_rules'],
  ),
  'services': (tables: ['services', 'item_units'], keys: []),
  'packages': (tables: ['packages'], keys: []),
  'accessories': (tables: ['accessories'], keys: []),
  'credit_products': (tables: ['credit_products'], keys: []),
  'passes': (tables: ['session_entitlement_products'], keys: []),
  'item_groups': (tables: ['item_groups'], keys: []),
  'item_variants': (tables: ['item_dimensions', 'item_dimension_values', 'item_variants'], keys: []),
  'charge_codes': (tables: ['charge_codes'], keys: []),
  'guest_passes': (tables: ['guest_pass_offers'], keys: []),
  'price_rules': (tables: ['price_rule_lines', 'price_rule_fallbacks'], keys: []),
  'space_rental': (tables: ['space_rental_fees'], keys: []),
};
const _vat = (tables: ['vat_rates'], keys: ['subscription_vat_rate']);

bool _holds(Object? v) =>
    v != null &&
    v != '' &&
    !(v is List && v.isEmpty) &&
    !(v is Map && v.isEmpty);

/// Whether [rows] carry the key of a configuration row: such rows arrive without their amounts, one by one, where the
/// others are left out with their table.
bool _keyed(Object? rows) =>
    rows is List && rows.isNotEmpty && rows.every((r) => r is Map && '${r['row_key'] ?? ''}'.isNotEmpty);

/// The keyed [rows] of [entity] without their amounts, and one refusal for each, as the server names them.
({List<Object?> rows, List<ConfigurationRefusal> refused}) _withoutAmounts(String entity, List<Object?> rows) => (
  rows: [
    for (final r in rows.whereType<Map<Object?, Object?>>())
      <String, Object?>{
        for (final MapEntry(:key, :value) in r.entries)
          if (!const {'price_cents', 'price_minor', 'offer_fees_cents', 'currency'}.contains(key)) '$key': value,
        'active': false,
      },
  ],
  refused: [
    for (final r in rows.whereType<Map<Object?, Object?>>())
      ConfigurationRefusal(
        entity: entity,
        code: ConfigurationRefusalCode.currency,
        name: '${r['name'] ?? ''}',
        field: 'price',
      ),
  ],
);

/// Takes the tax rates of another country off what was sold at them in [tables]: the things arrive, each is named.
List<ConfigurationRefusal> _withoutRates(Map<String, Object?> tables) {
  final refused = <ConfigurationRefusal>[];
  for (final entity in const ['packages', 'credit_products', 'accessories', 'services']) {
    final rows = tables[entity];
    if (rows is! List) continue;
    final kept = <Object?>[];
    for (final r in rows) {
      if (r is! Map || !_holds(r['vat_rate'])) {
        kept.add(r);
        continue;
      }
      kept.add(Map<String, Object?>.of(r.cast<String, Object?>())..remove('vat_rate'));
      refused.add(
        ConfigurationRefusal(
          entity: entity,
          code: ConfigurationRefusalCode.vatRate,
          name: '${r['name'] ?? ''}',
          field: 'vat_rate',
        ),
      );
    }
    tables[entity] = kept;
  }
  return refused;
}

/// Takes the amounts off the rules of approval in [tables], and says whether one had any.
bool _withoutThresholds(Map<String, Object?> tables) {
  final policies = tables['validation_policies'];
  if (policies is! List || !policies.any((p) => p is Map && p.containsKey('min_amount_cents'))) return false;
  tables['validation_policies'] = [
    for (final p in policies)
      if (p is Map) (Map<String, Object?>.of(p.cast<String, Object?>())..remove('min_amount_cents')) else p,
  ];
  return true;
}

/// [configuration] as a business counting in [currency] in [country]
/// takes it, and what it left out. A configuration that states neither
/// is taken whole.
@visibleForTesting
({Map<String, Object?> configuration, List<ConfigurationRefusal> refused})
fenceDemoConfiguration(
  Map<String, Object?> configuration, {
  required String currency,
  required String country,
}) {
  final ws = Map<String, Object?>.of(
    (configuration['workspace'] as Map?)?.cast<String, Object?>() ?? const {},
  );
  final tables = Map<String, Object?>.of(
    (configuration['tables'] as Map?)?.cast<String, Object?>() ?? const {},
  );
  String? stated(String key) {
    final v = '${ws[key] ?? ''}'.trim().toUpperCase();
    return v.isEmpty ? null : v;
  }

  final sourceCurrency = stated('currency_code');
  final sourceCountry = stated('country_code');
  final otherCurrency =
      sourceCurrency != null && sourceCurrency != currency.toUpperCase();
  final otherCountry =
      sourceCountry != null && sourceCountry != country.toUpperCase();
  final refused = <ConfigurationRefusal>[];
  final rowsRefused = <ConfigurationRefusal>[];

  bool leaveOut(({List<String> tables, List<String> keys}) entity) {
    var held = false;
    for (final t in entity.tables) {
      held = _holds(tables.remove(t)) || held;
    }
    for (final k in entity.keys) {
      held = _holds(ws.remove(k)) || held;
    }
    return held;
  }

  if (otherCurrency) {
    for (final MapEntry(:key, :value) in _priced.entries) {
      final table = value.tables.first;
      if (tables[table] case final List<Object?> rows when _keyed(rows)) {
        final kept = _withoutAmounts(key, rows);
        tables[table] = kept.rows;
        rowsRefused.addAll(kept.refused);
        continue;
      }
      if (leaveOut(value)) {
        refused.add(
          ConfigurationRefusal(
            entity: key,
            code: ConfigurationRefusalCode.currency,
            source: sourceCurrency,
            target: currency.toUpperCase(),
          ),
        );
      }
    }
  }
  if (otherCountry && leaveOut(_vat)) {
    refused.add(
      ConfigurationRefusal(
        entity: 'vat',
        code: ConfigurationRefusalCode.country,
        source: sourceCountry,
        target: country.toUpperCase(),
      ),
    );
  }
  if (otherCountry) rowsRefused.addAll(_withoutRates(tables));
  // a day on which another country is closed is none here
  if (otherCountry && _holds(tables.remove('closure_days'))) {
    refused.add(
      ConfigurationRefusal(
        entity: 'closure_days',
        code: ConfigurationRefusalCode.holidaysElsewhere,
        source: sourceCountry,
        target: country.toUpperCase(),
      ),
    );
  }
  if (otherCurrency && _withoutThresholds(tables)) {
    refused.add(
      ConfigurationRefusal(
        entity: 'validation_rules',
        code: ConfigurationRefusalCode.currency,
        source: sourceCurrency,
        target: currency.toUpperCase(),
      ),
    );
  }
  ws
    ..remove('currency_code')
    ..remove('country_code');
  return (
    configuration: {...configuration, 'workspace': ws, 'tables': tables},
    refused: [...refused, ...rowsRefused],
  );
}

/// The name a person tells [row] by.
String _nameOf(Map<Object?, Object?> row) => '${row['name'] ?? row['label'] ?? row['code'] ?? ''}'.trim();

/// [configuration] without the rows whose name another row has already, in the file or in [here], which stays; and
/// one refusal for each, as the server names them. A row is told by its key, so the same row again is no clash.
@visibleForTesting
({Map<String, Object?> configuration, List<ConfigurationRefusal> refused}) withoutDemoClashes(
  Map<String, Object?> configuration,
  Map<String, Object?> here,
) {
  final refused = <ConfigurationRefusal>[];
  final (arriving, standing) = (configuration['tables'], here['tables']);
  if (arriving is! Map) return (configuration: configuration, refused: refused);
  List<Object?> kept(String table, List<Object?> rows) {
    final keyOf = <String, String>{
      if (standing is Map)
        if (standing[table] case final List<Object?> own)
          for (final r in own.whereType<Map<Object?, Object?>>()) _nameOf(r).toLowerCase(): '${r['row_key'] ?? ''}',
    };
    final out = <Object?>[];
    for (final r in rows.whereType<Map<Object?, Object?>>()) {
      final (name, key) = (_nameOf(r), '${r['row_key']}');
      if (name.isEmpty || keyOf.putIfAbsent(name.toLowerCase(), () => key) == key) {
        out.add(r);
      } else {
        refused.add(ConfigurationRefusal(
          entity: partOfConfigurationTable(table)?.wire ?? table,
          code: ConfigurationRefusalCode.clash,
          name: name,
        ));
      }
    }
    return out;
  }

  final tables = <String, Object?>{
    for (final MapEntry(:key, :value) in arriving.entries)
      '$key': _keyed(value) ? kept('$key', value as List<Object?>) : value,
  };
  return (configuration: {...configuration, 'tables': tables}, refused: refused);
}

/// #1373 — the configuration import and export, in memory.
///
/// Demo has no server to import into, so this keeps the tree the session
/// exported and hands it back: enough for the journey that shows what an
/// export looks like, and nothing that could reach a project.
class InMemoryWorkspaceImport implements WorkspaceImportRepository {
  InMemoryWorkspaceImport({this.placeOf});

  /// #4028 — the currency and country of a Demo business: its export
  /// states them, and an import into another one is fenced as the
  /// server fences it (0779).
  final ({String currency, String country})? Function(String workspaceId)? placeOf;

  final Map<String, Map<String, Object?>> configurations = {};
  final List<String> importedPlans = [];

  @override
  Future<void> importFloorPlan(String workspaceId, WorkspaceXmlData data) async {
    importedPlans.add(workspaceId);
  }

  @override
  Future<Map<String, Object?>> exportConfiguration(String workspaceId) async {
    final tree = configurations[workspaceId] ?? const <String, Object?>{};
    final place = placeOf?.call(workspaceId);
    if (place == null) return tree;
    return {
      ...tree,
      'workspace': {
        ...?(tree['workspace'] as Map?)?.cast<String, Object?>(),
        'currency_code': place.currency,
        'country_code': place.country,
      },
    };
  }

  @override
  Future<List<ConfigurationRefusal>> importConfiguration(
      String workspaceId, Map<String, Object?> configuration) async {
    final taken = _taken(workspaceId, configuration);
    // A part that arrives alone changes that part only, as on the server.
    final standing = configurations[workspaceId];
    final (own, arrived) = (standing?['tables'], taken.configuration['tables']);
    configurations[workspaceId] = {
      ...?standing,
      ...taken.configuration,
      if (own is Map || arrived is Map)
        'tables': {
          if (own is Map) ...own.cast<String, Object?>(),
          if (arrived is Map) ...arrived.cast<String, Object?>(),
        },
    }..remove('plan_follows');
    return taken.refused;
  }

  @override
  Future<List<ConfigurationRefusal>> previewConfiguration(
          String workspaceId, Map<String, Object?> configuration) async =>
      _taken(workspaceId, configuration).refused;

  /// What the business [workspaceId] takes of [configuration], and what stays out: the preview and the import say the
  /// same because both ask here.
  ({Map<String, Object?> configuration, List<ConfigurationRefusal> refused}) _taken(
      String workspaceId, Map<String, Object?> configuration) {
    final clashes = withoutDemoClashes(configuration, configurations[workspaceId] ?? const {});
    final place = placeOf?.call(workspaceId);
    if (place == null) return clashes;
    final fenced = fenceDemoConfiguration(clashes.configuration, currency: place.currency, country: place.country);
    return (configuration: fenced.configuration, refused: [...clashes.refused, ...fenced.refused]);
  }
}
