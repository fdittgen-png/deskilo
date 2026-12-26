// SPDX-License-Identifier: AGPL-3.0-or-later
//
// While another business opens, `.value` of a list still is the list of the
// business left: a page that offers it lets a person take an item the server
// then refuses. `settled` (core/state/settled_value.dart), `ReadsAnswer.settled`
// and `readsStandIn(settled: true)` wait for the open business's own. The uses
// of the raw value in the pages are counted here, and the count only falls.
import 'package:flutter_test/flutter_test.dart';

import '../helpers/lint/business_providers.dart';
import 'lint_sources.dart';

/// The uses left, all of them reads that name something or look one row up.
const _rawValues = 902;

/// `ref.watch(xProvider).value`, with or without an argument, over any lines.
final _rawValue = RegExp(
  r'\b(\w+Provider)(?:\((?:[^()]|\([^()]*\))*\))?\s*\)\s*\.(?:value|requireValue)\b',
);

/// How often [source] takes the raw value of one of [providers].
int _rawValuesIn(String source, Set<String> providers) =>
    _rawValue.allMatches(source).where((m) => providers.contains(m.group(1))).length;

void main() {
  test('the pages take the raw value of a provider of the business ever less often', () {
    final providers = {
      for (final p in businessProviders().values)
        if (p.async) p.name,
    };
    expect(providers, contains('servicesProvider'));
    final byFile = <String, int>{
      for (final f in handWrittenDartFiles('lib'))
        if (f.path.contains('/presentation/')) f.path: _rawValuesIn(f.readAsStringSync(), providers),
    };
    final count = byFile.values.fold(0, (sum, n) => sum + n);
    expect(
      count,
      lessThanOrEqualTo(_rawValues),
      reason: 'a page takes the value kept from the business before: use .settled, or readsStandIn(settled: true)',
    );
    // Only a rise is red: two items that each take some away would otherwise stop one another.
    if (count < _rawValues) printOnFailure('it fell: lower _rawValues to $count');
  });

  test('a use counts whatever its lines, its argument and its reader', () {
    const source = '''
      ref.watch(servicesProvider).value ?? const [];
      ref
          .read(suppliersProvider(ref.id()))
          .requireValue;
      ref.watch(servicesProvider).settled;
      ref.watch(themeProvider).value;
    ''';
    expect(_rawValuesIn(source, {'servicesProvider', 'suppliersProvider'}), 2);
  });

  test('a provider follows the business directly, through another one or through a helper', () {
    final found = followersOf({
      'a.dart': '''
@Riverpod(keepAlive: true)
Future<List<Item>> items(Ref ref) async {
  final id = await currentWorkspaceId(ref);
  return read(id);
}

@riverpod
int itemCount(Ref ref) => ref.watch(itemsProvider).value?.length ?? 0;

@Riverpod(keepAlive: true)
class Choice extends _\$Choice {
  @override
  Future<String?> build() async => (await ref.watch(itemsProvider.future)).firstOrNull;
}
''',
      'b.dart': '''
Future<String?> currentWorkspaceId(Ref ref) => ref.watch(currentWorkspaceProvider.selectAsync((w) => w?.id));

final Provider<Theme> themeProvider = Provider<Theme>((ref) => Theme());

final byHandProvider = FutureProvider.autoDispose<int>((ref) async => ref.watch(itemCountProvider));
''',
    });
    expect(found.keys, unorderedEquals(['itemsProvider', 'itemCountProvider', 'choiceProvider', 'byHandProvider']));
    expect((found['itemsProvider']!.kept, found['itemsProvider']!.async), (true, true));
    expect((found['itemCountProvider']!.kept, found['itemCountProvider']!.async), (false, false));
    expect((found['choiceProvider']!.kept, found['choiceProvider']!.async), (true, true));
    expect((found['byHandProvider']!.kept, found['byHandProvider']!.async), (false, true));
  });
}
