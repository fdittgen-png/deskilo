// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines that name a test which makes its process grow (test/helpers/memory_steps.dart).
import 'package:flutter_test/flutter_test.dart';

import '../helpers/memory_steps.dart';

void main() {
  test('a line for a change of 300 MB, up or down, and none for less', () {
    final sizes = [500, 799, 800, 1000, 1101, 900, 801, 800].iterator;
    final lines = <String>[];
    final steps = MemorySteps(read: () => (sizes..moveNext()).current * 1024 * 1024, say: lines.add);
    for (var i = 0; i < 7; i++) {
      steps.afterTest();
    }
    expect(lines, [
      'MEMORY STEP: +300 MB, the test process now has 800 MB',
      'MEMORY STEP: +301 MB, the test process now has 1101 MB',
      'MEMORY STEP: -300 MB, the test process now has 801 MB',
    ]);
  });

  test('the size of this process can be read', () {
    final lines = <String>[];
    MemorySteps(say: lines.add).afterTest();
    expect(lines, isEmpty);
  });
}
