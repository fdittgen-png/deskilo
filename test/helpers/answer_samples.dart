// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Answers made from the notes of the server's answers
// (tool/consumer_contract/answer_notes.dart), for the readers of the app. A
// sample has every name the notes have, with a harmless value of its kind; it
// is null or lacks the name where the notes allow that in the case asked for.
//
// It also writes down which names the reader asked for. A name that is not
// there and a value that is false give the reader much the same, so the asking
// is what counts, not what came back.
import 'dart:collection';

import '../../tool/consumer_contract/answer_notes.dart';

/// The answer a function gives in one case, made from its notes, with a record
/// of what was read from it.
class AnswerSample {
  /// The answer of [notes] in the case [name]. The keys of an object whose
  /// names are data are [keys]; [words] are the values a reader takes for more
  /// than their kind. [others] are the names no note has; a reader that
  /// asks for one of them in a copy of an object gets a value it cannot read.
  AnswerSample(this.notes, this.name, {this.words = const {}, this.keys = const ['key'], this.others = const {}}) {
    notes.paths.keys.where((p) => p != root).forEach((p) => (_below[parentOf(p)] ??= []).add(p));
  }

  /// The notes of the function.
  final AnswerNotes notes;

  /// The name of the case.
  final String name;

  /// The values a reader understands, by path, or by path and case with an @
  /// between them.
  final Map<String, Object> words;

  /// The keys of an object whose names are data.
  final List<String> keys;

  /// Names that stand in the files of the reader.
  final Set<String> others;

  /// The paths under each path.
  final _below = <String, List<String>>{};

  /// The paths the reader asked for that the notes do not know.
  final unknown = <String>{};

  /// How often the reader asked for a name or took a copy.
  int asked = 0;

  /// The answer.
  late final Object? answer = _value(root, bare: true);

  /// The value at [path]; where [bare], everything the case may leave empty or
  /// out is left so.
  Object? _value(String path, {required bool bare}) {
    final note = notes.paths[path];
    if (note == null || note.kind == notKnown || (bare && note.empty.contains(name))) return null;
    if (words['$path@$name'] ?? words[path] case final word?) return word;
    return switch (note.kind) {
      'number' => 1,
      'flag' => !bare,
      // Where nothing has to be left out, a list is full even if the case had
      // none: another case showed what its elements are.
      'list' => _list(path, bare || !note.elementsKnown ? note.least[name] ?? 0 : 2),
      'object' => _object(path, bare: bare),
      _ => _text(path),
    };
  }

  /// [count] elements of the list at [path], the last of them bare.
  List<Object?> _list(String path, int count) => [
    for (var i = 0; i < count; i++) _value(elementOf(path), bare: i == count - 1),
  ];

  /// The object at [path], which writes down what it is asked for.
  _AskedMap _object(String path, {required bool bare}) {
    final values = <String, Object?>{};
    for (final p in _below[path] ?? const <String>[]) {
      if (p == elementOf(path) || (bare && notes.paths[p]!.missing.contains(name))) continue;
      final last = p == path ? '' : p.substring(path == root ? 0 : path.length + 1);
      for (final key in last == '*' ? keys : [last]) {
        values[key] = _value(p, bare: bare);
      }
    }
    return _AskedMap(this, path, values);
  }

  /// A text for [path]: a point in time, a day or an amount where the last
  /// name says so.
  String _text(String path) {
    final last = path.split('.').last.replaceAll('[]', '');
    if (RegExp(r'(^|_)(at|since|until|from|to|start|end|starts|ends|deadline|booked|skipped)$').hasMatch(last)) return '2026-01-05T09:00:00Z';
    if (RegExp(r'(^|_)(on|of|date|day|due|today)$').hasMatch(last)) return '2026-01-05';
    if (RegExp(r'(^|_)(minor|cents|quantity|percent|price)$').hasMatch(last)) return '1';
    return 'text';
  }

  /// Whether the notes know [path]: it was seen, or it is on their list of the
  /// names no case showed.
  bool _knows(String path) =>
      notes.paths.containsKey(path) || notes.notSeen.contains(path) || notes.paths.containsKey(childOf(parentOf(path), '*'));

  /// Writes down that a reader asked for [path].
  void _ask(String path) {
    asked++;
    if (!_knows(path)) unknown.add(path);
  }
}

/// An object of a sample. It tells the sample each name it is asked for.
class _AskedMap extends MapBase<String, Object?> {
  _AskedMap(this._sample, this._path, this._values);

  final AnswerSample _sample;
  final String _path;
  final Map<String, Object?> _values;

  @override
  Object? operator [](Object? key) {
    if (key is String) _sample._ask(childOf(_path, key));
    return _values[key];
  }

  @override
  bool containsKey(Object? key) {
    if (key is String) _sample._ask(childOf(_path, key));
    return _values.containsKey(key);
  }

  @override
  Iterable<String> get keys => _values.keys;

  /// What makes a copy goes through here, and a copy tells nobody what it is
  /// asked for. So it gets the names no note has too, with a value that is of
  /// no kind: whoever reads it says so with its name.
  @override
  void forEach(void Function(String key, Object? value) action) {
    _sample.asked++;
    _values.forEach(action);
    // Whose names are data, or are not known, can have any name.
    if (!_sample._below.containsKey(_path) || _sample.notes.paths.containsKey(childOf(_path, '*'))) return;
    for (final other in _sample.others) {
      if (!_values.containsKey(other) && !_sample._knows(childOf(_path, other))) action(other, const NameNotNoted());
    }
  }

  @override
  void operator []=(String key, Object? value) => throw UnsupportedError('an answer is only read');

  @override
  void clear() => throw UnsupportedError('an answer is only read');

  @override
  Object? remove(Object? key) => throw UnsupportedError('an answer is only read');
}

/// The value of a name the notes do not have, in a copy of an object.
class NameNotNoted {
  /// It holds nothing.
  const NameNotNoted();
}
