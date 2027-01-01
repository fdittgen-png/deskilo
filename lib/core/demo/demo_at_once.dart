// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A seed of the Demo that ends before anything is read. The Demo writes its documents through the same commands as a
// visitor, and those answer later. Left to run, a page opened meanwhile would show one figure and the next page another;
// so what such a seed waits for is worked off here, at once, and the business is whole when it is handed out.
import 'dart:async';
import 'dart:collection';

/// What the seeds under way still have to do; null while none is.
Queue<void Function()>? _waiting;

/// Keeps the next steps of a seed in [_waiting]. A future a seed left behind is an ordinary one afterwards: whoever
/// listens to it later is answered as by any other.
final _atOnce = ZoneSpecification(
  scheduleMicrotask: (self, parent, zone, step) => switch (_waiting) {
    final waiting? => waiting.add(() => zone.run(step)),
    null => parent.scheduleMicrotask(zone, step),
  },
);

/// Runs [seed] to its end before it returns, and fails as [seed] fails. A seed may wait for what it asks of the Demo's own
/// stores, never for a clock or for anything outside: one that does is refused, since it would end after the first page.
void demoAtOnce(Future<void> Function() seed) {
  final around = _waiting;
  final waiting = _waiting = Queue();
  var ended = false;
  (Object, StackTrace)? failure;
  try {
    runZoned(
      () => unawaited(
        seed().then(
          (_) => ended = true,
          onError: (Object error, StackTrace trace) => failure = (error, trace),
        ),
      ),
      zoneSpecification: _atOnce,
    );
    while (waiting.isNotEmpty) {
      waiting.removeFirst()();
    }
  } finally {
    _waiting = around;
  }
  if (failure case (final error, final trace)?) {
    Error.throwWithStackTrace(error, trace);
  }
  if (!ended) {
    throw StateError('a seed of the Demo waits for something outside the Demo');
  }
}
