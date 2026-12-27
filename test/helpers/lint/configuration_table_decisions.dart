// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The decision of every table that belongs to a business: with which entity of a saved configuration its rows travel,
// or that they stay, and why. Read from docs/domain/CONFIGURATION_MATRIX.md, compared with what the server exports.
import 'dart:io';

const _heading = '## Tables of a business';
const _functions = 'supabase/schema/functions';

/// Where the rows of a table go (the key of an entity, or `stays`) and why.
typedef TableDecision = ({String goes, String why});

/// The lines of the matrix without the section about the tables.
Iterable<String> withoutTableDecisions(List<String> lines) => _split(lines, inside: false);

/// The decision of each table in the matrix. A cell may name several tables; one named twice is a mistake.
Map<String, TableDecision> tableDecisions(List<String> lines) {
  final decisions = <String, TableDecision>{};
  for (final line in _split(lines, inside: true)) {
    final cells = line.split('|').map((c) => c.trim()).toList();
    if (!line.startsWith('|') || cells.length != 5 || cells[1] == 'tables' || cells[1].startsWith('-')) continue;
    for (final table in cells[1].split(', ')) {
      if (decisions.containsKey(table)) throw StateError('$table has two decisions');
      decisions[table] = (goes: cells[2], why: cells[3]);
    }
  }
  return decisions;
}

/// The tables each deployable entity names, by its key, from the kept text of the function in force.
Map<String, Set<String>> entityTables() {
  final sql = File('$_functions/deployable_entities.sql').readAsStringSync();
  return {
    for (final m in RegExp(r"'key',\s*'([a-z_]+)',\s*'kind'.*?'tables',\s*'(\[.*?\])'", dotAll: true).allMatches(sql))
      m.group(1)!: {for (final t in RegExp(r'"([a-z_]+)"').allMatches(m.group(2)!)) t.group(1)!},
  };
}

/// The functions that write a configuration out: a table inside another entity (the places of a floor plan, the rooms
/// of an activity) is read by one of them.
String configurationExportSource() => [
      for (final name in ['export_workspace_configuration', 'export_floor_plan', 'configuration_row_out', 'configuration_list_out',
          'configuration_settings_export', 'field_definitions_export', 'workspace_roles_export'])
        File('$_functions/$name.sql').readAsStringSync(),
    ].join('\n');

/// What is wrong with [decisions] for [tables]: a table without one, one for a table that is gone, one that names an
/// entity that does not carry the table, and one without a reason. Sorted, one sentence each.
List<String> tableDecisionProblems({
  required Set<String> tables,
  required Map<String, TableDecision> decisions,
  required Map<String, Set<String>> entities,
  required String exports,
}) {
  final problems = <String>[
    for (final t in tables.difference(decisions.keys.toSet())) '$t: no decision',
  ];
  for (final MapEntry(key: table, value: (:goes, :why)) in decisions.entries) {
    final carrier = entities.keys.where((k) => entities[k]!.contains(table)).firstOrNull;
    final readOut = RegExp('\\b(from|join)\\s+(public\\.)?$table\\b', caseSensitive: false).hasMatch(exports);
    if (!tables.contains(table)) {
      problems.add('$table: there is no such table');
    } else if (why.isEmpty) {
      problems.add('$table: no reason');
    } else if (goes == 'stays') {
      if (carrier != null) problems.add('$table: said to stay, and $carrier carries it');
    } else if (!entities.containsKey(goes)) {
      problems.add('$table: there is no entity $goes');
    } else if (carrier != goes && (carrier != null || !readOut)) {
      problems.add('$table: said to travel with $goes, which does not carry it');
    }
  }
  return problems..sort();
}

/// The lines inside or outside the section about the tables.
Iterable<String> _split(List<String> lines, {required bool inside}) sync* {
  var here = false;
  for (final line in lines) {
    if (line.startsWith('## ')) here = line.trim() == _heading;
    if (here == inside) yield line;
  }
}
