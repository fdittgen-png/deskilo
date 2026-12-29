// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Takes the notes of the answers that must not go wrong and writes them where
// they are held (tool/consumer_contract/answer_notes.dart).
//
//   dart run tool/consumer_answers.dart --take AREA --from LINES
//       # the notes of an area, from the answers its file in
//       # supabase/tests/database gave: contracts/consumer/answers/AREA.json
//       # and the block in that file
//   dart run tool/consumer_answers.dart --write
//       # only the blocks, from the notes that stand in the JSON files
//   dart run tool/consumer_answers.dart --release TAG --from LINES
//       # the notes of a release, from the answers the server of that tag
//       # gave: answer_kinds and answer_kinds_not_known in its contract
//
// LINES are the answers as the test prints them when it is asked to:
//
//   PGOPTIONS='-c deskilo.answers_show=on' psql ... -f FILE 2>&1
//
// Each line holds, after ANSWER| , an object with function, case and answer.
// No answer is written anywhere, only what kinds of value it is made of.
import 'dart:convert';
import 'dart:io';

import 'consumer_contract.dart';
import 'consumer_contract/answer_blocks.dart';
import 'consumer_contract/answer_notes.dart';

/// The answers in [lines]: by function, then by case.
Map<String, Map<String, Object?>> answersIn(Iterable<String> lines) {
  final answers = <String, Map<String, Object?>>{};
  for (final line in lines) {
    final at = line.indexOf('ANSWER|');
    if (at < 0) continue;
    final json = jsonDecode(line.substring(at + 7)) as Map<String, Object?>;
    (answers[json['function']! as String] ??= {})[json['case']! as String] = json['answer'];
  }
  return answers;
}

/// The paths each function is read by, in the contracts [answers] of releases
/// or of today's tree.
Map<String, Set<String>> pathsRead(Iterable<Map<String, Object?>> answers) {
  final read = <String, Set<String>>{};
  for (final contract in answers) {
    contract.forEach((function, readers) {
      for (final paths in (readers! as Map<String, Object?>).values) {
        (read[function] ??= {}).addAll((paths! as List).cast<String>());
      }
    });
  }
  return read;
}

/// Writes [json] to [file] with an indent of two.
void _writeJson(File file, Object? json) =>
    file.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(json)}\n');

/// Reads the object in [file].
Map<String, Object?> _readJson(File file) => jsonDecode(file.readAsStringSync()) as Map<String, Object?>;

void main(List<String> args) {
  String? option(String name) {
    final i = args.indexOf(name);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  final area = option('--take');
  final release = option('--release');
  final answers = answersIn(option('--from') == null ? const [] : File(option('--from')!).readAsLinesSync());
  final contracts = [for (final f in releaseContracts()) _readJson(f)];

  if (area != null) {
    final today = extractTree(Directory.current.absolute.path, answers: true).toJson();
    final read = pathsRead([
      for (final c in [...contracts, today]) c['answers'] as Map<String, Object?>? ?? const {},
    ]);
    final file = File('$notesFolder/$area.json');
    final before = file.existsSync() ? _readJson(file) : const <String, Object?>{};
    _writeJson(file, {
      'chosen': before['chosen'] ?? '',
      'functions': {
        // A copy that a test planted is read by nobody and leaves no notes.
        for (final f in answers.keys.where(read.containsKey).toList()..sort())
          f: AnswerNotes.of(answers[f]!, read[f]!).toJson(),
      },
    });
  }

  if (release != null) {
    final file = releaseContracts().singleWhere((f) => f.path.endsWith('/$release.json'));
    final contract = _readJson(file);
    final read = pathsRead([contract['answers']! as Map<String, Object?>]);
    final called = contract['functions']! as Map<String, Object?>;
    // A function the release does not call has nothing to be held to.
    final noted = notesByFunction().keys.where(called.containsKey).toList()..sort();
    contract['answer_kinds'] = {
      for (final f in noted)
        if (answers[f] case final cases?) f: AnswerNotes.of(cases, read[f] ?? const {}).toJson(),
    };
    contract['answer_kinds_not_known'] = [
      for (final f in noted)
        if (!answers.containsKey(f)) f,
    ];
    _writeJson(file, contract);
  }

  if (area != null || args.contains('--write')) {
    for (final a in noteAreas()) {
      final file = File(testOfArea(a));
      file.writeAsStringSync(withBlock(file.readAsStringSync(), blockOf(a)));
    }
  }
  notesByFunction().forEach((function, notes) {
    final open = [
      for (final MapEntry(:key, :value) in notes.paths.entries)
        if (!value.elementsKnown || const {notKnown, severalKinds}.contains(value.kind)) key,
    ];
    if (open.isNotEmpty) stdout.writeln('$function: not known what stands in ${open.join(', ')}');
  });
}
