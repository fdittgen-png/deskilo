// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The notes of an answer: which names a server function gives, of which kind
// each value is, and in which cases a value may be empty or a name may be
// missing. They are taken from actual answers (tool/consumer_answers.dart),
// hold no contents, and stand in contracts/consumer/answers/<area>.json and,
// as they were at a release, in the contract of that release.
//
// A path is written as in the contract (`sends[].id`, `prices.*.amount`); the
// answer itself is [root].

/// The path of the answer itself.
const root = '(answer)';

/// The mark of a list no case filled with two elements.
const notKnown = 'not known';

/// The kind of names that are data whose values differ in kind: what stands
/// there is not held to one.
const severalKinds = 'several kinds';

/// What is noted at one path.
class Note {
  /// Notes a [kind] with the cases in which it may be empty or missing.
  Note(this.kind, {Set<String>? empty, Set<String>? missing, Map<String, int>? least, this.elementsKnown = true})
    : empty = empty ?? {},
      missing = missing ?? {},
      least = least ?? {};

  /// Reads a note back: the kind alone, or an object with its marks.
  factory Note.fromJson(Object? json) => switch (json) {
    final String kind => Note(kind),
    final Map<String, Object?> j => Note(
      j['kind']! as String,
      empty: {...(j['empty'] as List? ?? const []).cast<String>()},
      missing: {...(j['missing'] as List? ?? const []).cast<String>()},
      least: {...(j['least'] as Map? ?? const <String, int>{}).cast<String, int>()},
      elementsKnown: j['elements'] != notKnown,
    ),
    _ => throw FormatException('not a note: $json'),
  };

  /// text, number, flag, list, object; [notKnown] when it was only ever empty,
  /// [severalKinds] when it was not always the same.
  final String kind;

  /// The cases in which the value may be null.
  final Set<String> empty;

  /// The cases in which the name may be left out of the object it belongs to.
  final Set<String> missing;

  /// For a list, how many elements it has at least, by case; counted up to two.
  final Map<String, int> least;

  /// Whether a case showed the list with two elements, so that what they are
  /// made of is noted.
  final bool elementsKnown;

  /// The note as it stands in the file: the kind alone when nothing is marked.
  Object toJson() => empty.isEmpty && missing.isEmpty && least.isEmpty && elementsKnown
      ? kind
      : {
          'kind': kind,
          if (empty.isNotEmpty) 'empty': empty.toList()..sort(),
          if (missing.isNotEmpty) 'missing': missing.toList()..sort(),
          if (least.isNotEmpty) 'least': {for (final c in least.keys.toList()..sort()) c: least[c]},
          if (!elementsKnown) 'elements': notKnown,
        };
}

/// The notes of one function: its cases and what stands at each path.
class AnswerNotes {
  /// The notes at [paths], seen in [cases], and the paths [notSeen] in none.
  AnswerNotes(this.cases, this.paths, {this.notSeen = const []});

  /// Reads the notes of one function back.
  factory AnswerNotes.fromJson(Object? json) {
    final j = json! as Map<String, Object?>;
    return AnswerNotes((j['cases']! as List).cast<String>(), {
      for (final MapEntry(:key, :value) in (j['paths']! as Map<String, Object?>).entries) key: Note.fromJson(value),
    }, notSeen: [...(j['not_seen'] as List? ?? const []).cast<String>()]);
  }

  /// Takes the notes of [answers] (the answer of each case). Kept are the paths
  /// in [read], which the app reads, and the objects and lists on the way there.
  factory AnswerNotes.of(Map<String, Object?> answers, Set<String> read) {
    final taker = _Taker(read);
    answers.forEach((name, answer) => taker.walk(name, root, answer));
    final paths = taker.notes();
    return AnswerNotes(answers.keys.toList(), paths, notSeen: [
      for (final p in read.toList()..sort())
        if (!paths.containsKey(p) && !p.endsWith('.*')) p,
    ]);
  }

  /// The names of the cases, in the order they are asked in.
  final List<String> cases;

  /// What is noted, by path.
  final Map<String, Note> paths;

  /// What the app reads and no case showed: the answer never has the name, or
  /// only in a state the cases do not reach. It is not held to anything.
  final List<String> notSeen;

  /// The notes as they stand in the file, the paths sorted.
  Map<String, Object?> toJson() => {
    'cases': cases,
    'paths': {for (final p in paths.keys.toList()..sort()) p: paths[p]!.toJson()},
    if (notSeen.isNotEmpty) 'not_seen': notSeen,
  };
}

/// The path of [name] in the object at [path].
String childOf(String path, String name) => path == root ? name : '$path.$name';

/// The path of the elements of the list at [path].
String elementOf(String path) => path == root ? '[]' : '$path[]';

/// The path [path] hangs under: the object that has the name, or the list.
String parentOf(String path) {
  if (path.endsWith('[]')) return path.length == 2 ? root : path.substring(0, path.length - 2);
  final dot = path.lastIndexOf('.');
  return dot < 0 ? root : path.substring(0, dot);
}

/// The kind of [value] as a note names it.
String kindOf(Object? value) => switch (value) {
  null => 'empty',
  String() => 'text',
  num() => 'number',
  bool() => 'flag',
  List() => 'list',
  _ => 'object',
};

/// Walks the answers of all cases and counts what each path showed.
class _Taker {
  _Taker(Set<String> read) {
    for (var p in read) {
      // A closing `.*` says that the names within are not known: the object
      // itself is what is read.
      if (p.endsWith('.*')) p = p.substring(0, p.length - 2);
      while (_kept.add(p) && p != root) {
        p = parentOf(p);
      }
    }
  }

  /// The paths the notes keep.
  final _kept = <String>{root};
  final _kinds = <String, Set<String>>{};

  /// How often a path was there, by case, and how often of that it was null.
  final _seen = <String, Map<String, int>>{};
  final _empty = <String, Set<String>>{};

  /// How many objects a path showed, by case.
  final _objects = <String, Map<String, int>>{};

  /// How many elements the lists at a path had at least and at most.
  final _least = <String, Map<String, int>>{};
  final _most = <String, int>{};

  /// Counts [value] at [path] in the case [name] and goes on into it.
  void walk(String name, String path, Object? value) {
    if (!_kept.contains(path)) return;
    final seen = _seen[path] ??= {};
    seen[name] = (seen[name] ?? 0) + 1;
    if (value == null) {
      (_empty[path] ??= {}).add(name);
      return;
    }
    (_kinds[path] ??= {}).add(kindOf(value));
    switch (value) {
      case final List<Object?> list:
        final least = _least[path] ??= {};
        final atLeast = list.length > 2 ? 2 : list.length;
        if (atLeast < (least[name] ?? 3)) least[name] = atLeast;
        if (list.length > (_most[path] ?? 0)) _most[path] = list.length;
        for (final e in list) {
          walk(name, elementOf(path), e);
        }
      case final Map<Object?, Object?> object:
        final objects = _objects[path] ??= {};
        objects[name] = (objects[name] ?? 0) + 1;
        // Names that are data share one path. A name can be both: one reader
        // asks for it, another goes through all of them.
        for (final MapEntry(:key, :value) in object.entries) {
          walk(name, childOf(path, '$key'), value);
          walk(name, childOf(path, '*'), value);
        }
    }
  }

  /// Whether what stands at [path] is known: every list on the way showed two
  /// elements once.
  bool _known(String path) {
    for (var p = path; p != root; p = parentOf(p)) {
      if (p.endsWith('[]') && (_most[parentOf(p)] ?? 0) < 2) return false;
    }
    return true;
  }

  /// The notes of everything that was seen.
  Map<String, Note> notes() => {
    for (final MapEntry(key: path, value: seen) in _seen.entries)
      if (_known(path)) path: _note(path, seen),
  };

  /// The note of one [path], from how often each case showed it.
  Note _note(String path, Map<String, int> seen) {
    final kinds = _kinds[path] ?? const {};
    final kind = switch (kinds.length) {
      0 => notKnown,
      1 => kinds.single,
      _ => severalKinds,
    };
    // A name is missing in a case when an object of that case did not have it.
    // Elements and names that are data are never missing.
    final objects = path == root || path.endsWith('[]') || path.endsWith('*')
        ? const <String, int>{}
        : _objects[parentOf(path)]!;
    return Note(
      kind,
      empty: _empty[path],
      missing: {
        for (final MapEntry(key: name, value: count) in objects.entries)
          if ((seen[name] ?? 0) < count) name,
      },
      least: {
        for (final MapEntry(key: name, value: n) in (_least[path] ?? const <String, int>{}).entries)
          if (n > 0) name: n,
      },
      elementsKnown: kind != 'list' || (_most[path] ?? 0) >= 2 || !_reads(elementOf(path)),
    );
  }

  /// Whether the app reads anything below the elements at [path].
  bool _reads(String path) => _kept.any((p) => p == path || p.startsWith('$path.') || p.startsWith('$path['));
}
