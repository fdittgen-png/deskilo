// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The server's side of a new feature flag, composed from what the generators print: which statements a migration needs,
// and where they go in its file.
import 'dart:convert';

import 'plan.dart';

/// The rows a registry generator printed, between its BEGIN and END lines. The rest of the output (the build hooks'
/// progress, which the tool runner writes to the same stream) is left out.
String printedRows(String printed, String title) {
  final block = RegExp('-- BEGIN $title.*?-- END $title', dotAll: true).firstMatch(printed);
  if (block == null) throw NewFeatureRefusal('the generator printed no $title for the new feature');
  return block[0]!;
}

/// The functions in [printed] whose definition differs from the newest one in [migrations] (text by file name), each
/// under the number of the migration it restates. The generator always prints every catalogue; a restatement that
/// changes nothing would only make the next reader look for the difference.
String changedFunctions(String printed, Map<String, String> migrations) {
  final starts = [
    for (final m in RegExp(r'create or replace function (public\.\w+)\(').allMatches(printed)) (m.start, m[1]!),
  ];
  final changed = <String>[];
  for (final (i, (start, name)) in starts.indexed) {
    final end = i + 1 < starts.length ? starts[i + 1].$1 : printed.length;
    final sql = printed.substring(start, end).trim();
    final previous = _newest(migrations, 'create or replace function $name(');
    if (previous != null && previous.value.contains(sql)) continue;
    changed.add([if (previous != null) '-- restates ${previous.key.split('_').first}', sql].join('\n'));
  }
  return changed.join('\n\n');
}

/// The upsert of the builtin template [key] with [configuration]: the newest one in [migrations], its configuration
/// replaced. The rest of a template (its plan, its texts) is not a feature's to change.
String templateUpsert(String key, Object? configuration, Map<String, String> migrations) {
  final upsert = RegExp(
    r'insert into public\.workspace_templates\b(?:(?!insert into).)*?(?:on conflict \(key\)[^;]*|floor_plan = excluded\.floor_plan);',
    dotAll: true,
  );
  final quoted = RegExp(r'\$cfg\$.*?\$cfg\$', dotAll: true);
  for (final name in migrations.keys.toList()..sort((a, b) => b.compareTo(a))) {
    for (final m in upsert.allMatches(migrations[name]!)) {
      final sql = m[0]!;
      // the key opens the values, on a line of its own or, for the ready-made ones, behind the word
      if (!RegExp("(\n  |values \\()'$key',").hasMatch(sql) || !quoted.hasMatch(sql)) continue;
      return sql.replaceFirstMapped(quoted, (_) => '\$cfg\$${jsonEncode(configuration)}\$cfg\$');
    }
  }
  throw NewFeatureRefusal('$migrationsPath: no upsert of the template $key to restate');
}

/// [existing], a migration's text or null for a new file, with [statements] added. The schema reload and the version
/// marker stay last, because the marker is what says the whole migration arrived.
String migrationWith(String? existing, String statements, {required int number, required String header}) {
  final ending = "notify pgrst, 'reload schema';\n\nselect public.set_deskilo_schema_version($number);\n";
  if (existing == null) {
    return '-- SPDX-License-Identifier: AGPL-3.0-or-later\n-- risk: additive\n-- apps: additive\n'
        '-- (the rows of one new feature; an app of the last release does not know its key and works as before)\n'
        '--\n-- $header\n\n$statements\n\n$ending';
  }
  final tail = RegExp(
    r"(?:notify pgrst, 'reload schema';\s*)?select public\.set_deskilo_schema_version\(\d+\);\s*$",
  ).firstMatch(existing);
  final body = existing.substring(0, tail?.start ?? existing.length).trimRight();
  return '$body\n\n$statements\n\n${tail?[0] ?? ending}';
}

/// The entry of [migrations] with the highest name whose text contains [text].
MapEntry<String, String>? _newest(Map<String, String> migrations, String text) {
  for (final name in migrations.keys.toList()..sort((a, b) => b.compareTo(a))) {
    if (migrations[name]!.contains(text)) return MapEntry(name, migrations[name]!);
  }
  return null;
}
