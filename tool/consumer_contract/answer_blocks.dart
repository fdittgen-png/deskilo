// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the notes of the answers stand: one JSON file for each area, and the
// same notes, with the functions that hold an answer to them, in a block of the
// area's file in supabase/tests/database. The block is written, never edited:
//
//   dart run tool/consumer_answers.dart --write
import 'dart:convert';
import 'dart:io';

import 'answer_notes.dart';

/// The folder of the notes.
const notesFolder = 'contracts/consumer/answers';

/// The line a block begins with in a test file.
const blockBegins = '-- answers: written by dart run tool/consumer_answers.dart --write, from here';

/// The line a block ends with.
const blockEnds = '-- answers: to here';

/// The contracts of the releases, sorted by name.
List<File> releaseContracts() => Directory('contracts/consumer/releases')
    .listSync()
    .whereType<File>()
    .where((f) => f.path.endsWith('.json'))
    .toList()
  ..sort((a, b) => a.path.compareTo(b.path));

/// The names of the areas that have notes in the tree at [root], sorted; a
/// tree from before the notes has none.
List<String> noteAreas([String root = '.']) => [
  if (Directory('$root/$notesFolder').existsSync())
    for (final f in Directory('$root/$notesFolder').listSync())
      if (f.path.endsWith('.json')) f.uri.pathSegments.last.replaceFirst('.json', ''),
]..sort();

/// The functions of [area] with their notes, as they stand in its JSON file.
Map<String, Object?> functionsOf(String area, [String root = '.']) {
  final json = jsonDecode(File('$root/$notesFolder/$area.json').readAsStringSync()) as Map<String, Object?>;
  return json['functions']! as Map<String, Object?>;
}

/// The notes of today, of all areas, by function.
Map<String, AnswerNotes> notesByFunction() => {
  for (final area in noteAreas())
    for (final MapEntry(:key, :value) in functionsOf(area).entries) key: AnswerNotes.fromJson(value),
};

/// The database test that holds the notes of [area]: the file of the name
/// `<number>_answers_<area>.sql`.
String testOfArea(String area) => Directory('supabase/tests/database')
    .listSync()
    .map((f) => f.path)
    .singleWhere((p) => RegExp('/\\d+_answers_$area\\.sql\$').hasMatch(p));

/// The first line of the template, which each file of tests already has.
final _licence = RegExp(r'^-- SPDX-License-Identifier: .*\n');

/// The block of [area]: its notes as a table, then the shared functions.
String blockOf(String area) {
  final functions = functionsOf(area);
  final notes = [
    for (final MapEntry(:key, :value) in functions.entries) '${jsonEncode(key)}: ${jsonEncode(value)}',
  ].join(',\n');
  return '$blockBegins\n'
      'create temp table answer_notes (notes jsonb) on commit drop;\n'
      'insert into answer_notes values (\$notes\${\n$notes\n}\$notes\$);\n'
      '${File('tool/consumer_contract/answer_notes.sql').readAsStringSync().replaceFirst(_licence, '')}'
      '$blockEnds\n';
}

/// [sql] with [block] in the place of the one it has.
String withBlock(String sql, String block) {
  final from = sql.indexOf(blockBegins);
  final to = sql.indexOf('$blockEnds\n');
  if (from < 0 || to < from) throw StateError('the two marks of the block are missing');
  return sql.replaceRange(from, to + blockEnds.length + 1, block);
}

/// Who reads the answer of each function in the newest release, as its
/// contract says it: "Class path/of/its/file.dart" with the paths.
Map<String, Map<String, Object?>> answersOfNewestRelease() {
  // The number behind the + grows with each build; as text it would not sort.
  int build(File f) => int.parse(RegExp(r'\+(\d+)\.json$').firstMatch(f.path)![1]!);
  final newest = releaseContracts().reduce((a, b) => build(a) > build(b) ? a : b);
  final json = jsonDecode(newest.readAsStringSync()) as Map<String, Object?>;
  return (json['answers']! as Map<String, Object?>).cast<String, Map<String, Object?>>();
}

/// The database test that asks [function] for its answers.
String testOfFunction(String function) =>
    testOfArea(noteAreas().singleWhere((a) => functionsOf(a).containsKey(function)));
