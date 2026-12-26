// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One process runs hundreds of tests, one after another, and a runner that runs out of memory is stopped without a word about
// the test. So each process says when its size has changed much, and the line stands in the log under the test that has just
// ended: that test, or one shortly before it, made the process grow or let memory go.
import 'dart:io';

/// The size of this test process, followed from test to test.
class MemorySteps {
  /// Starts at the present size. [read] gives the size in bytes and [say] takes the line; a test of this class puts its own in.
  MemorySteps({int Function()? read, void Function(String line)? say})
    // ignore: avoid_print -- the line belongs into the log of the run, under the test that has just ended
    : _read = read ?? (() => ProcessInfo.currentRss), _say = say ?? print {
    _last = _megabytes();
  }

  /// How far the size has to move, in MB, before a line is worth its place in the log.
  static const step = 300;

  final int Function() _read;
  final void Function(String line) _say;

  /// The size the last line gave, or the size at the start.
  late int _last;

  int _megabytes() => _read() ~/ (1024 * 1024);

  /// Says the size when it is [step] or more away from the last one said. A fall is said as well: memory that a test still
  /// holds never falls again, memory that only waits for its collection does.
  void afterTest() {
    final now = _megabytes();
    final change = now - _last;
    if (change.abs() < step) return;
    _last = now;
    _say('MEMORY STEP: ${change > 0 ? '+' : ''}$change MB, the test process now has $now MB');
  }
}
