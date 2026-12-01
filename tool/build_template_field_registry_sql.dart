// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1655, #4396 -- prints the template field ROWS a new migration carries: the rows of the fields the Dart registry has
// added or changed since the migrations last wrote them, and a deletion for each field it no longer has. Nothing on
// stdout (a line on stderr) when the migrations already match.
//
//   dart run tool/build_template_field_registry_sql.dart
//
// Paste the output into the migration that adds the field; template_field_registry_sql_test fails until the
// migrations accumulate exactly the Dart registry. `public.template_field_registry()` itself is never restated (1046).
import 'dart:io';

import 'package:deskilo/features/workspace/domain/template_field_registry_sql.dart';

void main() {
  final files = Directory('supabase/migrations')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.sql'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final block = templateFieldRowsSql(accumulatedTemplateFieldRegistry([for (final f in files) f.readAsStringSync()]));
  if (block == null) {
    stderr.writeln('the migrations already carry the template field registry: nothing to add');
  } else {
    stdout.writeln(block);
  }
}
