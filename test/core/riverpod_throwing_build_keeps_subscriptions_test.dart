// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Riverpod's own behaviour, written down: when a provider rebuilds, it
// pauses the subscriptions of its previous build and closes them only when
// the new build completes. A build that throws never completes, so those
// subscriptions stay, and every further throwing rebuild (each change of a
// dependency, each automatic retry) adds the ones of the build before. The
// graph grows with each change for as long as the provider keeps failing.
//
// Skipped: it states what Riverpod does today and fails on it, so it is out
// of the suite's pass and fail. Run it by hand on a Riverpod upgrade; when it
// passes, the upgrade has fixed the behaviour.
// ignore_for_file: invalid_use_of_internal_member, implementation_imports
import 'package:flutter_riverpod/src/internals.dart';
import 'package:flutter_test/flutter_test.dart';

/// The value the failing provider watches; the test changes it.
final _source = NotifierProvider<_Source, int>(_Source.new);

/// A counter a test increments to make its dependents rebuild.
class _Source extends Notifier<int> {
  @override
  int build() => 0;
}

/// Watches [_source] and always throws; retries off, so only the changes
/// of [_source] rebuild it.
final _failing = Provider<int>(
  (ref) => throw StateError('no value for ${ref.watch(_source)}'),
  retry: (_, _) => null,
);

/// Watches [_failing], so it fails with it.
final _dependent = Provider<int>(
  (ref) => ref.watch(_failing) + 1,
  retry: (_, _) => null,
);

void main() {
  test(
    'a provider whose build throws keeps no subscriptions of its earlier '
    'builds',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final listened = container.listen(
        _dependent,
        (_, _) {},
        onError: (_, _) {},
      );
      addTearDown(listened.close);
      for (var n = 1; n <= 5; n++) {
        container.read(_source.notifier).state++;
        expect(() => container.read(_dependent), throwsA(anything));
        expect(
          container.readProviderElement(_source).dependents?.length,
          1,
          reason: 'after change $n',
        );
      }
    },
    skip: 'Riverpod 3.4.3 and 3.5.0 keep paused subscriptions after a '
        'throwing build',
  );
}
