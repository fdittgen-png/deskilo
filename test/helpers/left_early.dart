// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person leaves a page while one of its readings still waits for an answer.
// The reading then goes on alone: it must neither fail nor reach the trace as
// an error, and whoever asked for it once gets its answer.
import 'dart:async';

import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/core/trace/trace_provider_observer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

/// Opens [reading], leaves it while the answer its [overrides] are given is awaited, and lets the answer come: nothing may
/// reach the trace. Then asks [once] more without staying, which gets its answer.
void leftEarly(
  String name,
  ProviderListenable<Object?> reading,
  ProviderListenable<Future<Object?>> once,
  List<Override> Function(Future<void> answer) overrides,
) {
  test('$name survives a person who leaves while it waits', () async {
    final trace = TraceLogger();
    final previous = TraceLogger.instance;
    TraceLogger.instance = trace;
    addTearDown(() => TraceLogger.instance = previous);
    final answer = Completer<void>();
    final c = ProviderContainer(
      overrides: overrides(answer.future),
      observers: const [TraceProviderObserver()],
      retry: (_, _) => null,
    );
    addTearDown(c.dispose);

    final page = c.listen(reading, (_, _) {});
    await pumpEventQueue();
    // a reading that has its answer already would prove nothing here
    expect(page.read(), isA<AsyncValue<Object?>>().having((r) => r.isLoading, 'still waits', isTrue));
    page.close();
    await pumpEventQueue();
    answer.complete();
    await pumpEventQueue();
    expect(trace.entries.map((e) => '${e.source}: ${e.errorType} ${e.message}'), isEmpty);
  });

  test('$name answers whoever asks once', () async {
    final answer = Completer<void>();
    final c = ProviderContainer(
      overrides: overrides(answer.future),
      retry: (_, _) => null,
    );
    addTearDown(c.dispose);
    final asked = c.read(once);
    await pumpEventQueue();
    answer.complete();
    await expectLater(asked, completes);
  });
}
