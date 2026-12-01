// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1655, #4396 -- the server's field registry IS the Dart one.
//
// `inspect_workspace_template` reads `public.template_field_registry()` for every disposition it reports, and the client
// shows the Dart registry. Since 1046 the registry is ROWS (`template_field_entries`), read by a
// `template_field_registry()` that is never restated. A migration that adds, changes or removes a field carries the rows
// of that one change between the markers `dart run tool/build_template_field_registry_sql.dart` writes; this test
// accumulates every block in migration order and requires the Dart registry, naming the field that drifted.
import 'dart:convert';

import 'package:deskilo/features/workspace/domain/template_field_registry_sql.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The migration that makes the registry rows: from it on, nothing restates the function.
const _rowsFrom = '1046';

/// What differs between the Dart registry and [stored], by field.
List<String> registryDrift(Map<String, String> stored) {
  final expected = templateFieldRegistryRows();
  return [
    for (final MapEntry(:key, :value) in expected.entries)
      if (!stored.containsKey(key))
        '$key: missing'
      else if (stored[key] != value)
        '$key: stored ${stored[key]}, expected $value',
    for (final key in stored.keys)
      if (!expected.containsKey(key)) '$key: in SQL, no longer in the Dart registry',
  ];
}

Map<String, String> _migrations() => {
  for (final f in sqlFiles('supabase/migrations')) f.uri.pathSegments.last.substring(0, 4): f.readAsStringSync(),
};

Map<String, String> _stored() {
  final sources = _migrations();
  return accumulatedTemplateFieldRegistry([for (final k in sources.keys.toList()..sort()) sources[k]!]);
}

void main() {
  test('the rows the migrations accumulate equal the Dart registry', () {
    final drift = registryDrift(_stored());
    expect(drift, isEmpty,
        reason: 'the migrations carry a field registry that is not the Dart one:\n  ${drift.join('\n  ')}\n\n'
            'Put the output of\n  dart run tool/build_template_field_registry_sql.dart\ninto the migration that changes the field.');
  });

  test('the generator writes exactly what is missing, and nothing when nothing is', () {
    final stored = _stored();
    expect(templateFieldRowsSql(stored), isNull);
    final first = stored.keys.first;
    final fewer = {...stored}
      ..remove(first)
      ..['ghost[].field'] = jsonEncode({'id': 'ghost[].field', 'entity': 'ghost'});
    final block = templateFieldRowsSql(fewer)!;
    expect(block, contains("('$first', '"));
    expect(RegExp(r"^\('", multiLine: true).allMatches(block), hasLength(1), reason: 'only the missing row');
    expect(block, contains("delete from public.template_field_entries where field_id = 'ghost[].field';"));
    // the block it writes is read back as the Dart registry
    final sources = _migrations();
    expect(registryDrift(accumulatedTemplateFieldRegistry([for (final k in sources.keys.toList()..sort()) sources[k]!, block])),
        isEmpty);
  });

  test('a quote in a record survives the round trip', () {
    final quoted = templateFieldRegistryRows().entries.firstWhere((e) => e.value.contains("'"));
    final block = templateFieldRowsSql({...templateFieldRegistryRows()}..remove(quoted.key))!;
    expect(block, contains("''"), reason: 'a quote is doubled in SQL');
    expect(accumulatedTemplateFieldRegistry([block])[quoted.key], quoted.value);
  });

  test('the registry is read in id order, as the generator always wrote it', () {
    final ids = templateFieldRegistryRows().keys.toList();
    final sorted = [...ids]..sort();
    expect(ids, sorted, reason: 'template_field_registry() orders its rows by id (C collation)');
  });

  test('no migration after $_rowsFrom restates template_field_registry(): a field is a row', () {
    final restated = [
      for (final MapEntry(:key, :value) in _migrations().entries)
        if (key.compareTo(_rowsFrom) > 0 &&
            RegExp(r'create\s+or\s+replace\s+function\s+public\.template_field_registry\s*\(', caseSensitive: false)
                .hasMatch(value))
          key,
    ];
    expect(restated, isEmpty, reason: 'insert the row between the template field markers instead ($_rowsFrom)');
  });

  group('the drift check can fail', () {
    test('a changed field is named', () {
      final stored = templateFieldRegistryRows();
      final key = stored.keys.first;
      expect(registryDrift({...stored, key: '{}'}), [startsWith('$key: stored {}')]);
    });

    test('a missing field and a field no longer in Dart are named', () {
      final stored = {...templateFieldRegistryRows()};
      final key = stored.keys.first;
      stored.remove(key);
      stored['ghost[].field'] = '{}';
      expect(registryDrift(stored), unorderedEquals(['$key: missing', 'ghost[].field: in SQL, no longer in the Dart registry']));
    });
  });
}
