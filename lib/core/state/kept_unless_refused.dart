// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../cache/read_failure.dart';

/// The answers the server has refused to give again, each until it is given once more.
final _refused = Expando<bool>('refused answers');

/// Whether [error] is a denial of any kind.
bool _isDenied(Object error) => classifyReadFailure(error) == ReadFailure.denied;

/// [read] without its earlier answer once the server has refused it: what a person may no longer see leaves the page
/// ([ReadFailure.denied]). A read that failed for another reason, or that is running, keeps the answer it had.
///
/// A provider carries its last answer through every failure that follows, so "refused, then no connection" would bring
/// back what was refused. The answer itself is therefore remembered as refused and stays away until the server gives one
/// again. A number, a text or a record has nothing to be remembered by: such an answer is hidden while the refusal stands.
///
/// [refuses] says which failure is a refusal; without it every denial is one, an ended login too.
AsyncValue<T> keptUnlessRefused<T>(AsyncValue<T> read, {bool Function(Object error) refuses = _isDenied}) {
  final Object? answer = read.value;
  final error = read.error;
  final refusedNow = error != null && refuses(error);
  if (answer == null || answer is num || answer is String || answer is bool || answer is Record) {
    return refusedNow ? read.unwrapPrevious() : read;
  }
  if (refusedNow) {
    _refused[answer] = true;
  } else if (error == null && !read.isLoading) {
    // the server gave it again, the same object or an equal one: it may be shown
    _refused[answer] = null;
  }
  return _refused[answer] ?? false ? read.unwrapPrevious() : read;
}
