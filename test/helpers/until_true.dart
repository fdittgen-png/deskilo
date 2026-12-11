// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4900 -- waiting for asynchronous work by its effect, never by a fixed number of event-loop turns: `pumpEventQueue()`
// gives the work a set number of turns, and under a loaded CI runner the effect can come after them (the federation
// test went red that way). Wait for what the test then asserts instead; a stream or future the test holds is awaited
// directly, and an effect only visible as state (a provider's value, a fake's log) is waited for here.
import 'dart:async';

/// Yields to the event loop until [condition] holds; fails with [reason] when it still does not after [timeout].
Future<void> untilTrue(
  bool Function() condition, {
  String reason = 'the awaited effect never came',
  Duration timeout = const Duration(seconds: 10),
}) async {
  final waited = Stopwatch()..start();
  while (!condition()) {
    if (waited.elapsed > timeout) {
      throw TimeoutException('$reason (waited $timeout)');
    }
    await Future<void>.delayed(Duration.zero);
  }
}
