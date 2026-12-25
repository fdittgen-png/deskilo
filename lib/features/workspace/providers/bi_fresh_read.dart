// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a card reads the figure it shares with other cards: once for all of them, and again when a person asks for it.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase, Refreshable;

/// The answer of [read], watched through its [future]. A card that is asked again (its Refresh, its Try again) asks the
/// server again: what [read] remembers, a failure or an answer, is forgotten first. A read on its way is left alone, so
/// the cards that share it put one question between them.
Future<T> biFreshRead<T>(Ref ref, ProviderBase<AsyncValue<T>> read, Refreshable<Future<T>> future) {
  if (ref.exists(read)) {
    final last = ref.read(read);
    // a card rebuilt because the shared answer changed is no refresh: it takes that answer
    if (!last.isLoading && (last.hasError || ref.isRefresh)) ref.invalidate(read);
  }
  return ref.watch(future);
}
