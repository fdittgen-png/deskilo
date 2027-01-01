// SPDX-License-Identifier: AGPL-3.0-or-later
// #5843 -- the queue tool of the lanes says what can start and what contradicts it; its tests are in Python beside this file.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the queue tool finds each contradiction once, sets a blocker once, and names nothing in a clean queue', () {
    final result = Process.runSync('python3', [
      '-B',
      '-m',
      'unittest',
      'discover',
      '-s',
      'test/tool',
      '-p',
      'issue_queue_test.py',
    ]);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  });
}
