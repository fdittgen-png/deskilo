// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4835 — a chip that only states something is the kit's ReadOnlyChip. On the
// web Material's `Chip` carries a checked state (false: nothing selects it),
// so a plain `Chip(` with no action is announced as an unticked checkbox:
// "Integrity verified, checkbox, not checked". Outside the kit a `Chip(` is
// only allowed where it acts (`onPressed:` or `onDeleted:`).
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

const _kit = 'lib/core/ui/kit/';

/// RATCHET: plain `Chip(` calls outside the kit with no action. Only falls.
const _ceiling = 0;

/// A bare `Chip(`: not `ActionChip(`, `InputChip(`, `ReadOnlyChip(`, `.Chip(`.
final _chip = RegExp(r'(?<![\w.$])Chip\s*\(');

/// The places in [source] that call `Chip(` with no action among its
/// arguments, as offsets.
List<int> actionlessChips(String source) => [
  for (final m in _chip.allMatches(source))
    if (!_argumentsOf(source, m.end).contains(RegExp(r'\bon(Pressed|Deleted)\s*:')))
      m.start,
];

/// The text up to the parenthesis that closes the call opened before [from].
String _argumentsOf(String source, int from) {
  var depth = 1;
  for (var i = from; i < source.length; i++) {
    final c = source[i];
    if (c == '(') depth++;
    if (c == ')' && --depth == 0) return source.substring(from, i);
  }
  return source.substring(from);
}

void main() {
  test('the finder sees a bare chip and spares one that acts', () {
    expect(actionlessChips("Chip(label: Text('a'))"), [0]);
    expect(actionlessChips('Chip(label: x, onDeleted: () {})'), isEmpty);
    expect(actionlessChips('ActionChip(label: x)'), isEmpty);
    expect(actionlessChips('ReadOnlyChip(label: x)'), isEmpty);
    expect(actionlessChips('Chip(avatar: Icon(a), label: f(b))'), [0]);
  });

  test('outside the kit, no chip without an action', () {
    final offenders = <String>[];
    for (final file in handWrittenDartFiles('lib')) {
      final path = file.path.replaceAll(r'\', '/');
      if (path.startsWith(_kit)) continue;
      for (final at in actionlessChips(file.readAsStringSync())) {
        offenders.add('$path @ $at');
      }
    }
    expect(
      offenders.length,
      lessThanOrEqualTo(_ceiling),
      reason:
          'a chip that only states something is ReadOnlyChip '
          '(lib/core/ui/kit/read_only_chip.dart): a plain Chip is announced '
          'as an unticked checkbox on the web:\n${offenders.join('\n')}',
    );
  });
}
