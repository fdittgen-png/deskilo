// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The accountant's CSV read back from its own bytes, so that the report beside it says what the file really holds.
import 'dart:convert';

import 'accountant_till_lines.dart' show accountantTillStatus;

/// The data rows of an emitted accountant CSV: `#` preamble lines and
/// the header skipped, quoted fields (with doubled quotes and embedded
/// delimiters) honoured. Used to check the bytes, not to build them.
List<List<String>> accountantCsvRowsOf(String csv) {
  final rows = <List<String>>[];
  final lines = const LineSplitter().convert(csv);
  var headerSeen = false;
  for (final line in lines) {
    if (line.isEmpty || line.startsWith('#')) continue;
    if (!headerSeen) {
      headerSeen = true;
      continue;
    }
    final cells = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (quoted) {
        if (ch == '"' && i + 1 < line.length && line[i + 1] == '"') {
          cell.write('"');
          i++;
        } else if (ch == '"') {
          quoted = false;
        } else {
          cell.write(ch);
        }
      } else if (ch == '"') {
        quoted = true;
      } else if (ch == ',') {
        cells.add(cell.toString());
        cell.clear();
      } else {
        cell.write(ch);
      }
    }
    cells.add(cell.toString());
    rows.add(cells);
  }
  return rows;
}

/// #2378 — the header line of an emitted accountant CSV, split: its names
/// are never quoted (`accountantTaxKey` keeps them plain).
List<String> accountantCsvHeaderOf(String csv) {
  for (final line in const LineSplitter().convert(csv)) {
    if (line.isEmpty || line.startsWith('#')) continue;
    return line.split(',');
  }
  return const [];
}

/// How many rows of [csv] are documents: every row but the lines of the till.
int accountantCsvDocuments(String csv) {
  final status = accountantCsvHeaderOf(csv).indexOf('status');
  return accountantCsvRowsOf(csv).where((row) => row[status] != accountantTillStatus).length;
}
