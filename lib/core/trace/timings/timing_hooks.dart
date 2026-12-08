// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4731 T2 -- the places the app measures from: a provider's load (the root scope's observer), a server call (the one
// http client every installation's requests go through), a named task (traceTask around a PDF, an export) and the slow
// frames. Each writes to the recorder while one is set (lib/app/timing_reporting_wiring.dart sets it only where the
// business turned form timings on and the person's Privacy switch allows), and does nothing otherwise.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'timing_recorder.dart';

/// Where the measuring writes, while it is on.
abstract final class TimingHooks {
  /// The recorder of the open forms; null while form timings are off.
  static TimingRecorder? recorder;
}

/// Runs [run], recording how long it took under [name] while form timings are on.
Future<T> traceTask<T>(String name, Future<T> Function() run) async {
  final recorder = TimingHooks.recorder;
  if (recorder == null) return run();
  final since = recorder.now();
  try {
    return await run();
  } finally {
    TimingHooks.recorder?.span(TimingKind.task, name, since);
  }
}

/// A server call's name: the function it calls or the table it reads, never its query or the ids in it.
String timingCallName(Uri url) {
  final parts = url.pathSegments;
  final rpc = parts.indexOf('rpc');
  if (rpc >= 0 && rpc + 1 < parts.length) return 'rpc/${parts[rpc + 1]}';
  return parts.isEmpty ? '' : parts.last;
}

/// Records how long each provider took to answer while form timings are on.
final class TimingProviderObserver extends ProviderObserver {
  const TimingProviderObserver();

  static String _name(ProviderObserverContext c) =>
      c.provider.name ?? c.provider.runtimeType.toString();

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) {
    if (value is AsyncLoading) TimingHooks.recorder?.loading(context.provider);
  }

  @override
  void didUpdateProvider(
    ProviderObserverContext context,
    Object? previousValue,
    Object? newValue,
  ) {
    final recorder = TimingHooks.recorder;
    if (recorder == null) return;
    if (newValue is AsyncLoading && previousValue is! AsyncLoading) {
      recorder.loading(context.provider);
    }
    if (newValue is AsyncValue &&
        newValue is! AsyncLoading &&
        previousValue is AsyncLoading) {
      recorder.loaded(context.provider, _name(context));
    }
  }

  @override
  void didDisposeProvider(ProviderObserverContext context) =>
      TimingHooks.recorder?.loaded(context.provider, _name(context));
}
