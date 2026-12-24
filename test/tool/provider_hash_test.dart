// SPDX-License-Identifier: AGPL-3.0-or-later
//
// `tool/factory/lane/provider_hash.dart` writes the hash of a provider whose
// body alone changed, as the generator writes it. Whatever else the generator
// reads of a declaration is named instead, and so is a block that was stale
// before: those need the generator.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/factory/lane/provider_hash.dart' show providersIn, renew;

const _before = r'''
/// How many there are.
@riverpod
Future<int> count(Ref ref) async => 1;

@riverpod
class Basket extends _$Basket {
  @override
  List<String> build(String shop) => const [];

  void clear() => state = const [];
}
''';

/// A generated file as far as the tool reads it: one hash line for each provider of [source].
String _generated(String source) => [
  for (final MapEntry(:key, :value) in providersIn(source).entries) "String _\$${key}Hash() => r'${value.hash}';",
].join('\n\n');

/// [_before] with one place changed.
String _with(String old, String now) {
  expect(_before, contains(old));
  return _before.replaceFirst(old, now);
}

void main() {
  test('the hash it computes is the one the generator wrote', () {
    const path = 'lib/features/events/providers/event_providers';
    final made = File('$path.g.dart').readAsStringSync();
    final declared = providersIn(File('$path.dart').readAsStringSync());
    expect(declared, isNotEmpty);
    for (final MapEntry(:key, :value) in declared.entries) {
      expect(made, contains("r'${value.hash}'"), reason: key);
      expect(value.doc.split('\n').every(made.contains), isTrue, reason: 'the description of $key');
    }
  });

  test('a changed body gives its provider the new hash, and only that', () {
    for (final (now, name) in [
      (_with('async => 1', 'async => 2'), 'count'),
      (_with('=> const []', "=> const ['a']"), 'basket'),
      (_with('void clear() => state = const []', 'void empty() => state = const []'), 'basket'),
    ]) {
      final r = renew(_before, now, _generated(_before));
      expect(r.set, [name]);
      expect(r.left, isEmpty);
      expect(r.text, _generated(now));
    }
  });

  test('what the generator reads beside the body is left to it', () {
    for (final (now, name) in [
      (_with('How many', 'The number'), 'count'),
      (_with('Future<int> count(Ref ref)', 'Future<num> count(Ref ref)'), 'count'),
      (_with('count(Ref ref)', 'count(Ref ref, String shop)'), 'count'),
      (_with('@riverpod\nclass', '@Riverpod(keepAlive: true)\nclass'), 'basket'),
      (_with('build(String shop)', 'build(int shop)'), 'basket'),
      (_with('List<String> build', 'Set<String> build'), 'basket'),
    ]) {
      final r = renew(_before, now, _generated(_before));
      expect(r.left, [name], reason: now);
      expect(r.set, isEmpty);
      expect(r.text, _generated(_before), reason: 'nothing half done is written');
    }
  });

  test('a new provider, one that is gone and a block that was stale need the generator', () {
    const added = '$_before\n@riverpod\nint second(Ref ref) => 2;\n';
    expect(renew(_before, added, _generated(_before)).left, ['second']);

    final gone = _before.substring(_before.indexOf('@riverpod\nclass'));
    expect(renew(_before, gone, _generated(_before)).left, ['count']);

    final now = _with('async => 1', 'async => 2');
    final stale = _generated(_with('async => 1', 'async => 0'));
    final r = renew(_before, now, stale);
    expect(r.left, ['count']);
    expect(r.text, stale);
  });

  test('an unchanged file is not touched', () {
    final r = renew(_before, _before, _generated(_before));
    expect(r.set, isEmpty);
    expect(r.left, isEmpty);
    expect(r.text, _generated(_before));
  });
}
