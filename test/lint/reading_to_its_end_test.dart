// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A reading asks for everything it needs before it first waits. What it asks for later is asked of a provider that is
// gone when the person has left the page meanwhile, and the operator gets an error report for data that is in order.
// Where one part depends on the one before, readToEnd holds the reading until it has its answer.
import 'package:flutter_test/flutter_test.dart';

import 'early_leaving_scan.dart';
import 'lint_sources.dart';

/// The readings the scan names although they wait once only, each with the reason.
const _harmless = {
  'lib/app/session_wiring.dart: biClassNamesReaderProvider': 'one read per kind of name, and a reading has one kind',
};

/// The findings in a file that holds [source].
List<String> _found(String source) => ReadingScan({'a.dart': source}).findings();

void main() {
  final sources = {for (final file in handWrittenDartFiles('lib')) file.path: file.readAsStringSync()};

  test('no reading asks for more after a wait', () {
    expect(
      ReadingScan(sources).findings().toSet(),
      _harmless.keys.toSet(),
      reason: 'ask for everything before the first await and await the futures afterwards; where a part depends on the one '
          'before, put the reading into readToEnd (lib/core/data/read_to_end.dart). An exception that is gone goes from the list.',
    );
  });

  test('a provider that answers later says its name', () {
    final declared = RegExp(
      r'^(?:final|const)[^=;]*?\b(\w+)\s*=\s*(?:Future|Stream|AsyncNotifier|StreamNotifier)Provider\b',
      multiLine: true,
    );
    final unnamed = <String>[];
    for (final MapEntry(key: path, value: source) in sources.entries) {
      final starts = [for (final m in declared.allMatches(source)) (m.start, m[1]!)];
      for (final (start, name) in starts) {
        final next = RegExp(r'^(?:final|const|class|@|///|[A-Z]\w*[<? ])', multiLine: true).firstMatch(source.substring(start + 5));
        final own = source.substring(start, next == null ? source.length : start + 5 + next.start);
        if (!own.contains("name: '$name'")) unnamed.add('$path: $name');
      }
    }
    expect(unnamed, isEmpty, reason: 'a failure is reported under the name of its provider: give it its own as name:');
  });

  test('the invented readings that ask late are found', () {
    const late = {
      'a second part': r'''
final aProvider = FutureProvider.autoDispose<int>((ref) async {
  final one = await ref.watch(first.future);
  return one + await ref.watch(second.future);
});''',
      'a plain provider after the wait': r'''
final aProvider = FutureProvider.autoDispose.family<({int a, int b}), String>((ref, id) async {
  final one = await ref.watch(first.future);
  return ref.watch(port).read(id, one);
}, name: 'aProvider');''',
      'a name before the function': r'''
final aProvider = FutureProvider.autoDispose
    .family<A?, ({({String a, String? b}) one, bool two})>(
      name: 'aProvider',
      (ref, key) async {
        final one = await ref.watch(first(key.one).future);
        return one + await ref.watch(second.future);
      },
      retry: (_, _) => null,
    );''',
      'a part for each row': r'''
final aProvider = FutureProvider.autoDispose<List<int>>((ref) async => [
  for (final id in const ['a', 'b']) await ref.watch(one(id).future),
]);''',
      'an argument that waits': r'''
final aProvider = FutureProvider.autoDispose<int>((ref) async => ref.watch(one(await start()).future));''',
      'a generated one': r'''
@riverpod
Future<int> a(Ref ref) async {
  final one = await ref.watch(first.future);
  ref.onDispose(one.close);
  return one;
}''',
      'a class': r'''
@riverpod
class A extends _$A {
  @override
  Future<int> build() async {
    final one = await ref.watch(first.future);
    return ref.watch(port).read(one);
  }
}''',
      'a replacement': r'''
final all = [aProvider.overrideWith((ref, id) async {
  await ref.watch(first.future);
  return ref.read(second);
})];''',
      'a function it calls': r'''
final aProvider = FutureProvider.autoDispose<int>((ref) => _of(ref));
Future<int> _of(Ref ref) async {
  await ref.watch(first.future);
  return helper(ref);
}''',
      'the hold after the wait': r'''
final aProvider = FutureProvider.autoDispose<int>((ref) async {
  await start();
  ref.keepAlive();
  return 1;
});''',
    };
    expect({for (final MapEntry(:key, :value) in late.entries) if (_found(value).isEmpty) key}, isEmpty);
  });

  test('the readings that go to their end are left alone', () {
    const good = {
      'everything first': r'''
final aProvider = FutureProvider.autoDispose<int>((ref) async {
  final second = ref.watch(secondProvider.future); // await ref.watch(x)
  return await ref.watch(first.future) + await second;
});''',
      'held to its end': r'''
final aProvider = FutureProvider.autoDispose<int>((ref) => readToEnd(ref, () async {
  final one = await ref.watch(first.future);
  return ref.watch(port).read(one);
}));''',
      'one that stays': r'''
final aProvider = FutureProvider<int>((ref) async => await ref.watch(first.future) + await ref.watch(second.future));
@Riverpod(keepAlive: true)
Future<int> b(Ref ref) async {
  await ref.watch(first.future);
  return ref.read(second);
}
final all = [aProvider.overrideWith((ref) async {
  await ref.watch(first.future);
  return ref.read(second);
})];''',
      'one that looks whether it is still there': r'''
@riverpod
Future<int> a(Ref ref) async {
  final one = await ref.watch(first.future);
  if (ref.mounted) ref.read(second).add(one);
  return one;
}''',
      'a way that ended before': r'''
@riverpod
Future<int> a(Ref ref) async {
  if (ref.watch(off)) return await ref.watch(first.future);
  final port = ref.watch(second);
  return port.read(await start());
}''',
      'words about it': r'''
final aProvider = FutureProvider.autoDispose<String>((ref) async => "${await ref.watch(first.future)} await ref.watch(x)");''',
      'a function inside that waits': r'''
final aProvider = FutureProvider.autoDispose<int>((ref) {
  final read = ref.watch(first.future);
  if (!ref.watch(on)) return read;
  final more = ref.watch(second.future);
  return read.then((one) async => one + await more);
});''',
    };
    expect({for (final MapEntry(:key, :value) in good.entries) if (_found(value).isNotEmpty) key: _found(value)}, isEmpty);
  });
}
