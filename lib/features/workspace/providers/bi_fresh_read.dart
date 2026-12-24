// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a card reads the figure it shares with other cards: once for all of them, and again when the last read failed.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase, Refreshable;

/// The answer of [read], watched through its [future]. A failure it remembers is forgotten first: a card's retry reads
/// the card's own provider again, and without this it would be given the old failure once more and never ask the server.
Future<T> biFreshRead<T>(Ref ref, ProviderBase<AsyncValue<T>> read, Refreshable<Future<T>> future) {
  if (ref.exists(read)) {
    final last = ref.read(read);
    if (last.hasError && !last.isLoading) ref.invalidate(read);
  }
  return ref.watch(future);
}
