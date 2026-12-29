// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The names a server's answer is read by, as tool/consumer_contract/ follows
// them: from the call to its reader, over variables, helpers, files and nested
// readers, by syntax alone. Each case plants a small source tree.
//
// What is not followed is said (`notFollowed`), never left out: a contract
// that claimed less than the app reads would let the database job pass.
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/consumer_contract.dart';
import '../../tool/consumer_contract/answers.dart';
import '../../tool/consumer_contract/extract.dart';
import '../../tool/consumer_contract/source_tree.dart';

/// A reader of an object with a list in it, as the app writes them.
const _mail = '''
class Mail {
  factory Mail.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'mail');
    return Mail(r.isTrue('available'), r.objects('sends', Send.fromReader));
  }
}
class Send {
  factory Send.fromReader(JsonReader r) => Send(r.string('id'), r.objectOrNull('by')?.string('name'));
}
''';

/// The reader the app takes every answer apart with, read as the walk reads it.
const _jsonReader = 'packages/deskilo_money_kernel/lib/src/json_reader.dart';

/// The answers of a tree of [planted] files (path to source), each of which
/// can use the app's JsonReader.
AnswerBook _book(Map<String, String> planted) {
  final files = {
    for (final MapEntry(:key, :value) in planted.entries)
      key: "import 'package:deskilo_money_kernel/src/json_reader.dart';\n$value",
    _jsonReader: File(_jsonReader).readAsStringSync(),
  };
  final contract = ConsumerContract();
  final tree = SourceTree((path) => files[path]!);
  for (final MapEntry(key: path, value: source) in files.entries) {
    final unit = parseString(content: source, throwIfDiagnostics: false).unit;
    tree.add(path, unit);
    extractInto(
      contract,
      path,
      source,
      server: ServerNames({'fn_a', 'fn_b'}, {}),
      parsed: unit,
    );
  }
  return followAnswers(tree, contract);
}

/// The paths `fn_a` is read by when [call] stands in a repository beside
/// [_mail].
Set<String> _read(String call, {String more = ''}) {
  final book = _book({'lib/a.dart': '$_mail\nclass Repo {\n$call\n}\n$more'});
  expect(book.notFollowed, isEmpty);
  return _pathsOf(book);
}

/// All paths of [function], whatever class spells them.
Set<String> _pathsOf(AnswerBook book, [String function = 'fn_a']) {
  final readers = (book.toJson()['answers']! as Map)[function] as Map?;
  return {
    for (final paths in readers?.values ?? const <Object?>[])
      ...(paths as Iterable).cast<String>(),
  };
}

const _mailPaths = {
  'available',
  'sends',
  'sends[].id',
  'sends[].by',
  'sends[].by.name',
};

void main() {
  group('an answer is followed to its reader', () {
    test('directly, with an await in brackets', () {
      expect(_read("Future<Mail> load() async => Mail.fromJson(await c.rpc('fn_a'));"), _mailPaths);
      expect(_read("Future<Mail> load() async => Mail.fromJson((await c.rpc('fn_a')));"), _mailPaths);
    });

    test('through a local variable', () {
      expect(
        _read("Future<Mail> load() async { final raw = await c.rpc('fn_a'); return Mail.fromJson(raw); }"),
        _mailPaths,
      );
    });

    test('through a closure that tries again', () {
      expect(
        _read(
          "Future<Mail> load() async => Mail.fromJson(await again(() => c.rpc('fn_a')));",
          more: 'Future<T> again<T>(Future<T> Function() ask) async { try { return await ask(); } on Object { return ask(); } }',
        ),
        _mailPaths,
      );
    });

    test('through the helper of the file', () {
      expect(
        _read('''
  Future<Object?> _call(String fn, Map<String, Object?> p) => c.rpc(fn, params: p);
  Future<Mail> load() async => Mail.fromJson(await _call('fn_a', {}));'''),
        _mailPaths,
      );
    });

    test('as a list of rows', () {
      expect(
        _read("Future<List<Send>> load() async => [for (final r in (await c.rpc('fn_a')) as List) Send.fromReader(JsonReader.of(r))];"),
        {'[].id', '[].by', '[].by.name'},
      );
    });

    test('by [] and by a map pattern with written keys', () {
      expect(
        _read('''
  Future<String> load() async {
    final row = await c.rpc('fn_a') as Map<String, Object?>;
    if (row case {'state': final String s}) return s;
    return row['id']! as String;
  }'''),
        {'state', 'id'},
      );
    });

    test('into a reader of another file, which the import names', () {
      final book = _book({
        'lib/mail.dart': _mail,
        'lib/repo.dart': "import 'mail.dart';\nFuture<Mail> load(c) async => Mail.fromJson(await c.rpc('fn_a'));",
      });
      expect(book.notFollowed, isEmpty);
      final readers = (book.toJson()['answers']! as Map)['fn_a'] as Map;
      expect(readers.keys, ['Mail lib/mail.dart', 'Send lib/mail.dart']);
    });
  });

  test('a reader that calls itself comes to an end, its names told once', () {
    expect(
      _read(
        "Future<Tree> load() async => Tree.fromJson(await c.rpc('fn_a'));",
        more: '''
class Tree {
  factory Tree.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'tree');
    return Tree(r.string('id'), r.objects('children', (t) => Tree.fromJson(t.json)));
  }
}''',
      ),
      {'id', 'children'},
    );
  });

  test('a class name that two imported files share is not guessed', () {
    const reader = "class Mail { factory Mail.fromJson(Object? raw) => Mail(JsonReader.of(raw).string('id')); }";
    final book = _book({
      'lib/a.dart': reader,
      'lib/b.dart': reader,
      'lib/repo.dart':
          "import 'a.dart';\nimport 'b.dart';\nFuture<Mail> load(c) async => Mail.fromJson(await c.rpc('fn_a'));",
    });
    expect(book.notFollowed.keys, ['fn_a']);
    expect(_pathsOf(book), isEmpty);
  });

  test('an answer handed out as it came is not followed, one thrown away is not listed', () {
    final book = _book({
      'lib/repo.dart': '''
class Repo {
  Future<Object?> raw() => c.rpc('fn_a');
  Future<void> save() async { await c.rpc('fn_b'); }
}''',
    });
    expect(book.notFollowed.keys, ['fn_a']);
    expect(book.toJson()['answers_not_followed'], ['fn_a']);
  });

  test('what a person declared for a release stays when it is written again', () {
    final json = <String, Object?>{
      'functions': <String, Object?>{'fn_b': <Object?>[]},
      'answers': <String, Object?>{},
      'answers_not_followed': <String>[],
      'unresolved': ['lib/a.dart:1', 'lib/b.dart:2'],
    };
    keepDeclared(json, {
      'functions': <String, Object?>{'fn_a': [['p_x']]},
      'declared': <String, Object?>{'lib/a.dart:1': ['fn_a']},
    });
    expect((json['functions']! as Map).keys, ['fn_a', 'fn_b']);
    expect((json['functions']! as Map)['fn_a'], [['p_x']]);
    expect(json['answers_not_followed'], ['fn_a']);
    expect(json['unresolved'], ['lib/b.dart:2']);
  });

  test("the names a release's own server does not give are kept per function, sorted", () {
    expect(notGivenOf(['fn_b\tz', 'fn_a\tb', 'fn_a\ta', '']), {
      'fn_a': ['a', 'b'],
      'fn_b': ['z'],
    });
  });
}
