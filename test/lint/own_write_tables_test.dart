// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A table named for a refresh after an own write has reads in the registry
// (lib/app/realtime_invalidations.dart); without them nothing would be
// refreshed. The refreshes written by hand are counted in
// own_write_refresh_test.dart.

import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'literal_ratchet.dart';

/// Tables named for a refresh: `savedTo(ref, const ['a'])`, `SavedTables(ref, const ['a'])`.
final _named = RegExp(r'\b(?:savedTo|SavedTables)\(\s*\w+(?:\.\w+)*,\s*(?:const\s*)?\[([^\]]*)\]');

/// The tables [text] names for a refresh.
List<String> _tables(String text) => [
  for (final m in _named.allMatches(text))
    for (final table in RegExp("'([^']+)'").allMatches(m.group(1)!)) table.group(1)!,
];

void main() {
  test('every table named after a write has its reads in the registry', () {
    final unknown = [
      for (final f in filesUnder(['lib']))
        for (final table in _tables(codeLines(f).join('\n')))
          if (invalidationFor(table).providers.isEmpty) '${f.path}: $table',
    ];
    expect(unknown, isEmpty, reason: 'No feature says which reads show it: nothing would be refreshed.');
  });

  test('the search finds every table that is named', () {
    expect(_tables("savedTo(ref, const ['a', 'b']); guardSave(saves: SavedTables(widget.ref, ['c']));"), ['a', 'b', 'c']);
  });
}
