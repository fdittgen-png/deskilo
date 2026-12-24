// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the sources of the search read the lists they look through. A list nobody listens to is let go at its first wait:
// the next word typed would ask the server for it again, and a list that goes on to ask for a second one would fail. A
// source therefore listens to each list itself until its answer is there.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../core/trace/trace_logger.dart';

/// The answer of the read [future], listened to until it is there.
Future<T> searchRead<T>(WidgetRef ref, ProviderListenable<Future<T>> future) async {
  final reading = ref.listenManual(future, (_, _) {});
  try {
    return await reading.read();
  } finally {
    reading.close();
  }
}

/// The answer of [searchRead] for a list a source can do without: when it cannot be read, [without] stands in for it and
/// the trace says so in the words of [trace].
Future<T> searchReadOr<T>(
  WidgetRef ref,
  ProviderListenable<Future<T>> future, {
  required T without,
  required String trace,
}) async {
  try {
    return await searchRead(ref, future);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('search', trace, error: e, stackTrace: st);
    return without;
  }
}
