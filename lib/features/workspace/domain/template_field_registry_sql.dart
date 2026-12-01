// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:meta/meta.dart';

import 'template_field_registry.dart';

/// #1655 — the field registry as the database reads it.
///
/// `inspect_workspace_template` walks a template's payload and needs, per
/// field, the same disposition the client shows: portability, what an
/// absent value means, bounds, natural key, dependencies, bindings, the
/// process. A second hand-typed copy in SQL would drift the first time a
/// field was added, so `public.template_field_registry()` is GENERATED
/// from [templateFieldRegistry] — `dart run
/// tool/build_template_field_registry_sql.dart` — and
/// `template_field_registry_sql_test` requires the latest migration
/// defining it to carry exactly this text.
///
/// One record per line, keys in a fixed order, empty lists and nulls
/// left out: the literal is diffable by a person, and its md5 is the
/// registry revision the inspection reports.
@visibleForTesting
String templateFieldRegistryJson() => '[\n${[for (final r in _templateFieldRecords()) '    ${jsonEncode(r)}'].join(',\n')}\n  ]';

/// The registry's records, in its order (by id), each in the shape the database answers.
List<Map<String, Object?>> _templateFieldRecords() => [
  for (final s in templateFieldRegistry())
    {
      'id': s.id,
      'entity': s.entity,
      'type': s.type.name,
      'portability': _snake(s.portability.name),
      'absent': _snake(s.absent.name),
      if (s.naturalKey != null) 'key': s.naturalKey,
      if (s.values.isNotEmpty) 'values': s.values,
      if (s.min != null) 'min': s.min,
      if (s.max != null) 'max': s.max,
      if (s.dependsOn.isNotEmpty) 'depends_on': s.dependsOn,
      if (s.bindings.isNotEmpty) 'bindings': s.bindings,
      if (s.reason != null) 'reason': s.reason,
      'process': templateFieldProcess(s),
    },
];

String _snake(String camel) => camel.replaceAllMapped(
    RegExp('[A-Z]'), (m) => '_${m.group(0)!.toLowerCase()}');

/// #4396 -- the registry is ROWS (`public.template_field_entries`, one per field: its id and its record), read by
/// `template_field_registry()` in id order; the function is never restated to change content. A migration that adds,
/// changes or removes a field carries the rows of that one change between these markers, written by
/// `dart run tool/build_template_field_registry_sql.dart`; the lint reads every such block, in migration order, and
/// requires the rows they accumulate to be the Dart registry's.
@visibleForTesting
const templateFieldRowsBegin = '-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)';
@visibleForTesting
const templateFieldRowsEnd = '-- END TEMPLATE FIELD ROWS';

/// One row of a block: `('<id>', '<record as json>')`, a quote doubled inside either.
final _rowPattern = RegExp(r"^\('((?:[^']|'')+)', '((?:[^']|'')*)'\)[,;]?$", multiLine: true);
final _deletePattern = RegExp(r"^delete from public\.template_field_entries where field_id = '((?:[^']|'')+)';$", multiLine: true);

String _unquote(String s) => s.replaceAll("''", "'");
String _quote(String s) => s.replaceAll("'", "''");

/// The marked blocks of a migration [source].
Iterable<String> _blocksOf(String source) sync* {
  var from = 0;
  while (true) {
    final begin = source.indexOf(templateFieldRowsBegin, from);
    if (begin < 0) return;
    final end = source.indexOf(templateFieldRowsEnd, begin);
    if (end < 0) throw const FormatException('a template field block is not closed');
    yield source.substring(begin, end);
    from = end;
  }
}

/// The registry the migrations [sources] (in migration order) accumulate, by field id: each record as its canonical
/// JSON (keys in the order written), later rows replacing earlier ones, a deleted field gone.
Map<String, String> accumulatedTemplateFieldRegistry(Iterable<String> sources) {
  final registry = <String, String>{};
  for (final source in sources) {
    for (final block in _blocksOf(source)) {
      final steps = <int, void Function()>{
        for (final m in _rowPattern.allMatches(block))
          m.start: () => registry[_unquote(m.group(1)!)] = jsonEncode(jsonDecode(_unquote(m.group(2)!))),
        for (final m in _deletePattern.allMatches(block)) m.start: () => registry.remove(_unquote(m.group(1)!)),
      };
      for (final at in steps.keys.toList()..sort()) {
        steps[at]!();
      }
    }
  }
  return registry;
}

/// The Dart registry by field id, each record as its canonical JSON (the shape [accumulatedTemplateFieldRegistry] reads).
Map<String, String> templateFieldRegistryRows() => {for (final r in _templateFieldRecords()) r['id']! as String: jsonEncode(r)};

/// The block a migration carries to bring [stored] (what the migrations accumulate) to the Dart registry: only the rows
/// that are new or changed, and a deletion for each field no longer in it. Null when there is nothing to carry.
String? templateFieldRowsSql(Map<String, String> stored) {
  final expected = templateFieldRegistryRows();
  final rows = [
    for (final MapEntry(:key, :value) in expected.entries)
      if (stored[key] != value) "('${_quote(key)}', '${_quote(value)}')",
  ];
  final gone = [for (final key in stored.keys) if (!expected.containsKey(key)) key];
  if (rows.isEmpty && gone.isEmpty) return null;
  return [
    templateFieldRowsBegin,
    if (rows.isNotEmpty) ...[
      'insert into public.template_field_entries (field_id, entry) values',
      rows.join(',\n'),
      'on conflict (field_id) do update set entry = excluded.entry;',
    ],
    for (final key in gone) "delete from public.template_field_entries where field_id = '${_quote(key)}';",
    templateFieldRowsEnd,
  ].join('\n');
}
