// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A page that shows a person takes them from a read that knows recording mode, in the form that lets go of the true name
// when a recording starts. What does it otherwise is counted per file in recorded_page_reads.txt: documents, exports and
// commands that need the true name, pages that hide the name some other way, and pages still to be changed. A count
// only falls.
//
// Not seen: a name inside a record of a read no list in recorded_reads.dart names, a read held in a variable of another
// file, and a provider that is made from one of these reads.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';
import 'recorded_reads.dart';

/// What a page is told that takes a name past the seam.
const _whatToDo =
    'take ref.watch(provider).shownRead(keep: ref.watch(keepsShownPeopleProvider)), or .settledRead in a form that saves '
    'the name; only a document, an export or a command reads the true name';

const _ledger = 'test/lint/recorded_page_reads.txt';

/// The files of the pages.
Iterable<File> _pages() =>
    handWrittenDartFiles('lib').where((f) => f.path.contains('/presentation/') || f.path.startsWith('lib/app/'));

/// The places of [source], the page at [path], beyond the [allowed] ones, one line each; nothing while they are no more.
List<String> grown(String path, String source, int allowed) {
  final places = namesPastTheSeam(source);
  if (places.length <= allowed) return const [];
  return [for (final p in places) '$path:${p.line}: ${p.read} (${places.length}, allowed $allowed) - $_whatToDo'];
}

/// The count of each file of the ledger.
Map<String, int> _allowed() => {
  for (final line in File(_ledger).readAsLinesSync())
    if (line.isNotEmpty && !line.startsWith('#')) line.substring(line.indexOf(' ') + 1): int.parse(line.split(' ').first),
};

void main() {
  test('no page takes more names past the seam than the ledger holds, and a fall is recorded', () {
    final allowed = _allowed();
    final red = <String>[];
    final fallen = <String>[];
    for (final file in _pages()) {
      final source = file.readAsStringSync();
      final held = allowed.remove(file.path) ?? 0;
      red.addAll(grown(file.path, source, held));
      final now = namesPastTheSeam(source).length;
      if (now < held) fallen.add('${file.path}: now $now, held $held');
    }
    expect(red, isEmpty, reason: red.join('\n'));
    expect([...fallen, ...allowed.keys], isEmpty, reason: 'lower or remove these lines in $_ledger');
  });

  test('a new page that forgets is named with its line and what to do', () {
    const forgets = '''
Widget build(BuildContext context, WidgetRef ref) {
  // ref.watch(suppliersProvider(id)).value in a comment is no read
  final suppliers = ref.watch(suppliersProvider(id)).value ?? const [];
  return Text(suppliers.first.name);
}
''';
    final red = grown('lib/app/new_page.dart', forgets, 0);
    expect(red.single, startsWith('lib/app/new_page.dart:3: suppliersProvider'));
    expect(red.single, contains('shownRead'));
  });

  test('every way past the seam is seen, and the right forms are not', () {
    for (final past in [
      'ref.watch(billingCustomersProvider(id)).value',
      'ref.watch(\n  purchaseOrdersProvider(id),\n)',
      'ref.read(memberNamesProvider).value',
      'ref.read(suppliersAsSentProvider(id).future)',
      'ref.watch(orderContactSuggestionsProvider(key)).value',
      'ref.read(supplierRepositoryProvider).fetchSuppliers(id)',
    ]) {
      expect(namesPastTheSeam(past), hasLength(1), reason: past);
    }
    for (final right in [
      'ref.watch(suppliersProvider(id)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value',
      'ref.watch(suppliersProvider(id))\n  .settledRead',
      'ref.read(suppliersProvider(id).future)',
      'partiesForForm(ref.watch(billingCustomersProvider(id)), filming: filming)',
      'ref.invalidate(suppliersProvider(id))',
    ]) {
      expect(namesPastTheSeam(right), isEmpty, reason: right);
    }
  });
}
