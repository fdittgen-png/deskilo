// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5145 — a picked or dropped file is read through lib/core/files/
// picked_file_read.dart, which asks its size before it reads it and says
// why a file was refused. Two ceilings hold the reads that do not yet: a
// screen or provider that calls `readAsBytes()` itself, and a call of the
// reader with no limit (`maxBytes: null`, a kind of file whose limit is
// not configured yet). Both only go down: a read that gains its limit, or
// moves to the reader, lowers its number here.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// `readAsBytes()` under presentation/ and providers/, outside the reader.
const _ownReadsCeiling = 8;

/// Calls of the reader with no size limit. The one left is a board
/// package's install.json (firmware_package_pick.dart), read before the
/// images it names, each bounded by the length it declares.
const _unboundedCeiling = 1;

const _reader = 'lib/core/files/picked_file_read.dart';

int _count(String text, String needle) => needle.allMatches(text).length;

void main() {
  final own = <String, int>{};
  final unbounded = <String, int>{};
  for (final file in handWrittenDartFiles('lib')) {
    final path = file.path.replaceAll(r'\', '/');
    if (path.endsWith(_reader)) continue;
    final text = file.readAsStringSync();
    if (path.contains('/presentation/') || path.contains('/providers/')) {
      final n = _count(text, 'readAsBytes()');
      if (n > 0) own[path] = n;
    }
    final m = _count(text, 'maxBytes: null');
    if (m > 0) unbounded[path] = m;
  }
  int total(Map<String, int> found) => found.values.fold(0, (a, b) => a + b);

  test('a screen reads a picked file through the reader (ceiling)', () {
    expect(total(own), lessThanOrEqualTo(_ownReadsCeiling),
        reason: 'a new readAsBytes() of a picked file in a screen or a '
            'provider: read it with readPickedBytes / readPickedText '
            '($_reader) instead:\n$own');
    expect(total(own), _ownReadsCeiling,
        reason: 'the reads went down: lower _ownReadsCeiling to '
            '${total(own)}');
  });

  test('a picked file is read with its limit (ceiling)', () {
    expect(total(unbounded), lessThanOrEqualTo(_unboundedCeiling),
        reason: 'a new read with no size limit: give the kind of file its '
            'limit (a setting with its configuration point):\n$unbounded');
    expect(total(unbounded), _unboundedCeiling,
        reason: 'the unbounded reads went down: lower _unboundedCeiling to '
            '${total(unbounded)}');
  });
}
