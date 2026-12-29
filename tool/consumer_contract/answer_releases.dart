// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Holds today's notes of the answers (answer_notes.dart) against the notes
// frozen in the contract of a release, without a database. The notes of today
// can be changed together with a function; those of a release cannot, so this
// is what finds that an installed app would read an answer wrongly.
//
// Only the paths the app of the release reads count. A name that was added,
// and a case that is new and leaves a value as it was, are no difference.
import 'answer_blocks.dart';
import 'answer_notes.dart';

/// How an answer of today differs from what a release reads.
enum AnswerDifference {
  /// The name is not in the answer any more, or the answer is not noted.
  gone,

  /// The value is of another kind.
  kind,

  /// The value can be null where it was not.
  empty,

  /// The name can be left out where it was not.
  missing,
}

/// One difference, with everything a person needs to find it.
class AnswerFinding {
  /// The [difference] at [path] of [function], which [reader] of [release] reads.
  AnswerFinding(this.release, this.function, this.path, this.reader, this.difference, this.words);

  /// The tag of the release.
  final String release;

  /// The server function.
  final String function;

  /// The path in its answer.
  final String path;

  /// Class and file that read the path, several with a comma between them.
  final String reader;

  /// What kind of difference it is.
  final AnswerDifference difference;

  /// What was noted and what stands today.
  final String words;

  /// Whether [line] of answers_meant.json is about this difference.
  bool isMeantBy(Map<String, Object?> line) =>
      line['release'] == release &&
      line['function'] == function &&
      line['path'] == path &&
      line['difference'] == difference.name;

  @override
  String toString() => 'release $release, $function, $path: $words, read by $reader';
}

/// What of the [contract] of a release today's [notes] (by function) do not
/// hold any more.
List<AnswerFinding> differencesFrom(Map<String, Object?> contract, Map<String, AnswerNotes> notes) {
  final release = contract['source']! as String;
  final frozen = contract['answer_kinds'] as Map<String, Object?>? ?? const {};
  final answers = contract['answers'] as Map<String, Object?>? ?? const {};
  final found = <AnswerFinding>[];
  for (final MapEntry(key: function, :value) in frozen.entries) {
    final then = AnswerNotes.fromJson(value);
    final now = notes[function];
    final readers = _readersByPath(answers[function] as Map<String, Object?>? ?? const {});
    for (final path in then.paths.keys) {
      // The elements of a list of plain values have no name; who reads the list reads them.
      final reader = readers[path] ?? (path.endsWith('[]') ? readers[parentOf(path)] : null);
      if (reader == null) continue;
      if (_differenceAt(path, then, now) case (final kind, final words)) {
        found.add(AnswerFinding(release, function, path, reader.join(', '), kind, words));
      }
    }
  }
  return found;
}

/// The paths of [readers] with the classes that read them; an object or a list
/// on the way to a path is read by the same class.
Map<String, Set<String>> _readersByPath(Map<String, Object?> readers) {
  final byPath = <String, Set<String>>{};
  readers.forEach((reader, paths) {
    for (final path in (paths! as List).cast<String>()) {
      var p = path.endsWith('.*') ? path.substring(0, path.length - 2) : path;
      while ((byPath[p] ??= {}).add(reader) && p != root) {
        p = parentOf(p);
      }
    }
  });
  return byPath;
}

/// The difference between [then] and [now] at [path] with its words, or null.
(AnswerDifference, String)? _differenceAt(String path, AnswerNotes then, AnswerNotes? now) {
  final before = then.paths[path]!;
  final today = now?.paths[path];
  if (now == null) return (AnswerDifference.gone, 'no answer of the function is noted any more');
  if (today == null) return (AnswerDifference.gone, 'was ${before.kind}, no noted answer has it any more');
  if (!const {notKnown, severalKinds}.contains(before.kind) && today.kind != before.kind) {
    return (AnswerDifference.kind, 'was ${before.kind}, is ${today.kind}');
  }
  if (_newCase(before.empty, today.empty, then.cases) case final where?) {
    return (AnswerDifference.empty, 'was never empty there, can be empty in "$where"');
  }
  if (_newCase(before.missing, today.missing, then.cases) case final where?) {
    return (AnswerDifference.missing, 'was always there, can be missing in "$where"');
  }
  return null;
}

/// The first case of [today] in which the app could not expect the mark: one
/// the release knew without it, or a new one when it knew the mark nowhere.
String? _newCase(Set<String> before, Set<String> today, List<String> known) =>
    today.where((c) => !before.contains(c) && (known.contains(c) || before.isEmpty)).firstOrNull;

/// What is wrong when [found] is held against the lines of answers_meant.json,
/// [meant]: each difference nobody meant, and each line that is about no
/// difference. A line without "difference" is about a name that stands nowhere
/// in the text of its function; scripts/consumer_contract_check.sh reads those.
List<String> judged(List<AnswerFinding> found, List<Map<String, Object?>> meant) => [
  for (final f in found)
    if (!meant.any(f.isMeantBy)) '$f',
  for (final line in meant)
    if (line.containsKey('difference') && !found.any((f) => f.isMeantBy(line)))
      'take the line out, there is no such difference: $line',
];

/// Puts into [json], the contract of the tree at [root], the notes that stand
/// in that tree: the database test of the same tree held the answers to them.
/// A tree without notes takes over what [before], its contract until now, had.
void putKinds(Map<String, Object?> json, String root, Map<String, Object?>? before) {
  final areas = noteAreas(root);
  if (areas.isEmpty) {
    for (final key in ['answer_kinds', 'answer_kinds_not_known']) {
      if (before?[key] case final Object kept) json[key] = kept;
    }
    return;
  }
  final called = json['functions']! as Map<String, Object?>;
  final notes = {for (final a in areas) ...functionsOf(a, root)};
  json['answer_kinds'] = {
    for (final f in notes.keys.where(called.containsKey).toList()..sort()) f: notes[f],
  };
  json['answer_kinds_not_known'] = <String>[];
}
