// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4523 (STK-17) -- the label formats are one list: the app's labelFormats, which the pickers offer and the printing
// lays out, and the server's public.label_formats (1008, or the latest migration that seeds it), which an item's or a
// group's label_template is checked against. Same ids, media and roll widths, in the same order.
import 'package:deskilo/features/stock/domain/label_formats.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

final _row = RegExp(r"^\s*\('([a-z0-9_]+)', '(a4_sheet|thermal_roll)', (\d+), (\d+)\)[,;]?\s*$", multiLine: true);

List<(String, String, int)> _serverRows() {
  final files = sqlFiles('supabase/migrations')..sort((a, b) => a.path.compareTo(b.path));
  for (final file in files.reversed) {
    final sql = file.readAsStringSync();
    final at = sql.indexOf('insert into public.label_formats');
    if (at < 0) continue;
    final block = sql.substring(at, sql.indexOf(';\n', at) + 2);
    final rows = [for (final m in _row.allMatches(block)) (m[1]!, m[2]!, int.parse(m[3]!), int.parse(m[4]!))]
      ..sort((a, b) => a.$4.compareTo(b.$4));
    return [for (final r in rows) (r.$1, r.$2, r.$3)];
  }
  return const [];
}

void main() {
  test('the server seeds the app\'s label formats, row for row', () {
    final server = _serverRows();
    expect(server, isNotEmpty, reason: 'no migration seeds public.label_formats');
    expect(server, [
      for (final f in labelFormats) (f.id, f.medium == LabelMedium.a4Sheet ? 'a4_sheet' : 'thermal_roll', f.minRollMm),
    ]);
  });
}
